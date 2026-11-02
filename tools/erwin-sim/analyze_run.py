"""Reconstruct buff tiers and damage-dealer buff windows from a live Erwin monitor log
(workspace\\Zeno Hub\\erwin_run.log, written by the monitor snippet in docs/features/auto-erwin.md).

Lines: "<t> CAST E<uuid> cd=<cd>" and "<t> BUFF on <model>(<uuid>) rate=.. time=30 by <uuid>".
The buff_on payload always says rate=0.25; the real strength comes from the casting Erwin's own buff
(tier). A cast's tier = 1 + tier of the buff the caster holds at that moment (0 if none). A unit that already
holds a buff keeps it (first buff locks for 30 s), which the buff_on events reflect.
CAST lines come from a 0.1 s poll of last_active_cast, so they trail their own buff events by up to ~0.1 s:
casts are moved back LAG before ordering.
Usage: python analyze_run.py <log> [damage-dealer model prefix, default vegito]
"""
import re, sys

BASE, DUR, LAG = 0.25, 30.0, 0.2
dps_name = sys.argv[2] if len(sys.argv) > 2 else "vegito"

cast_re = re.compile(r"^\s*([\d.]+) CAST E(\d+)")
buff_re = re.compile(r"^\s*([\d.]+) BUFF on (\S+?)\((\d+)\) rate=\S+ time=\S+ by (\d+)")
casts, buffs = [], []
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = cast_re.match(line)
    if m:
        casts.append((float(m[1]) - LAG, m[2]))
        continue
    m = buff_re.match(line)
    if m:
        buffs.append((float(m[1]), m[2], m[3], m[4]))


def strength(tier):
    return min(1.0, (1 + BASE) ** tier - 1)


held, last_tier, dps = {}, {}, []
events = sorted([(t, 0, u, None, None) for t, u in casts] + [(t, 1, tu, by, name) for t, name, tu, by in buffs])
print("casts:")
for t, kind, a, by, name in events:
    if kind == 0:
        h = held.get(a)
        tier = (h[1] + 1) if h and t - h[0] < DUR else 1
        last_tier[a] = tier
        print(f"  {t:7.2f}  E{a}  strength {strength(tier):.0%} (tier {tier})")
    elif name.startswith("erwin"):
        h = held.get(a)
        if not (h and t - h[0] < DUR):
            held[a] = (t, last_tier.get(by, 1))
    elif name.startswith(dps_name):
        dps.append((t, strength(last_tier.get(by, 1)), by))

print(f"\n{dps_name} buff windows (start, strength, giver):")
prev_end = None
for t, s, by in dps[-8:]:
    gap = "" if prev_end is None else f"  gap {t - prev_end:+.1f}s"
    print(f"  {t:7.2f}  {s:4.0%} by E{by}{gap}")
    prev_end = t + DUR
if len(dps) >= 4:
    w = dps[-4:]
    a, z = w[0][0], w[-1][0]
    span = z - a
    cov = sum(min(t + DUR, z) - t for t, _, _ in w[:-1]) / span
    avg = sum((min(t + DUR, z) - t) * s for t, s, _ in w[:-1]) / span
    print(f"last {span:.0f}s: covered {cov:.0%}, average buff {avg:.0%}")
