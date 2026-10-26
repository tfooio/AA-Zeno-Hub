"""Offline check of Auto Play's spot choice on a map snapshot (workspace/Zeno Hub/Data/autoplay_maps/<map>.json).

  python coverage.py <snapshot.json> [distance%] [spread%] range range range ...

Compares, for the same lineup (one range per unit), the summed weighted path coverage of
  greedy  = marginal coverage with diminishing returns (what src/autoplay.lua does)
  stack   = every unit on the best single spot (spacing ignored)
  random  = random valid cells
Coverage = sum over path samples of weight * (1 if any unit's range reaches it). Weight is a Gaussian around Distance %.
"""
import json, math, random, sys

snap = json.load(open(sys.argv[1]))
dist = float(sys.argv[2]) / 100 if len(sys.argv) > 2 else 0.5
sigma = max(float(sys.argv[3]) / 100, 0.02) if len(sys.argv) > 3 else 0.25
ranges = [float(r) for r in sys.argv[4:]] or [22, 19, 25, 25, 25, 9]

samples = []  # (x, z, weight)
for lane in snap["lanes"]:
    n = len(lane)
    for i, (x, z) in enumerate(lane):
        w = math.exp(-(((i / max(n - 1, 1)) - dist) / sigma) ** 2)
        if w > 0.03:
            samples.append((x, z, w))
cells = [(x, z) for x, z, _ in snap["cells"]]


def reach(c, r):
    return [i for i, (x, z, _) in enumerate(samples) if (x - c[0]) ** 2 + (z - c[1]) ** 2 <= r * r]


def total(chosen):
    seen = set()
    for c, r in chosen:
        seen.update(reach(c, r))
    return sum(samples[i][2] for i in seen)


def greedy():
    cover, chosen, taken = [0] * len(samples), [], []
    for r in ranges:
        best, bs = None, -1
        for c in cells:
            if any((c[0] - t[0]) ** 2 + (c[1] - t[1]) ** 2 < 14 for t in taken):
                continue
            g = sum(samples[i][2] / (1 + cover[i]) for i in reach(c, r))
            if g > bs:
                best, bs = c, g
        if best is None:
            break
        for i in reach(best, r):
            cover[i] += 1
        chosen.append((best, r))
        taken.append(best)
    return chosen


def stack():
    best = max(cells, key=lambda c: sum(samples[i][2] for i in reach(c, max(ranges))))
    return [(best, r) for r in ranges]


rnd = random.Random(1)
rand = [(rnd.choice(cells), r) for r in ranges]
print("samples", len(samples), "cells", len(cells), "ranges", ranges)
for name, ch in (("greedy", greedy()), ("stack", stack()), ("random", rand)):
    print(f"{name:7s} weighted coverage {total(ch):7.1f} / {sum(w for _, _, w in samples):7.1f}")
