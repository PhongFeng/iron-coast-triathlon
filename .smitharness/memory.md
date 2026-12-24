# Iron Coast Triathlon — Project Memory

## Verified baseline
- Godot 4 `gl_compatibility`, single-threaded WebGL 2.0, deterministic 60 Hz simulation. Keep presentation independent of simulation authority.
- M1 scored 100/100 (96 tests, producer 4/5). M2 scored 100/100 (105 tests, 5/5). Preserve M2 racer animation and silhouette references.
- M3 `bld_cf581405fb7157c0` earned producer 4/5. All 170 tests passed, 8/8 PBR GLBs, 15/15 WAVs, 13.04 MB Web bundle and zero Chrome console errors. Headless shutdown leaked eight resources, costing 12.5 points.
- Preserve sunlit coastal morning art, distinct Swim/T1/Bike/T2/Run mechanics, five-stage ribbon, PB persistence and medal podium. Verify keyboard/mouse and HUD contrast at 1280×720 and 1920×1080.

## Accepted presentation contracts
- Blender 5.3 `athlete_rig.glb` has 6,868 tris, 20 bones, SwimCap/AeroHelmet toggles and `SwimStroke`, `BikePedal`, `RunSprint`, `TransitionAction`, `Celebrate`. Preserve natural reciprocal bent-arm sprint, relaxed shoulders and six distinct suits. Celebrate only at Finish.
- `road_bike.glb` has 4,972 tris. Preserve wheel, crankset and handlebar pivots and pedal/foot alignment.
- Keep M3 buoys, numbered transition racks, red arch bridge, curved palms, AID canopy, checkered FINISH gantry and animated WebGL ocean. Review route visibility and racer contrast from the chase camera.
- `art/blender/*.py` → `art/exports/*.glb` → `game/assets/models/*.glb`. Require UVs, metallic-roughness PBR, applicable rigs/animations and `art/manifest.yaml`.
- Preserve three adaptive looping BGM tracks and 12 DSP SFX. Check T1/T2 handoffs, restart and Finish. `audio/scripts/*.py` → `audio/exports/*.wav` → `game/assets/audio/*.wav`. Update `audio/manifest.yaml`. Require 44.1 kHz 16-bit, peak < −1 dBFS and RMS −26 to −12 dBFS.

## M4 priorities
- Resolve `ERROR: 8 resources still in use at exit`. Identify owners with verbose headless diagnostics and isolated suites. Inspect test fixtures, materials and AudioManager stream references. Release owned objects, drain deferred deletion before quit and require clean process logs alongside passing assertions.
- Gold baseline 5:20 (19,200 ticks), optimized 4:51.433. Target 2:50–3:30 (10,200–12,600 ticks). Tune traversal, acceleration, stamina and rivals together. Preserve discipline proportions and playable transitions.
- Synchronize `race_config.gd`, simulation, `docs/product/pace_check.py`, GDD and tests. Require optimized ≤ Gold < clean ≤ Silver < baseline ≤ Bronze, inclusive boundaries and five splits summing to total. Separate incompatible PBs from `iron_coast_v1`.
- Add PB Ghost with versioned, deterministic playback independent of race outcomes. Add splash, golden drafting wind ribbons, dust, finish confetti and final HUD polish. Validate effects and ghost through restart, stage changes and Finish.
- Retain automated regressions, exported-browser checks and matched gameplay-camera review across all stages, especially T2→Run→Finish. Never push or switch branches. Smitharness Merge Queue handles integration.
