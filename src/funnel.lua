-- Survival wall funnel (docs/features/heavens-stadium.md, user 2026-12-14): our own copy of the enemy pathing, to choose where our walls go
-- before any is placed (a placed wall cannot be taken back). Pure Luau, no game calls: tools/survival-sim/funnel_test.luau runs it offline.
-- Model (checked against the game's _routes, tools/survival-sim/paths.py): 2-stud cells centred at base + 2i + 1, 8 directions, no corner
-- cutting, cover and walls ("x0,z0,x1,z1;...") grown by 1 stud, each door walks the shortest way to the base centre.
local Funnel = {}

local PAD, R_ENTRY, BIN = 1, 40, 20 -- grow rects by; entries are read where paths cross 40 studs from the base; 20 degree bins
local R_ENTRY_SQ = R_ENTRY * R_ENTRY
local NUM_BINS = 360 // BIN

-- Integer edge weights for Dial's bucket queue: 12 ortho, 17 diag (17/12 = 1.4167 vs sqrt(2) = 1.4142, 0.17% error).
local ORTHO, DIAG = 12, 17
local B_MASK = 31 -- 32 buckets (ring buffer >= DIAG + 1)
local INF = 1e9
local STUD_SCALE = 2 / ORTHO

local bit_band = bit32.band
local table_create = table.create
local table_move = table.move
local math_floor = math.floor
local math_ceil = math.ceil
local math_min = math.min
local math_max = math.max
local math_atan2 = math.atan2
local math_deg = math.deg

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
    local i0, j0, W = m.i0, m.j0, m.W
    local ia = math_max(i0, math_floor((r[1] - PAD - m.ox - 1) / 2) + 1)
    local ib = math_min(m.i1, math_ceil((r[3] + PAD - m.ox - 1) / 2) - 1)
    local ja = math_max(j0, math_floor((r[2] - PAD - m.oz - 1) / 2) + 1)
    local jb = math_min(m.j1, math_ceil((r[4] + PAD - m.oz - 1) / 2) - 1)
    local n = 0
    for i = ia, ib do
        local di = i - i0 + 1
        for j = ja, jb do
            n += 1
            out[n] = di + (j - j0) * W
        end
    end
    return out
end
Funnel.cellsOf = cellsOf

local function addRect(m, r, delta)
    local i0, j0, W, PW = m.i0, m.j0, m.W, m._PW
    local block, pblock, baseDist = m.block, m._pblock, m._baseDist
    local ia = math_max(i0, math_floor((r[1] - PAD - m.ox - 1) / 2) + 1)
    local ib = math_min(m.i1, math_ceil((r[3] + PAD - m.ox - 1) / 2) - 1)
    local ja = math_max(j0, math_floor((r[2] - PAD - m.oz - 1) / 2) + 1)
    local jb = math_min(m.j1, math_ceil((r[4] + PAD - m.oz - 1) / 2) - 1)
    for j = ja, jb do
        local dj = j - j0
        local row = dj * W + 1 - i0
        local prow = (dj + 1) * PW + 2 - i0
        for i = ia, ib do
            local k = i + row
            local pk = i + prow
            block[k] += delta
            local nv = pblock[pk] + delta
            pblock[pk] = nv
            baseDist[pk] = nv == 0 and INF or -1
        end
    end
end

-- attrs: the arena's attributes as plain values (_cover, _walls, _open_doors strings, base = { x, z }).
function Funnel.map(attrs)
    local m = { ox = attrs.base[1], oz = attrs.base[2], doors = {} }
    local x0, x1, z0, z1 = m.ox, m.ox, m.oz, m.oz
    for x, z in (tostring(attrs._open_doors or "") .. ";"):gmatch("([%-%d%.]+),([%-%d%.]+);") do
        x, z = tonumber(x), tonumber(z)
        table.insert(m.doors, { x, z })
        x0, x1, z0, z1 = math_min(x0, x), math_max(x1, x), math_min(z0, z), math_max(z1, z)
    end
    m.i0, m.i1 = math_floor((x0 - 10 - m.ox) / 2), math_ceil((x1 + 10 - m.ox) / 2)
    m.j0, m.j1 = math_floor((z0 - 10 - m.oz) / 2), math_ceil((z1 + 10 - m.oz) / 2)
    local W, H = m.i1 - m.i0 + 1, m.j1 - m.j0 + 1
    local PW, PH = W + 2, H + 2
    local PN = PW * PH
    m.W, m.H = W, H
    m._PW, m._PH, m._PN = PW, PH, PN
    m.block = table_create(W * H, 0) -- count of rects over the cell (so a trial wall can be removed again)
    -- Padded block & baseDist arrays with a 1-cell sentinel border (-1 = blocked, INF = open) so the solver needs zero bounds checks or pblock lookups.
    local pblock = table_create(PN, 1)
    local baseDist = table_create(PN, -1)
    for j = 0, H - 1 do
        local prow = (j + 1) * PW + 1
        for i = 1, W do
            local pk = prow + i
            pblock[pk] = 0
            baseDist[pk] = INF
        end
    end
    m._pblock = pblock
    m._baseDist = baseDist
    for _, r in Funnel.rects(attrs._cover) do addRect(m, r, 1) end
    for _, r in Funnel.rects(attrs._walls) do addRect(m, r, 1) end
    m.goal = (0 - m.i0) + (0 - m.j0) * W + 1
    m._pgoal = (1 - m.i0) + (1 - m.j0) * PW + 1

    -- Precompute which padded cells belong to each door's 9x9 search box for O(1) early-exit detection.
    local doorTag = table_create(PN, 0)
    local doorMulti = nil
    for d = 1, #m.doors do
        local door = m.doors[d]
        local ci = math_floor((door[1] - m.ox - 1) / 2 + 0.5) - m.i0
        local cj = math_floor((door[2] - m.oz - 1) / 2 + 0.5) - m.j0
        for a = -4, 4 do
            local i = ci + a
            if i >= 0 and i < W then
                for b = -4, 4 do
                    local j = cj + b
                    if j >= 0 and j < H then
                        local pk = (i + 1) + (j + 1) * PW + 1
                        local prev = doorTag[pk]
                        if prev == 0 then
                            doorTag[pk] = d
                        elseif prev > 0 then
                            if prev ~= d then
                                if not doorMulti then doorMulti = {} end
                                local idx = #doorMulti + 1
                                doorMulti[idx] = { prev, d }
                                doorTag[pk] = -idx
                            end
                        else
                            table.insert(doorMulti[-prev], d)
                        end
                    end
                end
            end
        end
    end
    m._doorTag = doorTag
    m._doorMulti = doorMulti

    -- Reusable solver workspace (zero per-solve heap/table allocations).
    m._dist = table_create(PN, -1)
    local buckets = table_create(32)
    for i = 1, 32 do buckets[i] = table_create(256) end
    m._buckets = buckets
    m._blen = table_create(32, 0)
    m._doorStart = table_create(#m.doors, 0)
    m._doorDist = table_create(#m.doors, 0)
    return m
end

function Funnel.add(m, r, n)
    addRect(m, r, n)
end

-- Distance to the base for cells up to the farthest door (Dial's bucket queue, bucket-draining inner loop, unrolled 8-way, early exit).
local function solve(m)
    local PW = m._PW
    local dist = m._dist
    local buckets = m._buckets
    local blen = m._blen
    local doorTag = m._doorTag
    local doorMulti = m._doorMulti
    local doorStart = m._doorStart
    local doorDist = m._doorDist
    local numDoors = #m.doors

    table_move(m._baseDist, 1, m._PN, 1, dist)
    for i = 1, 32 do blen[i] = 0 end
    for d = 1, numDoors do doorStart[d] = 0 end

    if numDoors == 0 then return dist, 0 end

    local pgoal = m._pgoal
    dist[pgoal] = 0
    buckets[1][1] = pgoal
    blen[1] = 1

    local remaining = numDoors
    local queued = 1
    local curD = 0
    local bi = 1

    while queued > 0 do
        local len = blen[bi]
        while len == 0 do
            curD += 1
            bi = bit_band(curD, B_MASK) + 1
            len = blen[bi]
        end

        local b = buckets[bi]
        blen[bi] = 0
        queued -= len

        local g1 = curD + ORTHO
        local b1i = bit_band(g1, B_MASK) + 1
        local b1 = buckets[b1i]
        local l1 = blen[b1i]
        local l1_0 = l1

        local g2 = curD + DIAG
        local b2i = bit_band(g2, B_MASK) + 1
        local b2 = buckets[b2i]
        local l2 = blen[b2i]
        local l2_0 = l2

        for idx = len, 1, -1 do
            local pk = b[idx]
            if dist[pk] == curD then
                local tag = doorTag[pk]
                if tag ~= 0 then
                    if tag > 0 then
                        if doorStart[tag] == 0 then
                            doorStart[tag] = pk
                            doorDist[tag] = curD
                            remaining -= 1
                            if remaining == 0 then break end
                        end
                    else
                        local list = doorMulti[-tag]
                        for t = 1, #list do
                            local d = list[t]
                            if doorStart[d] == 0 then
                                doorStart[d] = pk
                                doorDist[d] = curD
                                remaining -= 1
                            end
                        end
                        if remaining == 0 then break end
                    end
                end

                local kR = pk + 1
                local dR = dist[kR]
                if dR > g1 then
                    dist[kR] = g1
                    l1 += 1
                    b1[l1] = kR
                end

                local kL = pk - 1
                local dL = dist[kL]
                if dL > g1 then
                    dist[kL] = g1
                    l1 += 1
                    b1[l1] = kL
                end

                local kD = pk + PW
                local dD = dist[kD]
                if dD > g1 then
                    dist[kD] = g1
                    l1 += 1
                    b1[l1] = kD
                end

                local kU = pk - PW
                local dU = dist[kU]
                if dU > g1 then
                    dist[kU] = g1
                    l1 += 1
                    b1[l1] = kU
                end

                if dR >= 0 then
                    if dD >= 0 then
                        local nk = kD + 1
                        if dist[nk] > g2 then
                            dist[nk] = g2
                            l2 += 1
                            b2[l2] = nk
                        end
                    end
                    if dU >= 0 then
                        local nk = kU + 1
                        if dist[nk] > g2 then
                            dist[nk] = g2
                            l2 += 1
                            b2[l2] = nk
                        end
                    end
                end
                if dL >= 0 then
                    if dD >= 0 then
                        local nk = kD - 1
                        if dist[nk] > g2 then
                            dist[nk] = g2
                            l2 += 1
                            b2[l2] = nk
                        end
                    end
                    if dU >= 0 then
                        local nk = kU - 1
                        if dist[nk] > g2 then
                            dist[nk] = g2
                            l2 += 1
                            b2[l2] = nk
                        end
                    end
                end
            end
        end

        if remaining == 0 then break end
        blen[b1i] = l1
        blen[b2i] = l2
        queued += (l1 - l1_0) + (l2 - l2_0)
    end

    return dist, remaining
end

-- Paths of every door: { cells = set of path cells, length (studs), unreachable (doors), bins = entry angle bins, entries (groups of bins) }.
function Funnel.evaluate(m)
    local dist, unreachable = solve(m)
    local W, PW, i0, j0, pgoal = m.W, m._PW, m.i0, m.j0, m._pgoal
    local pblock = m._pblock
    local doorStart, doorDist = m._doorStart, m._doorDist
    local cells, bins = {}, {}
    local totalLength = 0
    local numDoors = #m.doors

    for d = 1, numDoors do
        local pk = doorStart[d]
        if pk == 0 then continue end
        totalLength += doorDist[d] * STUD_SCALE
        local crossed = false
        for _ = 1, 5000 do
            if pk == pgoal then break end
            local pm1 = pk - 1
            local pj = pm1 // PW
            local pi = pm1 - pj * PW
            local i, j = pi - 1, pj - 1
            local k = i + j * W + 1
            cells[k] = (cells[k] or 0) + 1
            if not crossed then
                local x, z = (i + i0) * 2 + 1, (j + j0) * 2 + 1 -- relative to the base
                if x * x + z * z <= R_ENTRY_SQ then
                    crossed = true
                    bins[math_floor((math_deg(math_atan2(z, x)) % 360) / BIN)] = true
                end
            end

            local dk = dist[pk]
            local nk, nv = 0, INF
            local kR, kL, kD, kU = pk + 1, pk - 1, pk + PW, pk - PW
            local openR = pblock[kR] == 0
            local openL = pblock[kL] == 0
            local openD = pblock[kD] == 0
            local openU = pblock[kU] == 0

            if openR then
                local dc = dist[kR]
                if dc < dk then local v = dc + ORTHO if v < nv then nk, nv = kR, v end end
            end
            if openL then
                local dc = dist[kL]
                if dc < dk then local v = dc + ORTHO if v < nv then nk, nv = kL, v end end
            end
            if openD then
                local dc = dist[kD]
                if dc < dk then local v = dc + ORTHO if v < nv then nk, nv = kD, v end end
            end
            if openU then
                local dc = dist[kU]
                if dc < dk then local v = dc + ORTHO if v < nv then nk, nv = kU, v end end
            end
            if openR then
                if openD then
                    local c = kD + 1
                    if pblock[c] == 0 then
                        local dc = dist[c]
                        if dc < dk then local v = dc + DIAG if v < nv then nk, nv = c, v end end
                    end
                end
                if openU then
                    local c = kU + 1
                    if pblock[c] == 0 then
                        local dc = dist[c]
                        if dc < dk then local v = dc + DIAG if v < nv then nk, nv = c, v end end
                    end
                end
            end
            if openL then
                if openD then
                    local c = kD - 1
                    if pblock[c] == 0 then
                        local dc = dist[c]
                        if dc < dk then local v = dc + DIAG if v < nv then nk, nv = c, v end end
                    end
                end
                if openU then
                    local c = kU - 1
                    if pblock[c] == 0 then
                        local dc = dist[c]
                        if dc < dk then local v = dc + DIAG if v < nv then nk, nv = c, v end end
                    end
                end
            end
            if nk == 0 then break end
            pk = nk
        end
    end

    -- entries: runs of neighbouring bins count as one gap
    local entries = 0
    for b = 0, NUM_BINS - 1 do
        if bins[b] and not bins[(b - 1) % NUM_BINS] then entries += 1 end
    end
    if entries == 0 and next(bins) then entries = 1 end
    return { cells = cells, length = totalLength, unreachable = unreachable, bins = bins, entries = entries }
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
    local nSpots = #spots
    local block, pblock, baseDist = m.block, m._pblock, m._baseDist
    local W, PW = m.W, m._PW

    -- Precompute grid and padded cell indices for each candidate spot once.
    local spotK = table_create(nSpots)
    local spotPK = table_create(nSpots)
    for idx = 1, nSpots do
        local s = spots[idx]
        local ks = cellsOf(m, Funnel.wallRect(m, s.along, s.gx, s.gz))
        local n = #ks
        local pks = table_create(n)
        for t = 1, n do
            local km1 = ks[t] - 1
            local j = km1 // W
            local i = km1 - j * W
            pks[t] = (i + 1) + (j + 1) * PW + 1
        end
        spotK[idx] = ks
        spotPK[idx] = pks
    end

    local chosen, used = {}, {}
    for _ = 1, count do
        local best, bestRes, bestScore = nil, nil, Funnel.score(cur) + 1
        local curCells = cur.cells
        for idx = 1, nSpots do
            if used[idx] then continue end
            local ks = spotK[idx]
            local n = #ks
            local touches = false
            for t = 1, n do
                if curCells[ks[t]] then touches = true break end
            end
            if not touches then continue end

            local pks = spotPK[idx]
            for t = 1, n do
                local pk = pks[t]
                block[ks[t]] += 1
                pblock[pk] += 1
                baseDist[pk] = -1
            end
            local res = Funnel.evaluate(m)
            for t = 1, n do
                local pk = pks[t]
                block[ks[t]] -= 1
                local nv = pblock[pk] - 1
                pblock[pk] = nv
                if nv == 0 then baseDist[pk] = INF end
            end

            local sc = Funnel.score(res)
            if sc > bestScore then best, bestRes, bestScore = idx, res, sc end
            if yield then yield() end
        end
        if not best then break end
        used[best] = true
        local ks, pks = spotK[best], spotPK[best]
        for t = 1, #ks do
            local pk = pks[t]
            block[ks[t]] += 1
            pblock[pk] += 1
            baseDist[pk] = -1
        end
        table.insert(chosen, spots[best])
        cur = bestRes
    end
    return chosen, first, cur
end

return Funnel
