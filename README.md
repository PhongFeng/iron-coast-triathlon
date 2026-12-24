# Iron Coast Triathlon

Stylized low-poly 3D coastal triathlon racing game: Swim -> T1 QTE -> Bike Drafting -> T2 QTE -> Run Final Kick with Heart-Rate Zones, 5 AI rivals, and PB Ghost.

> Managed & continuously iterated by **Smitharness v2** (Godot 4 3D · WebGL 2.0 · Blender PBR · Procedural Audio).

## Repository Layout
- `docs/product/` — Game Design Document (GDD), Art Bible, Audio Bible, Milestones, Release Readiness Criteria (RRC)
- `docs/tech/` — Technical architecture & WebGL 3D performance budgets
- `art/` — Blender Python generators (`blender/`), 4-angle turntable renders (`previews/`), PBR `.glb` exports (`exports/`), `manifest.yaml`
- `audio/` — Python DSP scripts (`scripts/`), `.wav` exports (`exports/`), `manifest.yaml`
- `ui/` — UI/HUD specification and theme tokens
- `game/` — Godot 4 3D project (`project.godot`, `scenes/`, `scripts/`, `assets/`, `tests/`)
- `.smitharness/` — Git-versioned project memory, distilled lessons, and per-build Scorecards
