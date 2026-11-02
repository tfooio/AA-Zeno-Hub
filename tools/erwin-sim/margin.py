"""Best 4-Erwin cast offsets for a given cooldown, with the live expiry quirk.

Rules (user + live checks 2026-10-23..11-02): buffs last 30 s; the first buff on a unit locks it until it
expires; a caster's strength is base^(tier+1) from the buff it holds when it casts (capped at 100%); a cast
that lands within EPS of a target's expiry does not renew it (the target stays bare until a later cast).
Usage: python margin.py [cooldown ...]   (default 60 62.27 63.46 66)
"""
import itertools, sys

BASE, DUR = 0.25, 30.0


def strength(tier):
    return min(1.0, (1 + BASE) ** (tier + 1) - 1)


def uptime(offs, cd, eps, periods=12):
    """Average DPS buff over the last 3 periods. offs = cast offsets of the 4 Erwins within one cycle."""
    n = len(offs)
    casts = sorted((o + cd * k, i) for k in range(periods) for i, o in enumerate(offs))
    buf = [None] * n  # (tier, expiry)
    dps = None  # (expiry, strength)
    segs = []
    for t, i in casts:
        b = buf[i]
        tier = b[0] if b and b[1] > t else 0
        for j in range(n):
            if j != i and not (buf[j] and buf[j][1] + eps > t):
                buf[j] = (tier + 1, t + DUR)
        if not (dps and dps[0] + eps > t):
            dps = (t + DUR, strength(tier))
            segs.append((t, t + DUR, strength(tier)))
    a, z = (periods - 4) * cd, (periods - 1) * cd
    return sum(max(0.0, min(z, e) - max(a, s)) * v for s, e, v in segs) / (z - a)


def best(cd, eps, step=0.5):
    top = (0.0, None)
    rng = lambda lo, hi: [lo + k * step for k in range(int((hi - lo) / step) + 1)]
    for o2 in rng(0.5, 6):
        for o3 in rng(24, 42):
            for o4 in rng(26, min(cd + 8, 75)):
                v = uptime((0.0, o2, o3, o4), cd, eps)
                if v > top[0] + 1e-9:
                    top = (v, (0.0, o2, o3, o4))
    return top


if __name__ == "__main__":
    cds = [float(x) for x in sys.argv[1:]] or [60, 62.27, 63.46, 66]
    for cd in cds:
        base = uptime((0, 2, 30, 32), cd, 0.0)
        for eps in (0.0, 0.6):
            v, offs = best(cd, eps)
            print(f"cd {cd:5.2f} eps {eps}: best {v:.1%} at {offs}   (fixed 0/2/30/32: {uptime((0, 2, 30, 32), cd, eps):.1%}, "
                  f"0/2/30/{cd - 28:.2f}: {uptime((0, 2, 30, cd - 28), cd, eps):.1%})")
