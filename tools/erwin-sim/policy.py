"""Reactive 4-Erwin director in the buff model (same rules and quirk as margin.py).

Each tick, a ready Erwin casts when: no other Erwin's buff is inside its expiry window (a cast there would be
wasted: the first buff locks until expiry, and a cast within EPS after it does not renew), at least one
target (another Erwin or the damage dealer) is bare, and it holds a buff itself (so its tier climbs) or has
waited WAIT seconds for one. Usage: python policy.py [cooldown ...]
"""
import sys
from margin import strength, uptime, BASE, DUR

N = 4


def run(cd, eps, wait, pre=0.0, horizon=900.0, dt=0.05, cds=None, start=None):
    cds = cds or [cd] * N
    last = list(start) if start else [-1e9] * N
    ready_since = [0.0] * N
    buf = [None] * N  # (tier, expiry)
    dps = None
    segs = []
    casts = []
    t = 0.0
    while t < horizon:
        order = sorted(range(N), key=lambda i: (last[i] + cds[i], i))
        for i in order:
            if t - last[i] < cds[i]:
                continue
            if ready_since[i] < last[i] + cds[i]:
                ready_since[i] = last[i] + cds[i]
            holds = buf[i] is not None and buf[i][1] > t
            near = any(buf[j] and buf[j][1] - t < pre + 1e-9 and buf[j][1] + eps > t for j in range(N) if j != i)
            near = near or bool(dps and dps[0] - t < pre + 1e-9 and dps[0] + eps > t)
            bare = [j for j in range(N) if j != i and not (buf[j] and buf[j][1] + eps > t)]
            dps_bare = not (dps and dps[0] + eps > t)
            if near or not (bare or dps_bare):
                continue
            if not holds and t - ready_since[i] < wait and casts:
                continue
            tier = buf[i][0] if holds else 0
            for j in bare:
                buf[j] = (tier + 1, t + DUR)
            if dps_bare:
                dps = (t + DUR, strength(tier))
                segs.append((t, t + DUR, strength(tier)))
            last[i] = t
            casts.append((t, i, tier + 1))
        t += dt
    a, z = horizon - 4 * cd, horizon - cd
    avg = sum(max(0.0, min(z, e) - max(a, s)) * v for s, e, v in segs) / (z - a)
    return avg, casts


if __name__ == "__main__":
    cds = [float(x) for x in sys.argv[1:]] or [60, 62.27, 63.46, 66]
    for cd in cds:
        for eps in (0.3, 0.6):
            res = []
            for wait in (0.0, 2.0, 5.0, 10.0):
                res.append(f"wait {wait:>4}: {run(cd, eps, wait)[0]:.1%}")
            print(f"cd {cd:5.2f} eps {eps}: " + " | ".join(res))
