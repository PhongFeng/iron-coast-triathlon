# Iron Coast Triathlon — Project Memory

## Baseline
- Godot 4, `gl_compatibility`, single-threaded Web export. Preserve deterministic 60 Hz race simulation.
- M1 `bld_8d486a27f9c8896a` passed 96 tests and scored 100/100. Producer rated 4/5. Automated success establishes functional readiness. Visual quality and replay pacing still need producer review.
- Preserve the sunlit high-contrast UI, readable five-stage ribbon, distinct Swim/T1/Bike/T2/Run mechanics, PB persistence and medal podium. Verify keyboard/mouse interaction at 1280×720 and 1920×1080.

## M2–M4 art direction
- Replace primitive athlete and bicycle presentation with stylized low-poly Blender 5.3 PBR assets. Keep presentation separate from simulation authority.
- `athlete_rig.glb` needs a skinned armature and named NLA clips `SwimStroke`, `BikePedal`, `RunSprint`, `TransitionAction`, `Celebrate`. `road_bike.glb` needs animated wheels and crankset.
- Run must read as a natural sprint with relaxed shoulders and reciprocal bent-arm swing. Reserve overhead celebration for Finish. Review T2→Run and Run→Finish from the gameplay camera throughout the animation cycle.
- Verify imported clips, stage mapping, pedal/foot contact, wheel rotation and transitions in Godot and Web builds. Preserve the coastal morning palette and HUD readability.
- Reproducible assets follow `art/blender/*.py` → `art/exports/*.glb` → `game/assets/models/*.glb`. Include UVs, metallic-roughness materials, rig/animations where applicable and update `art/manifest.yaml`.

## M4 replay pacing
- M1 Gold cutoff is 5:20 (19,200 ticks). Documented optimized finish is 4:51.433. Target roughly 2:50–3:30 Gold (10,200–12,600 ticks) for repeat web sessions.
- Tune actual traversal and stamina alongside medal thresholds. Preserve relative discipline splits and playable transition windows. Keep the 60 Hz clock unchanged.
- Coordinate `race_config.gd`, simulation, rival pacing, `docs/product/pace_check.py`, GDD and regression tests. Verify optimized/clean/baseline earn Gold/Silver/Bronze respectively, inclusive medal boundaries, five splits summing to total and PB comparability across balance versions.

## Audio and delivery
- `audio/scripts/*.py` → `audio/exports/*.wav` → `game/assets/audio/*.wav`. Update `audio/manifest.yaml`. Use 44.1 kHz 16-bit WAV, peak below −1 dBFS and RMS −26 to −12 dBFS.
- Never push or switch branches. Smitharness Merge Queue handles integration.
