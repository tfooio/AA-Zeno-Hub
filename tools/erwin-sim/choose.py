"""Pick the 4-Erwin cast offsets for a cooldown (the algorithm src/abilities.lua ports to Luau).

Stage 1: score every candidate (0, o2, o3, o4) with the quirk margin EPS = 0.3. Stage 2: take the best few and
rank them by their mean score over EPS in {0, 0.3, 0.6} and offset jitter of +-0.3 s, so the pick tolerates
timing noise (poll interval, latency). Cooldowns near 60 s keep the schedule proven live: 0 / 2 / 30 / 32.
Usage: python choose.py [cooldown ...]
"""
import sys
from margin import uptime

O2 = (1.5, 2.0, 3.0, 4.0, 6.0)
JIT = 0.3


def candidates(cd):
    o3s = [29.5 + 0.5 * k for k in range(0, 24)]
    o4s = [26.0 + 0.5 * k for k in range(0, int((min(cd + 8, 75) - 26) / 0.5) + 1)]
    return [(0.0, a, b, c) for a in O2 for b in o3s for c in o4s]


def robust(offs, cd):
    tot, n = 0.0, 0
    for eps in (0.0, 0.3, 0.6):
        tot += uptime(offs, cd, eps); n += 1
        for k in (1, 2, 3):
            for d in (-JIT, JIT):
                o = list(offs); o[k] += d
                tot += uptime(tuple(o), cd, eps); n += 1
    return tot / n


def choose(cd):
    if cd <= 60.5:
        return (0.0, 2.0, 30.0, 32.0), None
    ranked = sorted(((uptime(o, cd, 0.3), o) for o in candidates(cd)), reverse=True)[:60]
    best = max(((robust(o, cd), o) for _, o in ranked), key=lambda x: x[0])
    return best[1], best[0]


if __name__ == "__main__":
    for cd in [float(x) for x in sys.argv[1:]] or [60, 61, 62.27, 63.46, 66, 70, 80]:
        offs, score = choose(cd)
        print(f"cd {cd:5.2f}: offsets {offs}  robust {score if score is None else round(score, 3)}  "
              f"plain eps0.3 {uptime(offs, cd, 0.3):.1%}  eps0 {uptime(offs, cd, 0.0):.1%}  eps0.6 {uptime(offs, cd, 0.6):.1%}")
