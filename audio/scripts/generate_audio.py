"""Rebuild Iron Coast music and Foley with the Smitharness Python environment."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess

import numpy as np
import soundfile as sf
import yaml
from scipy import signal

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / "audio"
WORK = AUDIO / ".work"
STAGE = WORK / "masters"
EXPORT = AUDIO / "exports"
GAME = ROOT / "game/assets/audio"
RATE = 44100

# seed, tempo, generation seconds, prompt
MUSIC = {
    "bgm_swim": (101, 112, 24, "Sunlit Mediterranean triathlon, bright syncopated marimba melody, rhythmic nylon acoustic guitar, warm electric bass, crisp shakers and steady kick, breezy upbeat four bar repeating groove, instrumental, no vocals, no intro, no breakdown"),
    "bgm_bike": (102, 134, 24, "Fast coastal synth-funk, punchy syncopated electric bass, sparkling analog synth riffs, muted funk rhythm guitar, acoustic percussion, tight four on the floor kick and congas, steady repeating four bar groove, energetic cycling, instrumental no vocals"),
    "bgm_run": (153, 152, 22, "Epic triumphant stadium rock sports anthem, blaring orchestral brass fanfare, soaring heroic trumpet melody and sweeping string section over relentless pounding live rock drums, driving fast sprint rhythm, continuous full band, major key, instrumental"),
}
# seed, generation seconds, prompt
FOLEY = {
    "swim_splash": (201, 2, "One crisp splash as a freestyle swimmer's hand enters sea water, close bubbly spray and droplets, clean isolated recording"),
    "bike_freehub": (202, 3, "Close up of a racing bicycle freehub coasting, very fast rhythmic metallic ratchet clicks buzzing smoothly, clean mechanical sound"),
    "footstep_run": (303, 3, "Fast footsteps of a runner jogging on a hard concrete sidewalk, rhythmic heavy thuds of sneakers slapping pavement, professional Foley recording, nothing else"),
    "aid_drink": (204, 2, "Short refreshing liquid glug and gulp of water from a plastic sports bottle, close up bubbles, isolated"),
    "transition_bell": (205, 3, "Single bright bicycle bell ding, crisp metal strike with a clear high pitched ringing decay, close clean recording"),
    "draft_whoosh": (206, 2, "A quick airy stereo whoosh of wind rushing past at high speed, smooth rising then falling swish, isolated"),
    "countdown_beep": (207, 2, "Single short clean electronic timer beep, digital stopwatch pip, bright mid pitch, dry isolated sound"),
    "countdown_go": (208, 2, "Short loud bright air horn blast starting a sports race, clear high two tone horn, dry isolated recording"),
    "hit_bonk": (309, 2, "A comical hollow bonk on a wooden block, a single low resonant knocking sound with a quick decay, clean studio sound effect"),
    "crowd_cheer": (210, 5, "Excited outdoor sports crowd cheering loudly in unison, joyful whoops and many hands applauding at the finish line, no music"),
    "finish_fanfare": (211, 5, "Short triumphant victory fanfare played by a bright trumpet brass section, rising notes resolving to a sustained major chord with cymbal crash, instrumental"),
    "ui_click": (212, 2, "One crisp light click of a tactile plastic push button, small spring snap, very short dry clean recording"),
}
FOLEY = {"sfx_" + k: v for k, v in FOLEY.items()}


def generate(name):
    path = WORK / ("take_" + name + ".wav")
    if name in MUSIC:
        seed, bpm, seconds, prompt = MUSIC[name]
        args = ["audio-music", "--bpm", str(bpm), "--no-loop"]
    else:
        seed, seconds, prompt = FOLEY[name]
        args = ["audio-sfx"]
    print("Generating", name, flush=True)
    subprocess.run(["smitharness-media", *args, "--prompt", prompt, "--duration",
                    str(seconds), "--seed", str(seed), "--out", path,
                    "--preview", WORK / (name + ".png")], check=True, cwd=WORK)


def stable_serial(path, seed):
    """Replace libsndfile's random Ogg stream ID and recompute page CRCs."""
    data = bytearray(path.read_bytes())
    table = []
    for i in range(256):
        crc = i << 24
        for _ in range(8):
            crc = ((crc << 1) ^ (0x04C11DB7 if crc >> 31 else 0)) & 0xffffffff
        table.append(crc)
    pos = 0
    while pos < len(data):
        if data[pos:pos+4] != b'OggS':
            raise ValueError("Invalid Ogg page")
        header = pos + 27 + data[pos+26]
        end = header + sum(data[pos+27:header])
        data[pos+14:pos+18] = seed.to_bytes(4, 'little')
        data[pos+22:pos+26] = bytes(4)
        crc = 0
        for byte in data[pos:end]:
            crc = ((crc << 8) & 0xffffffff) ^ table[(crc >> 24) ^ byte]
        data[pos+22:pos+26] = crc.to_bytes(4, 'little')
        pos = end
    path.write_bytes(data)


def levels(x):
    return 20 * np.log10([np.max(np.abs(x)), np.sqrt(np.mean(x*x))])


def cut_loop(x, bpm):
    # Blend between attacks. Run opens with a two-beat pickup.
    first, last, downbeat = (480, 620, 770) if bpm == 152 else (60, 170, 0)
    n = round(32 * 60 * RATE / bpm)
    start, end = round(first * RATE / 1000), round(last * RATE / 1000)
    phase = np.linspace(0, np.pi/2, end - start)[:, None]
    y = x[:n].copy()
    y[:start] = x[n:n+start]
    y[start:end] = x[n+start:n+end] * np.cos(phase) + x[start:end] * np.sin(phase)
    # Put the codec boundary just ahead of the attack at a low-energy sample.
    beat = round(downbeat * RATE / 1000) or n
    a, b = beat - round(.035 * RATE), beat - round(.015 * RATE)
    cut = int(a + np.argmin(np.abs(y[a:b]).sum(axis=1) + np.abs(y[a-1:b-1]).sum(axis=1)))
    return np.roll(y, -cut, axis=0), dict(beats=32, equal_power_ms=[first, last], rotate_samples=-cut)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fanfare(tone, params):
    # Play the sustained C from the brass take as a short F-major finish.
    # Each entry gives onset and duration in eighth notes, then pitch ratios.
    score = [(0, 1, [2/3]), (1, 1, [2/3]), (2, 2, [5/6]), (4, 2, [1]),
             (6, 8, [2/3, 5/6, 1, 4/3])]
    params.update(eighth_notes=score, bpm=152)
    eighth = RATE * 30 / 152
    out = np.zeros((round(14 * eighth), 1))
    for beat, length, pitches in score:
        start = round(beat * eighth)
        size = round((beat + length) * eighth) - start
        t = np.arange(size) / RATE
        env = np.minimum(t / .018, 1) * np.minimum((t[-1] - t) / (.4 if length > 2 else .05), 1)
        for pitch in pitches:
            note = signal.resample(tone[:, 0], round(len(tone) / pitch))[:size]
            out[start:start+size, 0] += note * env / np.sqrt(len(pitches))
    return out


def finish(name):
    music = name in MUSIC
    seed, *tempo, seconds, prompt = MUSIC[name] if music else FOLEY[name]
    bpm = tempo[0] if music else None
    source = WORK / ("take_" + name + ".wav")
    x, sr = sf.read(source, always_2d=True)
    source_frames = len(x)
    if (music and x.shape[1] != 2) or (not music and len(x) < round(sr * EDITS[name[4:]][1])):
        raise ValueError(f"Unexpected take format or length, review {name}")
    if sr != RATE:
        x = signal.resample_poly(x, RATE, sr, axis=0)
    x = signal.sosfilt(signal.butter(2, 30, 'highpass', fs=RATE, output='sos'), x, axis=0)
    if music:
        y, params = cut_loop(x, bpm)
        target = -16
        params.update(vorbis_compression_level=0.55, serial=seed)
    else:
        start, stop, attack, release, target = EDITS[name[4:]]
        y = x[round(start * RATE):round(stop * RATE)].mean(axis=1, keepdims=True)
        params = dict(trim_seconds=[start, stop], fades_ms=[attack, release])
        if name == "sfx_finish_fanfare":
            y = fanfare(y, params)
        for ms, view in [(attack, y), (release, y[::-1])]:
            n = round(ms * RATE / 1000)
            view[:n, 0] *= np.sin(np.linspace(0, np.pi/2, n))**2

    _, rms = levels(y)
    gain = target - rms
    y *= 10**(gain / 20)
    # Smooth knee with unity slope at the threshold. Leave headroom for Vorbis.
    ceiling = .76 if music else .81
    knee = .56
    hot = np.abs(y) > knee
    width = ceiling - knee
    y[hot] = np.sign(y[hot]) * (knee + width * np.tanh((np.abs(y[hot]) - knee) / width))
    params.update(highpass_hz=30, target_rms_dbfs=target, gain_db=float(gain),
                  soft_knee=knee, ceiling=ceiling)
    path = STAGE / (name + (".ogg" if music else ".wav"))
    if music:
        sf.write(path, y, RATE, subtype="VORBIS", compression_level=0.55)
        stable_serial(path, seed)
    else:
        sf.write(path, y, RATE, subtype="PCM_16")
    decoded, rate = sf.read(path, always_2d=True)
    peak, rms = levels(decoded)
    print(name, decoded.shape, "dBFS peak %.3f RMS %.3f" % (peak, rms))
    if rate != RATE or decoded.shape != y.shape or not (peak < -1 and -26 <= rms <= -12):
        raise ValueError(f"Out of spec: {name}")
    info = sf.info(path)
    if info.subtype != ("VORBIS" if music else "PCM_16"):
        raise ValueError(info)
    n = len(decoded)
    if music:
        step = np.max(abs(decoded[-1] - decoded[0]))
        seam = np.vstack([decoded[-1102:], decoded[:1102]])
        if step > .05 or levels(seam)[1] < -40:
            raise ValueError(f"Check seam of {name}: {step}, {levels(seam)}")
    return dict(id=name, script="audio/scripts/generate_audio.py",
                model="ACE-Step 1.5" if music else "TangoFlux 515M",
                engine="audio-music" if music else "audio-sfx", prompt=prompt,
                seed=seed, requested_seconds=seconds, source_rate_hz=sr, source_frames=source_frames,
                source_sha256=digest(source), processing=params,
                export=str((EXPORT / path.name).relative_to(ROOT)), game_copy=str((GAME / path.name).relative_to(ROOT)),
                preview=f"audio/previews/{name}.png", format=info.format, codec=info.subtype, bit_depth=None if music else 16,
                frames=n, duration_seconds=round(n / RATE, 7), channels=info.channels,
                sample_rate_hz=rate, bus="BGM" if music else "SFX", bpm=bpm,
                loop=music, loop_start_sample=0 if music else None, loop_end_sample=n if music else None,
                peak_dbfs=round(float(peak), 4), rms_dbfs=round(float(rms), 4),
                sha256=digest(path), status="generated")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reuse", action="store_true", help="finish existing local takes")
    parser.add_argument("--audition", action="store_true", help="write three cycles plus a fourth downbeat")
    args = parser.parse_args()
    STAGE.mkdir(parents=True, exist_ok=True)
    EXPORT.mkdir(exist_ok=True)
    GAME.mkdir(parents=True, exist_ok=True)
    manifest = AUDIO / "manifest.yaml"
    previous = yaml.safe_load(manifest.read_text())["clips"] if manifest.exists() else []
    names = [*MUSIC, *FOLEY]
    if not args.reuse:
        for name in names:
            generate(name)
    clips = [finish(name) for name in names]
    for clip in clips:
        dest = ROOT / clip["game_copy"]
        master = ROOT / clip["export"]
        (STAGE / master.name).replace(master)
        shutil.copyfile(master, dest)
        if digest(master) != clip["sha256"] or digest(dest) != clip["sha256"]:
            raise IOError(f"Copy mismatch: {dest}")
        if args.audition and clip["loop"]:
            x, rate = sf.read(dest)
            sf.write(WORK / ("repeat_" + clip["id"] + ".wav"),
                     np.vstack([x, x, x, x[:rate]]), rate, subtype="PCM_24")
    # Retire only previously managed files, including their obsolete Godot imports.
    current = {clip["export"] for clip in clips}
    for clip in previous:
        old = ROOT / clip["export"]
        if old.parent == EXPORT and clip["export"] not in current:
            old.unlink(missing_ok=True)
            (GAME / old.name).unlink(missing_ok=True)
            (GAME / (old.name + ".import")).unlink(missing_ok=True)
    manifest.write_text(yaml.safe_dump({"clips": clips}, sort_keys=False, width=100))


# Source in/out (seconds), attack/release (ms), RMS target (dBFS).
EDITS = {
    "footstep_run": (2.06, 2.42, 7, 90, -21),
    "countdown_beep": (.81, .957, 3, 12, -18),
    "countdown_go": (.705, 1.175, 12, 140, -18),
    "hit_bonk": (.275, .601, 4, 85, -19),
    "crowd_cheer": (.18, 4.93, 160, 1450, -20),
    "finish_fanfare": (1.45, 4.35, 10, 250, -17),
    "ui_click": (.792, .921, 3, 28, -21),
    "swim_splash": (0, .63, 2, 150, -21),
    "bike_freehub": (1.10, 2.33, 28, 220, -21),
    "aid_drink": (.60, 1.23, 6, 80, -18),
    "transition_bell": (.765, 1.74, 8, 220, -20),
    "draft_whoosh": (.27, 1.55, 260, 670, -19),
}


if __name__ == "__main__":
    main()
