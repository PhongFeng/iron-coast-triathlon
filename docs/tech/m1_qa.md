# M1 race regression and WebGL QA

Run from the repository root on macOS with Godot 4.8.stable.official.6b1d9928d, Chrome and Smitharness. Godot needs writable user data for the temporary PB files. Browser QA needs loopback access.

```sh
export PATH=/Users/phong/.smitharness/venv/bin:/Applications/Godot.app/Contents/MacOS:$PATH
mkdir -p game/build/web
Godot --headless --path game --import
Godot --headless --path game res://tests/test_runner.tscn
Godot --headless --path game --export-release Web build/web/index.html
smitharness-tool godot-verify --repo .
smitharness-tool web-qa --repo . --out /tmp/m1-web-qa
```

## Headless results

Import and runner exited 0. The runner printed 96 passing cases in SMITHARNESS_TESTS_JSON. Smitharness independently reported import_ok, tests_ok and passed with 96 cases and no errors. The final direct run had no script errors or shutdown warnings.

- The main scene received Start, pause, resume and race inputs through a full 2,000 m finish before any preview key. The test tracked Swim → T1 → Bike → T2 → Run → Finish, five splits and a saved PB. A subsequent F7 sequence left the save unchanged. Play Again reset the athlete, trace and clock with PB eligibility restored.
- Both transitions held the boundary for 330 ticks with misses and 132 ticks with perfect inputs, saving 198 ticks (3.30 seconds) each. The suite also checked swim rhythm, launch acceleration and timing windows.
- Matched one-second sprints consumed 2.5 stamina solo and 1.375 in the wake, a 45% saving. Checks covered draft limits, lost alignment, slingshot speed and cooldown. Bonk restored 18 stamina in 360 ticks and released on the following tick. All four aids were tested inside and outside pickup range, along with single use, kick gating and exhaustion.
- Five named rivals had distinct finish times and the expected lanes and transition splits. Rankings matched sorted times. The neutral run earned Bronze. Separate cases checked medal boundaries, course sampling, terrain, markers and geometry budget.

## Browser verification

The existing Web preset uses gl_compatibility with thread support disabled. The local release at game/build/web/index.html totaled 32,470,074 bytes for nine deployable files, below 35 MB. To measure the uncompressed build excluding editor metadata, run the following command.

```sh
wc -c game/build/web/index.{html,js,wasm,pck,png,icon.png,apple-touch-icon.png,audio.worklet.js,audio.position.worklet.js}
```

Smitharness exported and served its own copy of the Web preset under /tmp/m1-web-qa/web. Export and browser QA both passed with exit 0. The nine-file archive measured 9.32 MB. Chrome found a nonblank canvas (pixel standard deviation 93.10), reported a 4,075 ms load time and logged zero console or page errors.

The script clicks Start, holds A and W, taps Space three times, pauses and resumes. It then pauses again and clicks Title because F7 during play would skip Swim. Six F7 taps cover the preview sequence, with E and W on Bike and D and W on Run. Enter activates the focused Play Again button. An earlier miss on Title produced identical paused frames and failed the difference check. The corrected click at (0.50, 0.71) passed.

All 11 captures in /tmp/m1-web-qa/screenshots were visually reviewed. Each comparison used a minimum difference of 1.0. The harness checks pixel changes automatically. The stage labels and scene details below were checked visually.

| Capture (web_*.png) | Compared with | Difference | Observed world and HUD |
| --- | --- | ---: | --- |
| title | — | — | Swimmers at the buoy line, Start and course guide |
| swim | title | 47.84 | Swim at 8 m, rhythm and effort panels |
| pause | swim | 57.49 | Paused menu with Resume, volume, Restart and Title |
| resumed | pause | 60.62 | Swimmers at 11 m with clock advancing |
| preview_swim | title | 49.21 | Preview Swim at 1 m, field together in the water |
| t1 | preview_swim | 71.43 | 300 m road gate, Wetsuit, Helmet and Bike Mount |
| bike | t1 | 62.36 | Cyclists at 304 m on asphalt, cadence and draft prompts |
| t2 | bike | 68.12 | 1,400 m promenade gate, Bike Rack, Shoes and Sprint Out |
| run | t2 | 60.74 | Runners at 1,402 m facing palms, rhythm and kick distance |
| finish | run | 103.14 | Finish arch, preview podium, fifth of six, Bronze at 5:52.617, five splits and no saved PB |
| retry | finish | 101.19 | Normal Swim at 0 m, clock at 0:01.167, no preview label |
