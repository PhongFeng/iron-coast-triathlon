# Iron Coast Triathlon

Race five rivals from the buoy line to the promenade arch. The fastest elapsed time wins. A first attempt should teach steady pacing by carrying a hands-off athlete to Bronze. On retries, chase the personal best (PB) ghost, save energy in a bike wake and decide how early to attack. Place and time medals are independent. Every finish unlocks splits and an immediate retry.

## Course and controls

| Stage | Course distance | Base speed (m/s) | Acceleration and braking (m/s²) | Decision |
|---|---|---:|---:|---|
| Swim | 0–300 m | 2.4 | 1.2 | Match strokes and anticipate currents |
| T1 | 300 m | 0 | instant stop | Remove goggles, helmet on, mount |
| Bike | 300–1400 m | 12 | 3 | Match cadence, follow a wheel and pass on descent |
| T2 | 1400 m | 0 | instant stop | Dismount, helmet off, shoes on |
| Run | 1400–2000 m | 5 | 2 | Match footfalls and save a final kick |
| Finish | 2000 m | 0 | instant stop | Compare five splits, medal and place |

Auto-advance at Steady. Hold W/Up for Push, Shift for Sprint, S/Down to Ease (Ease overrides Sprint overrides Push). Hold A/D or Left/Right to steer at 3 m/s within ±3 m. Opposing directions cancel. Athletes can overlap and never block. Tap Space for rhythm or a prompted beat, hold E to draft and tap F to kick. Esc pauses. A three-second countdown precedes the clock. See [HUD and focus](../../ui/spec.md).

## Effort and heart rate

Start at 100 stamina and 100 bpm. Clamp stamina to 0–100. Apply the active row every moving tick. Heart rate is a lagging indicator of effort, never a second speed penalty. Move toward the target by 8 bpm/s rising or 5 bpm/s falling. Transitions freeze stamina and lower HR toward 100 at 5 bpm/s.

| Effort | Speed factor | Stamina/s | Target bpm |
|---|---:|---:|---:|
| Ease | 0.78 | +1.50 | 110 |
| Steady | 1.00 | +0.12 | 140 |
| Push | 1.10 | −0.25 | 162 |
| Sprint | 1.20 | −2.50 | 182 |
| Final kick | 1.30 | −2.00 | 190 |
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
| Mara Vale, Strong Swimmer | −2.5 | 1.19 | 1.02 | 1.01 | 5 / 3 | 1960 |
| Ivo Reed, Aero Cyclist | −1.25 | 1.02 | 1.20 | 1.04 | 4 / 4 | 1950 |
| Sol Chen, Marathon Closer | 0 | 0.99 | 1.06 | 1.18 | 3 / 6 | 1900 |
| Nia Park, Balanced Pro | +1.25 | 1.12 | 1.13 | 1.12 | 6 / 6 | 1910 |
| Theo Bay, Tactical Pacer | +2.5 | 0.96 | 1.00 | 0.97 | 2 / 2 | 1980 |

## Time medals and validation

Award the first inclusive cutoff met using raw ticks. Gold ≤ 5:20 (19200), Silver ≤ 5:40 (20400), Bronze ≤ 5:55 (21300). Slower times receive Finisher. No timeout.

Run `python3 docs/product/pace_check.py` from repo root. This solo reference integrates acceleration and slope at 60 Hz, rounds each crossing up to a whole tick and includes both transitions. All three stay central without drafting or collecting items.

| Strategy | Swim | T1 | Bike | T2 | Run | Total ticks | Time | Medal |
|---|---:|---:|---:|---:|---:|---:|---|---|
| Baseline, Steady and no taps | 7570 | 330 | 5652 | 330 | 7275 | 21157 | 5:52.617 | Bronze |
| Clean, Steady except Push on Bike, perfect transitions only | 7570 | 132 | 5122 | 132 | 7247 | 20203 | 5:36.717 | Silver |
| Optimized, all beats on time, Push until 1800 m, Steady to 1900 m then kick | 6393 | 132 | 4759 | 132 | 6070 | 17486 | 4:51.433 | Gold |

Baseline clears Bronze by 2.383 s. Clean clears Silver by 197 ticks. Optimized ends at 10 stamina with 28.567 s of Gold margin. This is an attainable route, not a theoretical record.
