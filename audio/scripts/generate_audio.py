"""Run with Python 3, NumPy, SciPy and PyYAML from the Smitharness venv."""
import shutil
import wave
from pathlib import Path

import numpy as np
import yaml
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[2]
RATE = 44100
TAU = 2 * np.pi
EXPORT = ROOT / "audio/exports"
GAME = ROOT / "game/assets/audio"


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def gate(t, attack=.005, release=.025):
    edge = np.minimum(t / attack, (t[-1] - t) / release)
    return np.sin(.25 * TAU * np.minimum(edge, 1)) ** 2


def tone(t, hz, harmonics=(1,), bend=0, decay=.035):
    # Integral of an exponential pitch bend in cycles, phase zero at note-on.
    phase = TAU * (hz * t - bend * decay * np.expm1(-t / decay))
    return sum(a * np.sin(i * phase) for i, a in enumerate(harmonics, 1))


def noise(rng, t, low, high):
    band = butter(3, (low, high), btype="bandpass", fs=RATE, output="sos")
    x = sosfilt(band, rng.standard_normal(len(t)))
    return x / np.std(x)


def add(track, seconds, sound):
    start = round(seconds * RATE)
    dest = track[start:start + len(sound)]
    dest += sound[:len(dest)]


def pitch(key):
    return 440 * 2 ** ((key - 69) / 12)


def bell(hz, duration, decay):
    t = clock(duration)
    return gate(t, .002) * np.exp(-t / decay) * (
        tone(t, hz) + .32 * np.exp(-34*t) * tone(t, hz*4.02)
        + .12 * np.exp(-62*t) * tone(t, hz*9.1))


def thump(hz, bend, duration):
    t = clock(duration)
    return gate(t, .003) * np.exp(-4*t/duration) * tone(t, hz, (1, .16), bend, .023)


# D major, a shared rising A-B-D figure and a dominant turnaround.
CHORDS = {
    38: (54, 57, 61, 64),  # Dmaj9
    35: (54, 57, 59, 62),  # Bm7
    31: (55, 59, 62, 66),  # Gmaj7
    33: (52, 57, 61, 59),  # Aadd9
}
MELODY = [
    (69, 71, 74, 76), (78, 76, 74, 69), (71, 74, 78, 81), (76, 73, 71, 69),
    (74, 78, 81, 78), (76, 74, 71, 69), (67, 71, 74, 78), (76, 73, 69, 64),
]


def score(stage, bpm, rng):
    swim, bike = stage == "swim", stage == "bike"
    bars = [0, 1, 2, 4, 6, 7] if swim else range(8)
    beat = 60 / bpm
    size = round(4 * len(bars) * beat * RATE)
    track = np.zeros(size + 3*RATE)  # room for releases and echoes
    t = clock(size / RATE)
    if swim or bike:
        wash = noise(rng, t, 240, 1850 if swim else 950)
        track[:size] += .045 * wash * (.6 - .4*np.cos(TAU*t/(beat*2))) * gate(t, .1, .1)

    for bar, k in enumerate(bars):
        root = [38, 35, 31, 33, 38, 35, 31, 33][k]
        chord = CHORDS[root]

        def play(offset, sound):
            add(track, (bar*4 + offset)*beat, sound)

        # Soft, slowly beating electric keys under syncopated bass.
        t = clock(4.5*beat)
        for key in chord:
            hz = pitch(key)
            play(0, .092 * gate(t, .12, .55) * (tone(t, hz) + .55*tone(t, hz+.8)))
        pattern = [(0, 0), (1.5, 7), (2.5, 12)] if swim else [
            (.25, 0), (.75, 12), (1.5, 0), (2.25, 0), (2.75, 7), (3.5, 12)]
        t = clock(beat * (.94 if swim else .45))
        for offset, interval in pattern:
            bass = tone(t, pitch(root+interval), (1, .3) if swim else (1, .48, .29, .13, .1))
            play(offset, .63 * bass * gate(t, .012, .058) * np.exp(-2*t))

        for j in range(4):
            if swim:
                play(j, .72 * thump(63, 49, .30))
                play(j+.62, .105 * bell(pitch(chord[j]+12), .4, .075))
            elif bike:
                play(j, 1.05 * thump(52, 134, .24))
                for tick in range(6):
                    t = clock(.022)
                    play(j+tick/6, .055*noise(rng, t, 2500, 6500)*gate(t, .001, .018))
            else:
                play(j, 1.1 * thump(58, 50, .165))
                play(j+.34, .73 * thump(77, 30, .115))
            if not swim and j % 2:
                t = clock(.17)
                play(j, .38*noise(rng, t, 850, 5800)*gate(t, .002)*np.exp(-23*t))
                play(j, .44*thump(182, 80, .13))
            t = clock(.105)
            play(j+.5, (.069 if swim else .19)*noise(rng, t, 5100, 11000)
                 * gate(t, .003)*np.exp(-32*t))

        offsets = (0, .75, 1.5, 3) if k % 2 == 0 else (.5, 1, 2, 2.75)
        for j, (offset, key) in enumerate(zip(offsets, MELODY[k])):
            hz = pitch(key)
            if swim:
                note = .64*bell(hz, .83, .18)
            elif bike:
                t = clock(.31)
                note = .39*gate(t)*np.exp(-12*t)*tone(t, hz/2, (1, .32, .22, .15))
                play(offset+.25, .45*note)
            else:
                t = clock(beat*(.46 if j != 2 else .88))
                note = .32*gate(t, .018, .06)*np.exp(-2*t)*(
                    tone(t, hz, (1, .24, .13), -18) + .45*tone(t, hz*1.004))
            play(offset, note)
            play(offset+.75, .23*note)
            play(offset+1.5, .09*note)

    # Blend the previous bar's ringing tails into the dry opening. Keep
    # downbeat sample positions unchanged and the crossfade gains complementary.
    head = track[:3*RATE]
    continuation = head + track[size:]
    mix = np.cos(np.linspace(0, np.pi/2, len(head))) ** 2
    head[:] = mix*continuation + (1-mix)*head
    return track[:size]


def effect(name, seconds, rng):
    t = clock(seconds)
    x = np.zeros_like(t)
    if name == "countdown_beep":
        return tone(t, 440)*np.exp(-10*t)
    if name == "race_horn":
        return gate(t, .012, .20)*(tone(t, 880, (1, .33, .19), -90)
                                   + .55*tone(t, 440, (1, .3, .2), -45))
    if name == "swim_stroke":
        x += noise(rng, t, 300, 3600)*gate(t, .017)*np.exp(-13*t)
        for _ in range(32):
            u = clock(.052)
            bubble = tone(u, rng.uniform(600, 1850), bend=-420, decay=.014)
            add(x, rng.uniform(.02, .25), .19*bubble*gate(u, .002)*np.exp(-33*u))
    elif name in ("swim_perfect", "qte_hit"):
        x += tone(t, 660)*np.exp(-21*t)
        if name == "swim_perfect":
            add(x, .033, .95*bell(1320, .11, .065))
    elif name == "qte_miss":
        x += thump(160, 31, seconds) + .11*noise(rng, t, 180, 980)*np.exp(-32*t)
    elif name == "bike_draft_whoosh":
        for i, hz in enumerate((494, 740)):
            add(x, i*.091, .7*bell(hz, .23, .071))
        for i in range(6):
            u = clock(.34)
            f = 2900 * .65**i
            add(x, .11+i*.068, .34*noise(rng, u, f, 2*f)*gate(u, .14, .2))
    elif name == "bike_boost":
        x += .26*noise(rng, t, 500, 4800)*gate(t, .11, .48)
        x += .6*tone(t, 490, (1, .4), -410, .24)*gate(t, .03, .45)
        for i, key in enumerate((69, 74, 78)):
            add(x, i*.076, bell(pitch(key), .4, .11))
    elif name == "run_step":
        x += thump(90, 102, seconds)
        x += .32*noise(rng, t, 1350, 6800)*gate(t, .014)*np.exp(-29*t)
    elif name == "aid_pickup":
        x += bell(988, seconds, .173) + .38*bell(1480, seconds, .24)
    elif name == "bonk_warning":
        for start in (0, .19):
            add(x, start, thump(105, 30, .17))
        x += .42*tone(t, 134, (1, .24), 285, .32)*gate(t, .044, .36)
    elif name == "finish_fanfare":
        x += .26*noise(rng, t, 220, 3200)*gate(t, .74, 1.1)
        for i, key in enumerate((69, 71, 74, 76, 81)):
            add(x, i*.154, bell(pitch(key), .86, .25))
        for start, keys, length in [(0, (45, 57, 61, 64), .59), (.616, (50, 57, 62, 66), 1.57)]:
            u = clock(length)
            for key in keys:
                add(x, start, .51*tone(u, pitch(key), (1, .44, .26, .13), -5)
                    * gate(u, .035, length*.58)*np.exp(-u))
        add(x, .616, thump(74, 124, .44))
    else:
        raise ValueError(name)
    return x


def master(x, loop, target):
    window = 1 if loop else gate(clock(len(x)/RATE), .005, .005)
    x = np.tanh(.45*x/np.std(x)) * window
    x -= window * (x.mean()/np.mean(window))
    x *= min(10**(target/20)/np.std(x), 10**(-2/20)/np.max(np.abs(x)))
    return np.rint(x*32768).astype("<i2")


def export(name, seed, purpose, samples, bpm=None):
    path = EXPORT / (name + ".wav")
    copy = GAME / path.name
    with wave.open(str(path), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(samples.tobytes())
    shutil.copyfile(path, copy)
    with wave.open(str(path), "rb") as src:
        frames = src.getnframes()
        x = np.frombuffer(src.readframes(frames), "<i2") / 32768
    peak = 20*np.log10(np.max(np.abs(x)))
    rms = 10*np.log10(np.mean(x*x))
    if not (peak < -1 and -26 <= rms <= -12):
        raise ValueError((name, peak, rms))
    return dict(id=name, purpose=purpose, script="audio/scripts/generate_audio.py",
                seed=seed, export=str(path.relative_to(ROOT)), game_copy=str(copy.relative_to(ROOT)),
                frames=frames, duration_seconds=round(frames/RATE, 6), channels=1,
                sample_rate_hz=RATE, bit_depth=16, bus="BGM" if bpm else "SFX",
                bpm=bpm, loop=bool(bpm), loop_start_sample=0 if bpm else None,
                loop_end_sample=frames if bpm else None, peak_dbfs=round(float(peak), 4),
                rms_dbfs=round(float(rms), 4), status="generated")


def main():
    for folder in (EXPORT, GAME):
        folder.mkdir(exist_ok=True, parents=True)
    clips = []
    for stage, seed, bpm, level, purpose in [
        ("swim", 1081, 108, -24, "Marimba and aquatic pulse"),
        ("bike", 1321, 132, -24, "Syncopated synth bass and freewheel percussion"),
        ("run", 1481, 148, -21, "Double heartbeat and sprint lead"),
    ]:
        x = score(stage, bpm, np.random.default_rng(seed))
        clips.append(export("bgm_"+stage, seed, purpose, master(x, True, level), bpm))
    for name, seed, seconds, level, purpose in [
        ("countdown_beep", 201, .125, -18, "Countdown pip"),
        ("race_horn", 202, .52, -18, "GO downbeat"),
        ("swim_stroke", 203, .32, -20, "Hand entry and bubbles"),
        ("swim_perfect", 204, .145, -18, "Perfect octave"),
        ("qte_hit", 205, .114, -18, "Successful timing"),
        ("qte_miss", 206, .132, -18, "Muted miss knock"),
        ("bike_draft_whoosh", 207, .81, -19, "Draft ready chime and slipstream"),
        ("bike_boost", 208, .66, -19, "Slingshot or final kick"),
        ("run_step", 209, .146, -21, "Foot contact on promenade"),
        ("aid_pickup", 210, .61, -18, "Aid station bell"),
        ("bonk_warning", 211, 1., -22, "Exhaustion warning"),
        ("finish_fanfare", 212, 2.32, -17, "Finish cadence over surf"),
    ]:
        x = effect(name, seconds, np.random.default_rng(seed))
        clips.append(export("sfx_"+name, seed, purpose, master(x, False, level)))
    manifest = "# Loop sample offsets are zero-based with exclusive ends.\n"
    manifest += yaml.safe_dump({"clips": clips}, sort_keys=False)
    (EXPORT.parent / "manifest.yaml").write_text(manifest, encoding="utf-8")


if __name__ == "__main__":
    main()
