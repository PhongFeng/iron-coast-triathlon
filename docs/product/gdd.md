# Iron Coast Triathlon

Race five rivals from the buoy line to the promenade arch. The fastest elapsed time wins. A first attempt should teach steady pacing by carrying a hands-off athlete to Bronze. On retries, chase the personal best (PB) ghost, save energy in a bike wake and decide how early to attack. Place and time medals are independent. Every finish unlocks splits and an immediate retry.

## Course and controls

| Stage | Course distance | Base speed (m/s) | Acceleration and braking (m/s²) | Decision |
|---|---|---:|---:|---|
| Swim | 0–300 m | 6.2 | 3.1 | Match strokes and anticipate currents |
| T1 | 300 m | 0 | instant stop | Remove goggles, helmet on, mount |
| Bike | 300–1400 m | 12.1 | 3.6 | Match cadence, follow a wheel and pass on descent |
| T2 | 1400 m | 0 | instant stop | Dismount, helmet off, shoes on |
| Run | 1400–2000 m | 9.5 | 4.2 | Match footfalls and save a final kick |
| Finish | 2000 m | 0 | instant stop | Compare five splits, medal and place |

Auto-advance at Steady. Hold W/Up for Push, Shift for Sprint, S/Down to Ease (Ease overrides Sprint overrides Push). Hold A/D or Left/Right to steer at 3 m/s within ±3 m. Opposing directions cancel. Athletes can overlap and never block. Tap Space for rhythm or a prompted beat, hold E to draft and tap F to kick. Esc pauses. A three-second countdown precedes the clock. See [HUD and focus](../../ui/spec.md).

## Effort and heart rate

Start at 100 stamina and 100 bpm. Clamp stamina to 0–100. Apply the active row every moving tick. Heart rate is a lagging indicator of effort, never a second speed penalty. Move toward the target by 12 bpm/s rising or 8 bpm/s falling. Transitions freeze stamina and lower HR toward 100 at 8 bpm/s.

| Effort | Speed factor | Stamina/s | Target bpm |
|---|---:|---:|---:|
| Ease | 0.78 | +2.25 | 110 |
| Steady | 1.00 | +0.20 | 140 |
| Push | 1.10 | −0.42 | 162 |
| Sprint | 1.20 | −4.00 | 182 |
| Final kick | 1.30 | −3.25 | 190 |
| Bonk | 0.60 | +3.00 | 105 |

| Zone | bpm (lower bound inclusive) | HUD advice |
|---|---|---|
| Z1 | <120 | Recover |
| Z2 | 120–134 | Build |
| Z3 | 135–149 | Hold pace |
| Z4 | 150–169 | Watch reserves |
| Z5 | ≥170 | Redline |

At zero stamina enter Bonk, cancel boosts, draft and rhythm, and force the Bonk row until stamina reaches 18 (six moving seconds unaided). Disable effort and bonus inputs during recovery. Keep steering and pickups active. Exit on the next tick after reaching 18. A spent kick stays spent.

Multiply base speed by effort, rhythm, grade and slingshot factors. Approach the result from current speed by at most acceleration / 60 per tick in either direction. Start each leg at rest. Grade applies even during Bonk. All absent factors equal 1.

## Timing and tactics

- **Rhythm** — Swim every 60 ticks, Bike cadence every 40 ticks, Run every 30 ticks, first target one period after leg entry. Judge the first Space press per beat within ±12 ticks (200 ms). Perfect within ±5 ticks gives ×1.08, Good at 6–12 gives ×1.04. Apply immediately for one period or until replaced. Expiry, a missed window or a stray press clears the bonus. A repeat cannot score twice. Taps less than 15 ticks apart cancel the bonus and apply ×0.80 speed for 30 ticks, refreshed on spam. Reset on stage entry.
- **Transitions** — T1 is A → Space → D. T2 is D → Space → A. Arrow equivalents work. Judge at local ticks 36, 72 and 108 (0.60, 1.20 and 1.80 s). First fresh A/D/Space edge within ±12 ticks consumes that beat. Correct within ±5 earns Perfect (2 points), correct at 6–12 Good (1), wrong or absent Miss (0). Ignore outside presses. Show the outcome after each beat. At tick 121 lock duration to 330 − 33 × points ticks (2.20–5.50 s total). Six points grant ×1.5 acceleration and ×1.12 target speed for the first 120 ticks of the next leg unless Bonked. No retry or waiting for input. Rivals continue racing.
- **Draft** — On Bike hold E behind the nearest biking rival 1.5–9.5 m ahead and within 1 m laterally. Break ties by roster order. Reduce stamina drain by 45% while aligned. After 120 consecutive ticks behind the same rider, release E while aligned for a 180-tick ×1.15 slingshot. Losing alignment or changing target clears charge. No draft during boost or for 300 ticks afterward. Clear bike effects at T2.
- **Current** — Multiply Swim target speed by 0.95 on [75,150) m and 1.05 on [150,225) m. Elsewhere the water is neutral.
- **Slope** — Grade is +0.04 on [600,800) m, −0.04 on [800,1000) m and zero elsewhere. Multiply speed target by 1 − 3 × grade (0.88 uphill, 1.12 downhill).
- **Pickups** — Bottles at (550,−2) and (1080,+2), gels at (1580,−2) and (1810,+2), in metres along and across course. Crossing the marker within ±0.75 m of its lane restores 15 stamina once per athlete after drain, before Bonk detection. No shared depletion.
- **Final kick** — From 1800 m with ≥30 stamina and outside Bonk, F latches the kick row until Finish or exhaustion. It replaces normal effort and permits rhythm. Earlier presses have no effect.

## Rival field

Use fixed lane offsets from the start. Multiply the Steady base by the listed discipline factor, keeping normal acceleration and slope. Each rival uses a scripted pace with no additional rhythm, pickups, drafting or player-relative catch-up. Use listed points in the transition formula. Apply the kick row in place of Steady at the stated metre, retaining the run factor. All start together.

| Rival | Lane m | Swim | Bike | Run | T1 / T2 points | Kick m |
|---|---:|---:|---:|---:|---:|---:|
| Mara Vale, Strong Swimmer | −2.5 | 1.21 | 1.02 | 0.96 | 5 / 3 | 1960 |
| Ivo Reed, Aero Cyclist | −1.25 | 1.00 | 1.21 | 1.03 | 4 / 4 | 1950 |
| Sol Chen, Marathon Closer | 0 | 0.975 | 1.04 | 1.21 | 3 / 6 | 1900 |
| Nia Park, Balanced Pro | +1.25 | 1.14 | 1.16 | 1.14 | 6 / 6 | 1910 |
| Theo Bay, Tactical Pacer | +2.5 | 0.97 | 1.01 | 0.96 | 2 / 2 | 1980 |

## Time medals and validation

For `iron_coast_v2`, award the first inclusive cutoff met using raw ticks. Gold ≤ 3:10 (11,400), Silver ≤ 3:25 (12,300), Bronze ≤ 3:40 (13,200). Slower times receive Finisher. No timeout. The v1 thresholds were 5:20, 5:40 and 5:55.

Run `python3 docs/product/pace_check.py` from the repo root to reproduce v2 splits and check both sides of every medal boundary. Godot replays at 60 Hz supplied the following measurements, including place among six racers. Splits are ticks, stamina is measured at Finish and the countdown is excluded. All three strategies stay central without drafting or pickups.

- Baseline stays at Steady and skips all prompts.
- Clean pushes only on Bike and hits both transitions perfectly.
- Optimized hits every beat and transition perfectly, pushes to 1800 m, holds Steady to 1900 m and kicks to Finish.

| Course | Strategy | Swim | T1 | Bike | T2 | Run | Total ticks | Time | Stamina | Place | Medal |
|---|---|---:|---:|---:|---:|---:|---:|---|---:|---:|---|
| v1 | Baseline | 7570 | 330 | 5652 | 330 | 7275 | 21157 | 5:52.617 | 100 | 5 | Bronze |
| v1 | Clean | 7570 | 132 | 5122 | 132 | 7247 | 20203 | 5:36.717 | 93.15 | 5 | Silver |
| v1 | Optimized | 6393 | 132 | 4759 | 132 | 6070 | 17486 | 4:51.433 | 10.00 | 1 | Gold |
| v2 | Baseline | 2967 | 330 | 5586 | 330 | 3857 | 13070 | 3:37.833 | 100 | 5 | Bronze |
| v2 | Clean | 2967 | 132 | 5062 | 132 | 3831 | 12124 | 3:22.067 | 77.34 | 4 | Silver |
| v2 | Optimized | 2518 | 132 | 4700 | 132 | 3218 | 10700 | 2:58.333 | 11.53 | 1 | Gold |

Optimized v2 spends 41.967 s swimming, 78.333 s cycling, 53.633 s running and 4.400 s in transitions. Bike takes 43.9% of the clock, up from 27.2% in v1, keeping time for drafting and passes. Swim drops from 36.6% to 23.5% and Run from 34.7% to 30.1%. Higher effort costs leave a similar reserve after the kick.

With the player easing to let the field finish, Balanced Pro clocks 10,957 ticks, Aero Cyclist 11,702, Marathon Closer 11,853, Strong Swimmer 12,308 and Tactical Pacer 13,103. The optimized route wins by 257 ticks. The Closer enters Bike 26 ticks ahead of baseline in the center lane, offering an early draft.
