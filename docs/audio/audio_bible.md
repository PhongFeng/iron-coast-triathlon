# Iron Coast Triathlon audio

The race clock controls every judgment. Music sets the pace for each leg while the [HUD](../../ui/spec.md) shows the timing window. The three beds are stereo Ogg Vorbis at 44.1 kHz. Each repeats eight bars of 4/4 from sample zero through the exclusive end in the [manifest](../../audio/manifest.yaml).

| ACE-Step 1.5 bed | BPM | Seconds | Arrangement |
|---|---:|---:|---|
| bgm_swim.ogg | 112 | 17.143 | Mediterranean marimba, acoustic guitar and warm bass |
| bgm_bike.ogg | 134 | 14.328 | Coastal synth-funk, syncopated bass and acoustic percussion |
| bgm_run.ogg | 152 | 12.632 | Triumphant brass and strings over driving drums |

## One-shots

All twelve TangoFlux 515M effects use mono 44.1 kHz signed 16-bit PCM WAV. Disable looping, automatic trimming, normalization and compression on WAV import.

| File | Playback |
|---|---|
| sfx_countdown_beep.wav | Three short pips including the Start gesture |
| sfx_countdown_go.wav | Air horn on GO |
| sfx_swim_splash.wav | Hand entry on each swim period (−6 dB) |
| sfx_bike_freehub.wav | Ratchet on Bike entry, 8 dB quieter |
| sfx_footstep_run.wav | Shoe strike every second run period (−8 dB) |
| sfx_aid_drink.wav | Player aid pickup |
| sfx_transition_bell.wav | Successful transition action |
| sfx_ui_click.wav | Confirmed button press or missed transition action, pitched up for a Perfect swim stroke |
| sfx_draft_whoosh.wav | Draft engagement, pitched up for a slingshot or final kick |
| sfx_hit_bonk.wav | Once on entering exhaustion |
| sfx_crowd_cheer.wav | Finish crowd, 7 dB below its normal gain |
| sfx_finish_fanfare.wav | Finish melody over the crowd |

AudioManager routes two music players to BGM (−2.5 dB) and six reusable voices to SFX (−9.5 dB) before user gain. Both buses send to Master. Web uses sample playback with 60 ms configured output latency. Native players use the engine default. Swim starts with the first pip. T1 and T2 duck the current bed by 6 dB. Bike and Run crossfade over 250 ms. Pause retains playback positions and fade progress. Finish clears the race mix before the two result cues. Retry and Title release the previous attempt and detach all streams before playing the button click. Each one-shot detaches on completion.

## Regenerate and review

From the repository root with the local Smitharness environment and models installed, run

```sh
export PATH="$HOME/.smitharness/venv/bin:$PATH"
smitharness-media status
python audio/scripts/generate_audio.py --audition
smitharness-tool audio-verify --repo .
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game --import
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/test_runner.tscn -- --audio-only
```

The [driver](../../audio/scripts/generate_audio.py) calls audio-music with automatic looping disabled and audio-sfx with mono output. It stores takes in ignored `audio/.work/`. Add `--reuse` to repeat the DSP and encoding from those takes without inference. The manifest records prompts, seeds, source hashes, edits, decoded measurements and output hashes. Model or backend changes can change a seeded take. Recheck attacks and bar placement after fresh inference.

The driver resamples to 44.1 kHz, high-passes at 30 Hz and cuts each bed to the nearest sample for 32 beats. An equal-power overlap between attacks keeps the period intact. Run has a two-beat pickup. The encoder boundary falls just before a downbeat. One-shots use individually timed fades. The finish cue resamples a sustained TangoFlux brass note into an F-major fanfare at the Run tempo. A soft knee controls peaks before encoding. The driver checks the decoded files, copies them to `game/assets/audio/` and compares SHA-256 hashes.

Require peak **below −1 dBFS** and RMS **−26 to −12 dBFS inclusive** across every decoded sample, including tails and all channels. Inspect all 15 [spectrograms](../../audio/previews/) and require passed and game_synced for each file. Listen to each `audio/.work/repeat_bgm_*.wav` through three joins, including the start of the fourth cycle. Reject a click, silence gap or displaced beat. Keep Ogg import looping enabled at offset zero. Recheck Web unlock, pause, transitions and restart after import changes.
