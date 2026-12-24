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
            rhythm = 1.08 if fast and ticks + 1 >= (60, 40, 30)[leg] else 1
            current = -0.05 if 75 <= m < 150 else 0.05 if 150 <= m < 225 else 0
            launch = leg > 0 and (fast or clean) and ticks < 120
            limit = accel * (1.5 if launch else 1) / 60
            target = base * (1.1 if push else 1) * rhythm * (1 - 3 * grade) * (1.3 if kick else 1)
            target *= (1 + current) * (1.12 if launch else 1)
            speed += max(-limit, min(limit, target - speed))
            distance += speed / 60
            stamina = min(100, stamina + (-2 if kick else -0.25 if push else 0.12) / 60)
            assert stamina > 0
            ticks += 1
        splits.append(ticks)
        if leg < 2:
            splits.append(132 if fast or clean else 330)
    total = sum(splits)
    medal = next((name for name, cap in MEDALS if total <= cap), "Finisher")
    print("Optimized" if fast else "Clean" if clean else "Baseline", splits, total, round(total / 60, 3),
          medal, "stamina", round(stamina, 2))
    return total


if __name__ == "__main__":
    baseline, clean, optimized = trial(False), trial(False, True), trial(True)
    gold, silver, bronze = [cap for _, cap in MEDALS]
    assert optimized <= gold < clean <= silver < baseline <= bronze
