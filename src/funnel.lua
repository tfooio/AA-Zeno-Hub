-- Survival wall funnel (docs/features/heavens-stadium.md, user 2026-12-14): our own copy of the enemy pathing, to choose where our walls go
-- before any is placed (a placed wall cannot be taken back). Pure Luau, no game calls: tools/survival-sim/funnel_test.luau runs it offline.
-- Model (checked against the game's _routes, tools/survival-sim/paths.py): 2-stud cells centred at base + 2i + 1, 8 directions, no corner
-- cutting, cover and walls ("x0,z0,x1,z1;...") grown by 1 stud, each door walks the shortest way to the base centre.
local Funnel = {}

local PAD, R_ENTRY, BIN = 1, 40, 20 -- grow rects by; entries are read where paths cross 40 studs from the base; 20 degree bins
local SQ2 = math.sqrt(2)
local DI = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DJ = { 0, 0, 1, -1, 1, -1, 1, -1 }

function Funnel.rects(s)
    local out = {}
    for x0, z0, x1, z1 in (tostring(s or "") .. ";"):gmatch("([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)[^;]*;") do
        table.insert(out, { tonumber(x0), tonumber(z0), tonumber(x1), tonumber(z1) })
    end
    return out
end

-- The cells a rect covers (grown by PAD), as grid indices.
local function cellsOf(m, r)
    local out = {}
    local ia = math.max(m.i0, math.floor((r[1] - PAD - m.ox - 1) / 2) + 1)
    local ib = math.min(m.i1, math.ceil((r[3] + PAD - m.ox - 1) / 2) - 1)
    local ja = math.max(m.j0, math.floor((r[2] - PAD - m.oz - 1) / 2) + 1)
    local jb = math.min(m.j1, math.ceil((r[4] + PAD - m.oz - 1) / 2) - 1)
    for i = ia, ib do
        for j = ja, jb do table.insert(out, (i - m.i0) + (j - m.j0) * m.W + 1) end
    end
    return out
end
Funnel.cellsOf = cellsOf

-- attrs: the arena's attributes as plain values (_cover, _walls, _open_doors strings, base = { x, z }).
function Funnel.map(attrs)
    local m = { ox = attrs.base[1], oz = attrs.base[2], doors = {} }
    local x0, x1, z0, z1 = m.ox, m.ox, m.oz, m.oz
    for x, z in (tostring(attrs._open_doors or "") .. ";"):gmatch("([%-%d%.]+),([%-%d%.]+);") do
        x, z = tonumber(x), tonumber(z)
        table.insert(m.doors, { x, z })
        x0, x1, z0, z1 = math.min(x0, x), math.max(x1, x), math.min(z0, z), math.max(z1, z)
    end
    m.i0, m.i1 = math.floor((x0 - 10 - m.ox) / 2), math.ceil((x1 + 10 - m.ox) / 2)
    m.j0, m.j1 = math.floor((z0 - 10 - m.oz) / 2), math.ceil((z1 + 10 - m.oz) / 2)
    m.W, m.H = m.i1 - m.i0 + 1, m.j1 - m.j0 + 1
    m.block = table.create(m.W * m.H, 0) -- count of rects over the cell (so a trial wall can be removed again)
    for _, r in Funnel.rects(attrs._cover) do for _, k in cellsOf(m, r) do m.block[k] += 1 end end
    for _, r in Funnel.rects(attrs._walls) do for _, k in cellsOf(m, r) do m.block[k] += 1 end end
    m.goal = (0 - m.i0) + (0 - m.j0) * m.W + 1
    return m
end

function Funnel.add(m, r, n)
    for _, k in cellsOf(m, r) do m.block[k] += n end
end

-- Distance to the base for every cell (Dijkstra from the base, binary heap).
local function solve(m)
    local W, N, block = m.W, m.W * m.H, m.block
    local dist = table.create(N, math.huge)
    local hk, hv, n = {}, {}, 0
    local function push(k, v)
        n += 1
        local c = n
        while c > 1 do
            local p = c // 2
            if hv[p] <= v then break end
            hk[c], hv[c] = hk[p], hv[p]
            c = p
        end
        hk[c], hv[c] = k, v
    end
    local function pop()
        local k, v = hk[1], hv[1]
        local lk, lv = hk[n], hv[n]
        n -= 1
        local c = 1
        while true do
            local l = c * 2
            if l > n then break end
            if l < n and hv[l + 1] < hv[l] then l += 1 end
            if hv[l] >= lv then break end
            hk[c], hv[c] = hk[l], hv[l]
            c = l
        end
        if n > 0 then hk[c], hv[c] = lk, lv end
        return k, v
    end
    dist[m.goal] = 0
    push(m.goal, 0)
    while n > 0 do
        local k, g = pop()
        if g <= dist[k] then
            local i, j = (k - 1) % W, (k - 1) // W
            for d = 1, 8 do
                local ni, nj = i + DI[d], j + DJ[d]
                if ni >= 0 and ni < W and nj >= 0 and nj < m.H then
                    local nk = ni + nj * W + 1
                    if block[nk] == 0 and (d <= 4 or (block[ni + j * W + 1] == 0 and block[i + nj * W + 1] == 0)) then
                        local ng = g + (d <= 4 and 1 or SQ2)
                        if ng < dist[nk] then dist[nk] = ng push(nk, ng) end
                    end
                end
            end
        end
    end
    return dist
end

-- Paths of every door: { cells = set of path cells, length (studs), unreachable (doors), bins = entry angle bins, entries (groups of bins) }.
function Funnel.evaluate(m)
    local W, dist = m.W, solve(m)
    local res = { cells = {}, length = 0, unreachable = 0, bins = {} }
    for _, door in m.doors do
        local ci, cj = math.floor((door[1] - m.ox - 1) / 2 + 0.5) - m.i0, math.floor((door[2] - m.oz - 1) / 2 + 0.5) - m.j0
        local k, best = nil, math.huge
        for a = -4, 4 do
            for b = -4, 4 do
                local i, j = ci + a, cj + b
                if i >= 0 and i < W and j >= 0 and j < m.H and dist[i + j * W + 1] < best then k, best = i + j * W + 1, dist[i + j * W + 1] end
            end
        end
        if not k then res.unreachable += 1 continue end
        res.length += best * 2
        local crossed = false
        for _ = 1, 5000 do
            if k == m.goal then break end
            res.cells[k] = (res.cells[k] or 0) + 1
            local i, j = (k - 1) % W, (k - 1) // W
            local x, z = (i + m.i0) * 2 + 1, (j + m.j0) * 2 + 1 -- relative to the base
            if not crossed and x * x + z * z <= R_ENTRY * R_ENTRY then
                crossed = true
                res.bins[math.floor((math.deg(math.atan2(z, x)) % 360) / BIN)] = true
            end
            local nk, nv = nil, math.huge -- the neighbour on a shortest way down
            for d = 1, 8 do
                local ni, nj = i + DI[d], j + DJ[d]
                if ni >= 0 and ni < W and nj >= 0 and nj < m.H then
                    local c = ni + nj * W + 1
                    if dist[c] < dist[k] and m.block[c] == 0 and (d <= 4 or (m.block[ni + j * W + 1] == 0 and m.block[i + nj * W + 1] == 0)) then
                        local v = dist[c] + (d <= 4 and 1 or SQ2)
                        if v < nv then nk, nv = c, v end
                    end
                end
            end
            if not nk then break end
            k = nk
        end
    end
    -- entries: runs of neighbouring bins count as one gap
    local nb = 360 // BIN
    res.entries = 0
    for b = 0, nb - 1 do
        if res.bins[b] and not res.bins[(b - 1) % nb] then res.entries += 1 end
    end
    if res.entries == 0 and next(res.bins) then res.entries = 1 end
    return res
end

-- Fewer entries first (one gap = one group of units), then longer paths (more time under fire). A door cut off is never allowed.
function Funnel.score(res)
    if res.unreachable > 0 then return -math.huge end
    return -res.entries * 1e6 + res.length
end

-- Wall rect of a spot (PlacementCore.arena_wall_cells with offset 0: 8 cells of 2 studs from the grid line, 2 studs thick).
function Funnel.wallRect(m, along, gx, gz)
    local x0, z0 = m.ox + gx * 16, m.oz + gz * 16
    if along == "x" then return { x0, z0, x0 + 16, z0 + 2 } end
    return { x0, z0, x0 + 2, z0 + 16 }
end

-- Greedy plan: up to `count` walls from `spots` ({ along, gx, gz }), each the one that improves the score most; a wall that touches no path changes
-- nothing and is not tried. Stops when no spot improves it. `yield` (optional) is called between trials so the game keeps running.
function Funnel.plan(m, spots, count, yield)
    local cur = Funnel.evaluate(m)
    local first = cur
    local chosen, used = {}, {}
    for _ = 1, count do
        local best, bestRes, bestScore = nil, nil, Funnel.score(cur) + 1
        for idx, s in spots do
            if used[idx] then continue end
            local r = Funnel.wallRect(m, s.along, s.gx, s.gz)
            local touches = false
            for _, k in cellsOf(m, r) do if cur.cells[k] then touches = true break end end
            if not touches then continue end
            Funnel.add(m, r, 1)
            local res = Funnel.evaluate(m)
            Funnel.add(m, r, -1)
            local sc = Funnel.score(res)
            if sc > bestScore then best, bestRes, bestScore = idx, res, sc end
            if yield then yield() end
        end
        if not best then break end
        used[best] = true
        local s = spots[best]
        Funnel.add(m, Funnel.wallRect(m, s.along, s.gx, s.gz), 1)
        table.insert(chosen, s)
        cur = bestRes
    end
    return chosen, first, cur
end

return Funnel
