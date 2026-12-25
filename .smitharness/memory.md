# Iron Coast Triathlon — Project Memory

## Accepted release baseline
- M6 `bld_74fdc564ec743d21` passed 7/7 zero-retry, engineering 100/100, producer 5/5, 471/471 headless tests, 12.72 MB WebGL bundle. First live Scorecard v2 Aesthetic Critic scored 69/100. Use its findings for M7 polish and retain separate engineering, aesthetic and producer assessments.
- Godot 4 `gl_compatibility`, single-threaded WebGL 2.0, deterministic 60 Hz simulation. Presentation consumes authoritative race state without modifying it.
- M3 passed 170 tests but retained eight resources at exit. M4 restored clean shutdown and verified 19 Chrome transitions. Preserve both gates.

## Gameplay and persistence
- Preserve Swim→T1→Bike→T2→Run→Finish, distinct discipline mechanics, stamina decisions, competitive rivals and readable transitions.
- Gold is 2:58 (10,680 ticks). Synchronize movement, acceleration, stamina, rivals and medals across `race_config.gd`, simulation, `docs/product/pace_check.py`, GDD and tests.
- Require optimized ≤ Gold < clean ≤ Silver < baseline ≤ Bronze. Test each cutoff and cutoff+1. Five splits must sum exactly to finish ticks.
- Preserve `iron_coast_v2` records and exclude legacy v1 ghosts. Version incompatible balance changes. Ghost and VFX cannot affect collisions, drafting, stamina, standings, splits or medals.

## Accepted presentation
- Preserve sunlit coastal morning, animated ocean, layered mountain ridges, buoys, numbered racks, red arch bridge, curved palms, AID canopy and checkered FINISH gantry.
- `athlete_rig.glb` has 6,868 tris, 20 bones, SwimCap/AeroHelmet toggles and SwimStroke, BikePedal, RunSprint, TransitionAction, Celebrate clips. Preserve six distinct suits, bent-arm sprint and relaxed shoulders. Celebrate only at Finish.
- `road_bike.glb` has 4,972 tris. Preserve wheel, crankset and handlebar pivots and pedal/foot alignment.
- Preserve splash, current chevrons, golden slipstream ribbons, FOV stretch, dust, confetti, five-stage ribbon and six-racer podium.
- Keep bright YOU/你 player marker, distinct PB Ghost label and toggle, bilingual ZH/EN UI and subsetted CJK font. Verify glyph coverage whenever translations change.
- Blender 5.3 scripts in `art/blender/` → `art/exports/` → `game/assets/models/`. Require UVs, metallic-roughness PBR, applicable rigs/clips and `art/manifest.yaml`.

## Audio and regression gates
- Preserve three adaptive BGM loops and 12 DSP SFX. `audio/scripts/` → `audio/exports/` → `game/assets/audio/`. Maintain `audio/manifest.yaml`, 44.1 kHz 16-bit WAV, peak < −1 dBFS and RMS −26 to −12 dBFS.
- Preserve M6 WebGL `PLAYBACK_TYPE_SAMPLE`, 60 ms latency, rebalanced BGM/SFX and Pause sliders. Listen through transitions, overlapping effects, pause/resume and restart in exported Chrome.
- Require passing assertions, zero exit status and complete shutdown logs free of resource/ObjectDB leaks. Preserve Chrome transition coverage and zero console errors.
- Review matched chase-camera captures for every stage and Finish at 1280×720 and 1920×1080 in both languages. Check racer identity, scenery depth, route visibility, HUD contrast and keyboard/mouse focus.
- Investigate bundle growth and coverage losses against M6. Never push or switch branches. Smitharness Merge Queue handles integration.
