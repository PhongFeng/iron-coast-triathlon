"""Replay three legal solo pacing strategies at 60 Hz. Run with Python 3."""
LEGS = ((300, 2.4, 1.2), (1400, 12, 3), (2000, 5, 2))
MEDALS = (("Gold", 19200), ("Silver", 20400), ("Bronze", 21300))


def trial(fast, clean=False):
    stamina = 100
    splits = []
    for leg, (end, base, accel) in enumerate(LEGS):
        start = 0 if not leg else LEGS[leg - 1][0]
        distance = speed = ticks = 0
        while start + distance < end:
            m = start + distance
            push = (fast and m < 1800) or (clean and leg == 1)
            kick = fast and m >= 1900
            grade = 0.04 if 600 <= m < 800 else -0.04 if 800 <= m < 1000 else 0
            rhythm = 1.08 if fast and leg != 1 and ticks >= (60 if leg == 0 else 30) else 1
            target = base * (1.1 if push else 1) * rhythm * (1 - 3 * grade) * (1.3 if kick else 1)
            speed += max(-accel / 60, min(accel / 60, target - speed))
            distance += speed / 60
            stamina = min(100, stamina + (-2 if kick else -0.25 if push else 0.12) / 60)
            assert stamina > 0
            ticks += 1
        splits.append(ticks)
        if leg < 2:
            splits.append(180 if fast or clean else 270)
    total = sum(splits)
    medal = next((name for name, cap in MEDALS if total <= cap), "Finisher")
    print("Optimized" if fast else "Clean" if clean else "Baseline", splits, total, round(total / 60, 3),
          medal, "stamina", round(stamina, 2))
    return total


if __name__ == "__main__":
    baseline, clean, optimized = trial(False), trial(False, True), trial(True)
    gold, silver, bronze = [cap for _, cap in MEDALS]
    assert optimized <= gold < clean <= silver < baseline <= bronze
