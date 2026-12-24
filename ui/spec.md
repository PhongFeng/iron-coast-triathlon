# Iron Coast Triathlon • screens and HUD

The main scene mounts `res://scenes/ui/race_ui.tscn` as a CanvasLayer. Its Safe MarginContainer uses 32 logical pixels at 1280×720 and 48 physical pixels at 1920×1080 with canvas_items stretch and expand aspect. The coast theme pairs dark navy panels with light ink, mint focus outlines and amber warnings. Interactive controls are at least 44 logical pixels high.

## Screen flow

- **Title** shows the starting lineup through the orbiting course camera, route distances, controls, saved best and time targets. Gold requires 3:10 or faster, Silver 3:25 and Bronze 3:40. Rank is independent of medals. Clicking Start or pressing Enter, keypad Enter or Space starts the three-second countdown. The clock starts at GO.
- **Race** shows place out of six, stage, metres, elapsed time and current split. The last completed split replaces the split clock for two seconds. The ribbon uses continuous distance, gates at 300, 1,400 and 2,000 m, a mint player triangle and five dots in separate lanes. PB delta compares elapsed time to the first arrival at the same stage and distance in the saved trace. Positive means behind. A dash indicates missing trace data.
- **Effort** shows m/s, effort, stamina, bpm and zone advice. Low stamina appears below 30. Bonk switches the gauge to recovery out of 18. Athletes move automatically. A/D or Left/Right steer, W/S or Up/Down push and ease, and Shift sprints.
- **Rhythm** uses a closing ring and NOW within the input window. Tap Space for swim and run or W/S for bike cadence. The HUD shows currents, grade, nearby aid side and pickup feedback. Follow a wheel and hold E or Space to charge for two seconds, then release or tap Shift for a slingshot. The run kick unlocks at 1,800 m with 30 stamina. Tap F or Shift once.
- **Transitions** keep the upper HUD and replace the lower panels with three timed tiles. T1 uses A for Wetsuit, Space for Helmet and D for Bike Mount. T2 uses D for Bike Rack, Space for Shoes and A for Sprint Out. Left and Right also work. The cursor previews the next input tick against targets at 36, 72 and 108 ticks. Mint marks Perfect within ±5 ticks, amber marks Good through ±12. The simulation supplies each grade, points out of six and the locked departure time.
- **Pause** opens on Esc, application focus loss or the Pause button. The controller stops simulation steps and presentation updates. Resume has initial focus. Esc or Resume returns to the prior phase. Master volume adjusts in 5% steps and saves when leaving pause. Restart creates a new countdown. Title abandons the race.
- **Podium** shows the three leaders at the player's finish, player place, time, medal, next target gap, five split durations, PB and previous comparison when available. Session only flags failed persistence. Play Again has initial focus and starts a fresh attempt. Title returns to the lineup. F7 preview races never save a PB.

Tab and Shift+Tab traverse visible controls. Arrows move between buttons, Left/Right adjust the slider, and Enter or Space activates a focused button. Menu activation is consumed before gameplay. Changing phase clears queued input, preserving held effort and steering through GO.

## Verification

Run `smitharness-tool godot-verify --repo .` for the simulation, save and scene tests. For WebGL, export the Web preset and check title, countdown, racing, paused transition, both three-beat sequences, bike, run, podium and replay at both sizes. Exercise Enter and mouse Start separately. Use F7 to preview stages and a normal eligible finish to test PB retention.
