"""Fastest buy order to max Idol (Star) and Bulby (and optionally the C.E.O.s) in a Takedown Farm match.

Model (data read live 2026-11-29, docs/features/takedown-farmer.md):
- money arrives at each wave end: the stage's wave_reward (aot_infinite: 200, 400, 600, 750, 1000 x3, 1250 x4, 1500 ...)
  plus every farm's farm_amount; kill money is left out (same for every order).
- Idol: place 1000 (-5% upgrade cost), upgrades 2500 / 5000 / 7500 (-10 / -15 / -20%); the discount applies to every
  upgrade bought after it, Idol's own included (assumed, UNVERIFIED). Placements are not discounted.
- Bulby: place 800 (already down: first unit), upgrades 1500 3000 4500 7500 10000 12500, farm 250 750 1500 3000 5000 8000 10000.
- C.E.O. x3: place 550, upgrades 1000 1750 2500 3000, farm 200 500 1000 1750 2500.
Search: Dijkstra over (idol, bulby, ceo levels) states, keeping for each state the Pareto front of (wave, money).
Run: python tools/farm-order/order.py [unit placement total] [--rewards 200,400,...]  (the stage's own wave_reward list,
read in a match from Game.data("Waves")[LevelData.waves].template -> waves[n].wave_reward; default = Walled City infinite; the last value repeats)
"""
import heapq, sys

REWARD = [200, 400, 600, 750, 1000, 1000, 1000, 1250, 1250, 1250, 1250, 1500, 1500, 1500]
if "--rewards" in sys.argv: REWARD = [int(x) for x in sys.argv[sys.argv.index("--rewards") + 1].split(",")]
def reward(w): return REWARD[min(w, len(REWARD)) - 1]
IDOL_COST = [1000, 2500, 5000, 7500]; IDOL_DISC = [0, 0.05, 0.10, 0.15, 0.20]  # index = idol level+1 (0 = not placed)
BUL_UP = [1500, 3000, 4500, 7500, 10000, 12500]; BUL_FARM = [250, 750, 1500, 3000, 5000, 8000, 10000]
CEO_PLACE, CEO_UP = 550, [1000, 1750, 2500, 3000]; CEO_FARM = [200, 500, 1000, 1750, 2500]

def income(st):
    i, b, ceo = st
    return BUL_FARM[b] + sum(CEO_FARM[c] for c in ceo if c >= 0)

USE_IDOL = True
def actions(st):
    i, b, ceo = st
    disc = IDOL_DISC[i]
    if USE_IDOL and i < 4: yield ("Idol " + ("place" if i == 0 else f"up {i}"), IDOL_COST[i] * (1 if i == 0 else 1 - disc), (i + 1, b, ceo))
    if b < 6: yield (f"Bulby up {b + 1}", BUL_UP[b] * (1 - disc), (i, b + 1, ceo))
    for k, c in enumerate(ceo):
        if k > 0 and ceo[k - 1] == c: continue  # copies are the same: only the first of equal levels
        if c == -1: n = tuple(sorted(ceo[:k] + (0,) + ceo[k + 1:], reverse=True)); yield ("CEO place", CEO_PLACE, (i, b, n))
        elif c < 4: n = tuple(sorted(ceo[:k] + (c + 1,) + ceo[k + 1:], reverse=True)); yield (f"CEO up {c + 1}", CEO_UP[c] * (1 - disc), (i, b, n))

def solve(start_money, use_ceo, want_ceo_max):
    start = (0, 0, (-1, -1, -1) if use_ceo else ())
    def done(st): return (st[0] == 4 or not USE_IDOL) and st[1] == 6 and (not want_ceo_max or all(c == 4 for c in st[2]))
    # (wave, -money, counter, state, path)
    heap = [(1, -start_money, 0, start, ())]
    front = {}
    n = 0
    while heap:
        w, negm, _, st, path = heapq.heappop(heap)
        m = -negm
        f = front.setdefault(st, [])
        if any(fw <= w and fm >= m for fw, fm in f): continue
        f.append((w, m))
        if done(st): return w, m, path
        for name, cost, nst in actions(st):
            ww, mm = w, m
            while mm < cost:  # wait for wave ends
                mm += reward(ww) + income(st); ww += 1
                if ww > 200: break
            if mm < cost: continue
            n += 1
            heapq.heappush(heap, (ww, -(mm - cost), n, nst, path + ((ww, name, round(cost)),)))
    return None

if __name__ == "__main__":
    unit_cost = float(sys.argv[1]) if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else 3600  # 3 copies of a 1200-yen unit
    money = 500 - 800 - unit_cost  # initial 500, Bulby and the unit's copies first (user's order); negative = owed from the first waves
    global_cases = (("Bulby + Idol", True, False, False), ("Bulby + Idol + C.E.O. (all maxed)", True, True, True), ("Bulby + C.E.O. (all maxed), no Idol", False, True, True))
    for label, idol, use_ceo, want in global_cases:
        USE_IDOL = idol
        r = solve(money, use_ceo, want)
        if not r: print(label, "no solution"); continue
        w, m, path = r
        print(f"\n{label}: done at wave {w}, {round(m)} yen left")
        for ww, name, cost in path: print(f"  wave {ww:3d}  {name:12s} {cost}")
