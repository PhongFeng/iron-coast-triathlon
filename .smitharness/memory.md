# Iron Coast Triathlon — Project Memory

## Accepted release baseline
- M4 `bld_128db4a29a1f12da` scored 100/100, producer 5/5. 277/277 headless tests, zero exit resource leaks, 8/8 PBR GLBs, 15/15 procedural WAVs, 13.08 MB WebGL bundle, 19 verified live Chrome transitions and zero console errors.
- Godot 4 `gl_compatibility`, single-threaded WebGL 2.0, deterministic 60 Hz simulation. Keep presentation independent of authoritative race state.
- M1→M4 producer ratings were 4/5, 5/5, 4/5, 5/5. M1 and M2 both scored 100 despite visible presentation differences. M3 passed 170 tests but lost 12.5 points to eight resources retained at exit. Preserve independent functional, teardown and playtest gates.

## Gameplay and persistence
- Preserve Swim→T1→Bike→T2→Run→Finish, distinct discipline mechanics, stamina choices, competitive rivals and readable transitions.
- Accepted arcade Gold cutoff is 2:58 (10,680 ticks), replacing 5:20. Keep movement, acceleration, stamina, rivals and medals synchronized across `race_config.gd`, simulation, `docs/product/pace_check.py`, GDD and tests.
- Require optimized ≤ Gold < clean ≤ Silver < baseline ≤ Bronze. Test each cutoff and cutoff+1. Five splits must sum exactly to finish ticks.
- Preserve `iron_coast_v2` PB Ghost and isolate legacy v1 records. Version incompatible balance changes. Ghost and VFX must never affect collisions, drafting, stamina, standings, splits or medals.

## Accepted presentation
- Preserve sunlit coastal morning, animated ocean, buoys, numbered racks, red arch bridge, curved palms, AID canopy and checkered FINISH gantry.
- `athlete_rig.glb` has 6,868 tris, 20 bones, SwimCap/AeroHelmet toggles and SwimStroke, BikePedal, RunSprint, TransitionAction, Celebrate clips. Preserve six distinct suits, reciprocal bent-arm sprint and relaxed shoulders. Celebrate only at Finish.
- `road_bike.glb` has 4,972 tris. Preserve wheel, crankset and handlebar pivots and pedal/foot alignment.
- Preserve splash, current chevrons, golden slipstream ribbons, FOV stretch, dust, finish confetti, five-stage ribbon and six-racer podium HUD.
- Blender 5.3 scripts in `art/blender/` → `art/exports/` → `game/assets/models/`. Require UVs, metallic-roughness PBR, applicable rigs/clips and `art/manifest.yaml`.
- Preserve three adaptive BGM loops and 12 DSP SFX. `audio/scripts/` → `audio/exports/` → `game/assets/audio/`. Maintain `audio/manifest.yaml`, 44.1 kHz 16-bit WAV, peak < −1 dBFS and RMS −26 to −12 dBFS.

## Regression gates
- Capture complete headless logs through shutdown. Require passing assertions, zero exit status and no resource or ObjectDB leak diagnostics.
- Exercise exported Chrome gameplay, ghost, effects, audio handoffs, restart and Finish. Retain matched chase-camera review at 1280×720 and 1920×1080 for pose, route visibility, HUD contrast and keyboard/mouse focus.
- Treat M4 metrics as regression references. Investigate bundle growth and coverage losses. Never push or switch branches. Smitharness Merge Queue handles integration.
