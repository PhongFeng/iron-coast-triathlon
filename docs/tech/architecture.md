# Iron Coast Triathlon • runtime contract

This is the implementation target for the starter project. [Race rules](../product/gdd.md) own balance, [UI](../../ui/spec.md) owns presentation and [budgets](budgets.yaml) apply to the complete race.

## Scene and platform

Godot 4.8, desktop browser first, native macOS and Windows second. Keep `rendering/renderer/rendering_method="gl_compatibility"` for WebGL 2.0 and `variant/thread_support=false` in game/export_presets.cfg. Finish each tick on the main thread. No worker, cross-origin isolation or network dependency.

Build res://scenes/main.tscn around a race controller, course view, six athlete views, optional ghost, Camera3D chase rig and CanvasLayer screens. Use WorldEnvironment with ProceduralSkyMaterial, one DirectionalLight3D, StandardMaterial3D and simple vertex waves. Avoid compute, volumetrics and real-time GI. Pool scenery by distance. Visual interpolation, animation, particles and audio never advance the simulation.

GameState owns phase, active RaceState and save I/O. AudioManager consumes events and applies bus levels. One controller samples input and calls the pure simulation at 60 Hz in _physics_process. Screens subscribe once and read a snapshot on mount. Keep UI processing active while paused.

## Data and sampling

- `RaceState` holds course_id ("iron_coast_v2"), seed, phase, countdown_ticks, elapsed_ticks, player, rivals in GDD order, ghost trace and pending events. MENU → COUNTDOWN (180 ticks) → PLAYING → RESULTS. PAUSED retains the previous countdown or playing phase. Restart creates fresh state and resets all queues. Menu abandons the attempt.
- Each `AthleteState` holds id, stage, stage_ticks, progress_m, lateral_offset, speed_mps, stamina, hr_bpm, zone, bonked, rhythm_grade and expiry tick, judged beat index, three QTE grades and points, draft_target_id, charge_ticks, boost_ticks, cooldown_ticks, pickup_mask, kick_used, kick_active, splits_ticks and nullable finish_ticks. Initialize at Swim, 0 m, player lane 0, GDD rival lanes, zero timers, empty results and GDD vitals.
- `Course.sample(progress_m: float, lateral_offset: float) -> CourseSample` clamps to [0,2000] and [−3,3] metres. Return position, forward, right, up, grade and surface. Bake the centerline at 1 m stations by arc length. Interpolate adjacent positions, normalize tangent, use right = forward.cross(Vector3.UP).normalized() and up = right.cross(forward). Offset by right × lateral_offset, positive to rider right. Y up, initial heading −Z. For grade g use vertical rise per metre g / sqrt(1+g²), with horizontal length 1 / sqrt(1+g²). Use the exact GDD grade at the queried distance for physics. Water ends at 300, asphalt at 1400, promenade includes 2000. Anchor T1 and T2 on the corresponding boundary pads. Stage is explicit because two stages share each pad.
- Athlete views, pickup markers, camera and ghost use this sampler. Steering changes only lateral_offset. Neither curvature nor mesh collisions change progress. Use 64-bit GDScript floats for scalar integration. Keep a leg-local distance accumulator and derive progress_m from leg start + distance.

## Tick contract

`RaceSim.reset(seed: int) -> RaceState` and `RaceSim.step(state: RaceState, input: InputFrame) -> Array[RaceEvent]` mutate only owned race data. A call advances one fixed tick unless paused or in a static screen. No wall time, physics queries or global randomness. Seed any cosmetic variation separately.

1. Route pause before simulation. At GO initialize elapsed_ticks to zero. First moving tick is the next call. Capture all pre-step positions and stages. Increment elapsed_ticks and each active stage_ticks by one.
2. During T1/T2 process only QTE edges, expiry and HR recovery. Lock duration as in GDD. Otherwise resolve rhythm at the incremented local tick, then effort, kick, draft and grade against pre-step state. A timed effect of N ticks includes its activation tick. Apply steering and speed limits, then add updated speed / 60 to leg distance. Apply stamina, pickup crossings (old < marker ≤ new, use updated lane), Bonk and HR. Clamp resources. Snap stamina within 1e-9 of a threshold to that threshold to avoid an extra recovery tick. Decrement active timers after use.
3. On reaching 300, 1400 or 2000 clamp exactly, discard excess, stop and enter T1, T2 or Finish respectively. On transition completion enter Bike or Run at the same position. Append outgoing stage_ticks exactly once, reset stage_ticks and transient stage effects. Carry vitals, Bonk, lane and collected items. New stage consumes input starting next tick. Splits are durations in Swim, T1, Bike, T2, Run order. Their sum equals finish_ticks, including misses and excluding countdown and pause.
4. Resolve all six athletes before ranking. Finished racers lead by ascending finish_ticks, then unfinished by descending progress_m, later stage first on equality, then earlier entry tick, then stable id (player first). Freeze results on the player's crossing. Exclude ghost. Compare raw ticks before formatting nearest millisecond. Emit events after committing the entire tick.

## Input and event boundary

Map move_forward/back/left/right and pause_game to existing keys, add sprint, beat, draft and kick per GDD. `InputFrame` contains steer (−1/0/+1), push/ease/sprint/draft held booleans, draft release and ordered fresh left/right/beat/kick edges. Buffer non-echo events until the next tick and consume once. Ignore held keys as QTE edges. Flush edges on stage changes, pause and restart. On focus loss pause and clear holds. UI accept consumes its own event. Escape and menu actions go through GameState outside the clock.

GameState publishes the following signals with immutable payloads. Only the controller writes race state.

| Signal | Consumer |
|---|---|
| state_changed(phase), stage_changed(id, stage, elapsed_ticks) | Screen router, kit and camera |
| hud_updated(snapshot) | Each active tick sends player fields, rank, elapsed_ticks, next beat tick/key, ghost delta and next pickup |
| beat_judged(stage, index, grade, points), split_recorded(id, stage, ticks) | Timing ring, split banner and sound |
| effect_changed(id, kind, active), pickup_taken(id, index) | Draft, boost, Bonk, kick and item feedback |
| race_finished(result), save_failed(reason) | Results with place, medal, five splits, ticks, previous PB, new PB flag and storage status |

## Local persistence

Use FileAccess and JSON at `user://smitharness_save.json`. Version 2 fields are version, course_id, best_score, master_volume (0.85), sfx_volume (1), bgm_volume (1), ghost_enabled (true), pb_ticks (null), pb_splits_ticks (empty array), pb_trace (empty array). Clamp finite gains to [0,1]. Read volume settings, ghost preference and best score independently of the record. On loading version 1, keep the complete original dictionary in memory and write it under `legacy_v1` on the next save. Preserve this optional archive on subsequent writes. Only top-level records with version 2 and course_id `iron_coast_v2` can supply a PB or ghost. Never compare archived times or sample archived traces. Reject invalid types, mismatched course/version, nonpositive split durations, wrong count or inconsistent sum for PB data. Missing or unreadable saves use defaults.

Record [tick, progress_m, lateral_offset, stage] at GO, every six ticks, stage changes and Finish, deduplicated by tick. Validate strictly increasing ticks from 0 to PB, bounded lanes, monotone distance from 0 to 2000 and stage order. Discard corrupt trace independently. Interpolate positions at elapsed tick, hold previous stage until change. Delta = current ticks minus interpolated ghost arrival ticks at the same stage and distance, using stage entry during transitions. Positive means behind. Hide when unavailable.

Only a strictly faster normal finish replaces the entire PB. Save settings on commit. Write and validate a temporary sibling before replacement, retain old data on failure and report session-only status. Browser storage can be cleared. No partial run resume.

## Deterministic verification

Expose test-only `reset_for_test(seed)`, `advance_ticks(n, frames_by_tick)` (one-based, absent = neutral), `snapshot()` (deep copy including timers, splits and event log) and `load_fixture(snapshot)` (validated boundary state). Use the same step function, isolated in-memory saves and no production shortcuts. Replaying seed 42 twice must yield identical snapshots. Render at different frame rates against the same ticks.

Extend game/tests/run_tests.gd for every gameplay change. Assert all [reference splits](../product/gdd.md#time-medals-and-validation) exactly, pause invariance, boundary overshoot, ±5/6/12/13 timing, zero-input transitions, 360-tick Bonk, charge loss, pickup once, kick lockout, tied ranks, medal cutoff ±1 tick and corrupt save recovery. Run `smitharness-tool godot-verify --repo .` and require passed true with no script or parse errors.

For playable builds maintain .smitharness/qa_script.json with real Chrome keyboard and mouse inputs through menu, Swim, T1, Bike, T2, Run, Finish, retry, pause and reload. Capture each stage at both UI sizes and require nonblank canvas, zero browser errors and pixel change via diff_from against the previous distinct screen. Check PB ghost after reload. Follow the [GLB](../art/art_bible.md) and [WAV](../audio/audio_bible.md) gates before Web export.

## Simulation integration

Call `GameState.start_race(seed, eligible, sampler)` once and `GameState.step_race(frame)` once per physics tick. Pass false for eligibility on practice or assisted attempts. Use `GameState.set_state("PAUSED")` to suspend stepping and restore `GameState.race.phase` on resume. The starter score API remains separate. The standalone equivalent is `RaceSimulation.new(sampler)`, then `reset(seed)` and `step(state, frame)`. RaceState is nested under RaceSimulation. Player id is 0, followed by ids 1–5 in roster order.

The optional sampler takes distance and lane in metres. Supply a dictionary or object with fractional `grade` and/or `current` (positive assists swimming). Missing fields use RaceConfig defaults. Frames are dictionaries with the held fields above, `draft_released` and an ordered `edges` array of `left`, `right`, `beat` and `kick` strings. Omitted fields are neutral. Use `RaceConfig.Stage` for stage comparisons and `RaceConfig.STAGES` for display. The simulation returns split, stage, beat and pickup event dictionaries. Read timers and effects directly from the racer after stepping. Results freeze the field on the player's crossing. The slow replay in `tests/test_race_simulation.gd` allows every rival to finish before the player.

## M1 coastal course

Instantiate `res://scenes/course/coastal_course.tscn` at the world origin. Pass `course.sample` to RaceSimulation. The Path3D stores one Curve3D point per metre, so use the sampler for exact station alignment. Its local transform faces down-course along −Z. The forward, right and up vectors form the camera and athlete frame. The sample also exposes lane_min, lane_max, surface, fractional current and grade. Gate and aid_index identify exact stations. Use CourseFeatures.AIDS and the simulation's crossing rule for moving pickups. The four Aid nodes mark the lane centers. Current markings bracket the entire playable width. Gold arrows oppose travel and mint arrows assist it.

Run `res://scenes/course/course_preview.tscn` directly. Space cycles between landmarks, W/S scrubs distance and A/D checks lateral clearance. The preview supplies its own camera, sky and sun. The course uses generated strips and primitive instances in 150 m sectors with no imported assets. The headless test counts 46,636 triangles across all sectors including a two-triangle allowance per label character. It enforces the 66,000 scenery allocation within the 150,000 scene limit.

## Playable race and stage review

Run `res://scenes/main.tscn`. Start and Retry call `GameState.start_race` with the live CoastalCourse sampler. Escape pauses or resumes the active countdown or race. Losing focus also pauses. Restart from Pause always creates a fresh, PB-eligible countdown.

- Use A/D or Left/Right to steer. W/Up pushes, S/Down eases and Shift sprints. Tap Space for swim strokes and running steps. T1 prompts A, Space, D and T2 prompts D, Space, A.
- On Bike, fresh W/S taps also count as cadence beats. Hold Space or E behind a rider with a highlighted wake. At full charge, release or tap Shift to launch. Space still counts as a rhythm tap when pressed.
- On Run, tap Shift or F with at least 30 stamina from the configured kick marker (currently 1800 m). The HUD uses RaceConfig for the marker and the simulation for eligibility. Aid prompts use the course's sampled lane at each configured station.
- F7 on the title or results screen starts a preview in Swim. F7 during countdown or play runs neutral simulation ticks to the next stage. On Run, F7 first stops at the 1,800 m kick unlock if still ahead. Press F to kick, then F7 to finish. Preview races still progress normally between presses. Pause ignores F7. The race is marked ineligible before any skipped ticks and stays ineligible through results.

`race_presenter.gd` builds the six primitive kits and bikes inside instances of `racer.tscn`. The views sample the same course as the simulation. Racers sharing a lane within two metres can separate visually by up to 0.62 m. This never changes timing, rank, draft alignment or pickup tests. The camera blends offsets in the moving course frame, snapping only for initial placement, restart and explicit preview jumps.

The headless flow test sends key events through the controller, completes an eligible race, exercises the preview sequence and compares the saved file before and after preview. The Web QA script clicks Start, steers, pauses, resumes, returns to Title, visits the later stages with seven F7 presses and retries with Enter. Compare moving water before pause, hold E for the Bike draft and release to launch, and capture Run stride, kick, the confetti burst and the podium. The headless HUD suite checks the displayed ranks against the simulation and counts scene descendants after three restarts and deferred deletion.

## Race UI integration

`RaceConfig.MEDAL_TICKS` supplies the title targets, podium gaps and inclusive simulation awards. Compare elapsed ticks before display rounding. The [replay table](../product/gdd.md#time-medals-and-validation) records the old and new 60 Hz outcomes. Keep the independent Python reference and Godot replay assertions synchronized when tuning.

The [screen specification](../../ui/spec.md) describes the implemented race HUD and controls. Main owns gameplay input, camera presentation and fixed simulation steps. RaceUI subscribes to GameState phase, pickup and finish signals and sends start and resume requests to Main. Main passes the current race and draft target to RaceUI during presentation. ProgressRibbon and QTEOverlay draw from that state without advancing any clocks. The Web build uses the bundled font and draws medal icons and timing guides with CanvasItem primitives.

## Racer presentation

Each Racer owns its athlete and road bike under Body. Both imports face +Z and turn 180° to follow course −Z. Their shared ground origin keeps the saddle at 0.960 m and shoes aligned with the crank. Swim alone lowers the athlete 25 mm toward the lagoon. Surface overrides isolate kit, frame, gear and skin colors while preserving the authored accents.

The manual AnimationPlayer crossfades live stage changes over 0.22 seconds of presentation time. SwimStroke, BikePedal and RunSprint advance by simulation ticks at speed divided by stage base speed, bounded to 0–1.8×. A skipped interval uses the change in leg distance. Repeated renders of one tick hold the phase. Previews, resets and PB samples use absolute time or distance. Run starts a quarter cycle into the clip on a planted foot.

Eight chase-camera samples per cycle at sprint pace show [horizontal freestyle](athlete/swim.png), [pedal motion](athlete/bike.png) and [reciprocal running arms](athlete/run.png). The tests transform each shoe’s contact point with the foot bone and check it stays within 5 mm of the platform, 11 mm above the spindle.

BikePedal starts with the left pedal up. The crank follows normalized clip time, pedals counter-rotate and each wheel turns one radian per 0.340 m. TransitionAction follows stage ticks with equipment changes at the prompt times. Only Finish advances Celebrate on presentation time. Manual playback freezes with the presenter during pause.

## Headless teardown

The M3 fixed-FPS reproduction retained AudioStreamPlaybackWAV instances for all three beds and the countdown, horn, run step, bonk and finish WAVs. The count varied with mixer timing. The isolated course and coastal fixtures released their nodes cleanly. Keep packed previews and shader checks local to each suite, free detached models and the preview, and free the mounted main scene before waiting for the mixer.

The test runner samples stream reference counts before playback. After returning to Menu it allows deferred deletion and waits up to five seconds for the mixer to release stopped voices. AudioManager also stops and detaches players and drops runtime caches on tree exit.

Capture combined output until Godot exits. The verifier's JSON report can omit engine warnings. Run the following from the repository root with Godot on PATH. Append `-- --audio-only` to the Godot command and use `--expected 34` for the isolated lifecycle. Add `--fixed-fps 60` before the scene path to stress accelerated shutdown.

```sh
godot --headless --verbose --path game res://tests/test_runner.tscn >headless.log 2>&1
python3 docs/tech/check_headless_exit.py headless.log --exit-code "$?" --expected 312
```

### Personal-best playback

At eligible race start GameState snapshots the validated v2 rows into a Ghost instance. Its reference_ticks(stage, metres) returns fractional arrival ticks or −1 for an invalid query. The HUD retains its timing comparison when ghost_enabled hides the model. Results include previous_pb_splits alongside previous_pb, captured before saving an improvement.

Main owns one PBGhost racer scene outside Racers during playback. The view uses two local translucent materials, no shadows or wake, and manual animation seeking. It skips posing at gaps of 180 m or more and hides at the recorded finish. Pause freezes the pose. Disabling playback, restarting, returning to the menu and showing results free the view. Preview attempts never write a record.

The racer scene starts with a hidden marker beside Body. Only `setup(0)` shows the mint chevron and YOU/你. The ghost uses the same anchor with a gold PB GHOST/PB 幽灵 label. Stage heights follow the course frame independently of bones and lean. Main compares the projected anchors after positioning the camera and shifts the ghost label sideways when they overlap. Each marked view listens to `I18n.language_changed` even while paused. Godot disconnects the signal when the view is freed.

### Race effects

Main reads the locked rider from `draft_target_id` separately from the HUD's nearest candidate. The player presenter verifies the current bike gap and lateral separation before drawing wind. `Main.vfx_enabled` switches presentation for replay comparisons. The player view exposes `vfx.kick_intensity` in [0, 1] for the HUD, peaking on each foot plant and returning to zero outside an active kick.

Each athlete reuses ten meshes for hand entries at SwimStroke phases 0 and 0.5 and foot plants at RunSprint phases 0.25 and 0.75. The player owns twenty wind segments and 96 confetti pieces. The course owns 32 current markers and the camera owns 24 peripheral streaks. Bike FOV eases from 61° to 64.25° downhill or 66° during Slingshot. The effects share the presentation pause gate. Only the Run to Finish crossing starts the results burst, which advances on presentation time after the race clock stops.

The full hierarchy with six racers, a mounted ghost, scenery, hidden gear and all pools stays below 150,000 triangles. The ghost test adds the label outline passes and chevron quad to the hierarchy count. The VFX regression suite checks the pooled meshes and compares every racer snapshot, medal, clock and trace across identical inputs with effects off and on.
