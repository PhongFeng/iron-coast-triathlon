# Iron Coast Triathlon — Project Memory

## Verified baseline
- Godot 4 `gl_compatibility`, single-threaded WebGL 2.0 export, deterministic 60 Hz race simulation. Keep presentation independent of simulation authority.
- M1 `bld_8d486a27f9c8896a` scored 100/100 with 96 passing tests and producer 4/5. M2 `bld_e2cefa1c0a95518c` scored 100/100 with 105 passing tests and producer 5/5. Preserve M2 as the visual regression reference.
- Preserve sunlit coastal morning art direction, high-contrast responsive HUD, five-stage ribbon, distinct Swim/T1/Bike/T2/Run mechanics, PB persistence and medal podium. Verify keyboard/mouse at 1280×720 and 1920×1080.

## M2 accepted asset contracts
- Blender 5.3 stylized low-poly PBR `athlete_rig.glb` has 6,868 tris, 20 bones, SwimCap/AeroHelmet toggles and NLA clips `SwimStroke`, `BikePedal`, `RunSprint`, `TransitionAction`, `Celebrate`.
- `road_bike.glb` has 4,972 tris and wheel, crankset and handlebar pivots. Preserve component motion and pedal/foot alignment.
- All six racers have distinct readable tri-suits. Preserve natural sprint posture, relaxed shoulders and reciprocal bent-arm swing. Reserve Celebrate for Finish. Review full animation cycles and T2→Run→Finish from the chase camera in Godot and Web.
- Reproducible `art/blender/*.py` → `art/exports/*.glb` → `game/assets/models/*.glb`. Include UVs, metallic-roughness materials, rigs/animations where applicable and update `art/manifest.yaml`.

## M3 next
- Build the coastal environment prop kit through Blender 5.3 MCP. Match M2 silhouettes, palette and material treatment. Reuse meshes and materials where practical. Preserve racer contrast, route landmarks and HUD legibility.
- Implement stylized water compatible with WebGL 2.0. Verify shader compilation, motion, shoreline readability and performance in an exported browser build with all six racers visible.
- Deliver adaptive procedural music for Swim/Bike/Run and 12 DSP SFX. Verify musical handoffs through T1/T2, event triggering, restart and Finish behavior.
- `audio/scripts/*.py` → `audio/exports/*.wav` → `game/assets/audio/*.wav`. Update `audio/manifest.yaml`. Require 44.1 kHz 16-bit WAV, peak < −1 dBFS and RMS −26 to −12 dBFS per file.

## M4 replay pacing
- M1 Gold is 5:20 (19,200 ticks), optimized finish 4:51.433. Target Gold 2:50–3:30 (10,200–12,600 ticks). Tune traversal, acceleration and stamina alongside thresholds while preserving discipline proportions and playable transitions.
- Synchronize `race_config.gd`, simulation, rivals, `docs/product/pace_check.py`, GDD and tests. Verify optimized/clean/baseline earn Gold/Silver/Bronze, inclusive cutoffs and five splits summing to total. Separate incompatible PB versions from `iron_coast_v1`.

## Delivery
- Retain automated regression coverage and producer gameplay-camera review. Never push or switch branches. Smitharness Merge Queue handles integration.
