"""Survival path model (offline): 2-stud grid, 8 directions, from each open door to the base.
Usage: python paths.py <surv_map.json>  -> how many of the game's route cells our paths reproduce."""
import json, sys, heapq, math

def load(path):
    d = json.load(open(path))
    ox, _, oz = d["_origin"]
    rects = lambda s: [tuple(map(float, r.split(","))) for r in (s or "").split(";") if r]
    return d, ox + 1, oz + 1, rects(d["_cover"]) + rects(d["_walls"])

def blocked_fn(d, ox, oz, rects, pad):
    doors = [tuple(map(float, p.split(","))) for p in d["_open_doors"].split(";")]
    x0b, x1b = min(p[0] for p in doors) - 10, max(p[0] for p in doors) + 10
    z0b, z1b = min(p[1] for p in doors) - 10, max(p[1] for p in doors) + 10
    def blocked(i, j):
        x, z = ox + 2 * i, oz + 2 * j
        if not (x0b < x < x1b and z0b < z < z1b): return True
        return any(x0 - pad < x < x1 + pad and z0 - pad < z < z1 + pad for x0, z0, x1, z1 in rects)
    return blocked

def paths(d, ox, oz, rects, pad=0.0, corner=True):
    blocked = blocked_fn(d, ox, oz, rects, pad)
    bx, _, bz = d["_base_centre"]
    goal = (round((bx - ox) / 2), round((bz - oz) / 2))
    # one Dijkstra from the base outward, then each door walks down the distances
    dist = {goal: 0.0}; pq = [(0.0, goal)]; bl = {}
    def isb(c):
        if c not in bl: bl[c] = blocked(*c)
        return bl[c]
    while pq:
        g, c = heapq.heappop(pq)
        if g > dist[c]: continue
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                if di == dj == 0: continue
                n = (c[0] + di, c[1] + dj)
                if isb(n): continue
                if di and dj and corner and (isb((c[0] + di, c[1])) or isb((c[0], c[1] + dj))): continue
                ng = g + (1.4142 if di and dj else 1)
                if ng < dist.get(n, 1e18): dist[n] = ng; heapq.heappush(pq, (ng, n))
    cells = {}
    for door in d["_open_doors"].split(";"):
        x, z = map(float, door.split(","))
        c = (round((x - ox) / 2), round((z - oz) / 2))
        best = min(((dist[(c[0] + a, c[1] + b)], (c[0] + a, c[1] + b)) for a in range(-4, 5) for b in range(-4, 5) if (c[0] + a, c[1] + b) in dist), default=None)
        if not best: continue
        c = best[1]
        while c != goal:
            cells[c] = cells.get(c, 0) + 1
            c = min(((dist.get((c[0] + a, c[1] + b), 1e18) + (1.4142 if a and b else 1), (c[0] + a, c[1] + b)) for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b))[1]
    return cells

if __name__ == "__main__":
    d, ox, oz, rects = load(sys.argv[1])
    game = set()
    for s in d["_routes"].split(";"):
        x0, z0, x1, z1, _ = map(float, s.split(","))
        for x, z in ((x0, z0), (x1, z1)): game.add((round((x - ox) / 2), round((z - oz) / 2)))
    for pad in (0.0, 1.0, 2.0):
        for corner in (True, False):
            ours = set(paths(d, ox, oz, rects, pad, corner))
            print(f"pad {pad} corner {corner}: game {len(game)} ours {len(ours)} shared {len(game & ours)} ({100*len(game & ours)/len(game):.0f}% of game)")
