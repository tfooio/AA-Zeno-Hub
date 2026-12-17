-- Heaven's Stadium gameplay helpers for Auto Play (src/autoplay.lua):
-- arena lanes, cover/wall/base geometry, hill scanning, entry anchors/paths, arena center,
-- Vegito fusion placement & prioritized arenaMove.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local StadiumPlay = {}
StadiumPlay.forceHill = {}

local ctx
function StadiumPlay.bind(c) ctx = c end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

------------------------------------------------------------------ arena lanes & ring
-- Heaven's Stadium (update 21.6, laneless levels): workspace._arena keeps the routes as "x1,z1,x2,z2,count;..." segments and the open spawn doors as "x,z;x,z".
-- One lane per open door: start at the segment nearest the door, follow from -> to links until the base (_base_centre). Read live 2026-12-13.
function StadiumPlay.arenaSig()
    local a = workspace:FindFirstChild("_arena")
    return a and (tostring(a:GetAttribute("_layout_seed")) .. "|" .. tostring(a:GetAttribute("_routes")) .. "|" .. tostring(a:GetAttribute("_open_doors")))
end

function StadiumPlay.arenaLanes()
    local a = workspace:FindFirstChild("_arena")
    local routes, doors, base = a and a:GetAttribute("_routes"), a and a:GetAttribute("_open_doors"), a and a:GetAttribute("_base_centre")
    if type(routes) ~= "string" or type(doors) ~= "string" or typeof(base) ~= "Vector3" then return {} end
    local y = a:GetAttribute("_floor_y") or base.Y
    local segs, byFrom = {}, {}
    for seg in routes:gmatch("[^;]+") do
        local x1, z1, x2, z2, n = seg:match("^%s*([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+),?([%-%d.]*)")
        if x1 then
            local s = { a = Vector2.new(tonumber(x1), tonumber(z1)), b = Vector2.new(tonumber(x2), tonumber(z2)), n = tonumber(n) or 1 }
            table.insert(segs, s)
            local key = ("%.0f,%.0f"):format(s.a.X, s.a.Y)
            byFrom[key] = byFrom[key] or {}
            table.insert(byFrom[key], s)
        end
    end
    local function nextOf(pt, seen)
        local best, bestD
        for dx = -1, 1 do for dz = -1, 1 do
            for _, s in byFrom[("%.0f,%.0f"):format(pt.X + dx, pt.Y + dz)] or {} do
                local d = (s.a - pt).Magnitude
                if not seen[s] and d <= 1.2 and (not best or s.n > best.n or (s.n == best.n and d < bestD)) then best, bestD = s, d end
            end
        end end
        return best
    end
    local base2, out = Vector2.new(base.X, base.Z), {}
    for door in doors:gmatch("[^;]+") do
        local dx, dz = door:match("([%-%d.]+),([%-%d.]+)")
        local start, startD = nil, 9
        for _, s in segs do
            local d = (s.a - Vector2.new(tonumber(dx), tonumber(dz))).Magnitude
            if d < startD then start, startD = s, d end
        end
        if start then
            local pts, seen, cur = { Vector3.new(start.a.X, y, start.a.Y) }, { [start] = true }, start
            for _ = 1, 600 do
                table.insert(pts, Vector3.new(cur.b.X, y, cur.b.Y))
                if (cur.b - base2).Magnitude < 12 then break end
                cur = nextOf(cur.b, seen)
                if not cur then break end
                seen[cur] = true
            end
            local lane = ctx.buildLane(pts)
            if lane then table.insert(out, lane) end
        end
    end
    return out
end

-- Stadium: the base and the distance from its centre at which units stand (0 = just outside the base circle: _base_keep_out + 0.8 studs).
local function arenaRing()
    local a = workspace:FindFirstChild("_arena")
    local base = a and a:GetAttribute("_base_centre")
    if typeof(base) ~= "Vector3" then return nil end
    local ring = Hub.Stadium.cfg().ring
    if ring <= 0 then ring = (tonumber(a:GetAttribute("_base_keep_out")) or 9) + 0.8 end
    return base, ring
end
StadiumPlay.arenaRing = arenaRing

------------------------------------------------------------------ hill scanning
-- Stadium hill units (user, 2026-12-15): on the Survival map the hills lie 20-110 studs from the base, far outside the search around an entry, so a hill unit
-- never found a spot. They scan every hill cell within HILL_SCAN of the base and score it by the enemy route steps (outside the base circle, weighted by the
-- routes sharing a step) inside the unit's range: the hill that covers the most of the enemy's way is first; the usual free-spot checks then take the first
-- free one down the list. Cached per range and routes string (a scan is ~1000 raycasts the first time). AutoPlay.forceHill[unitId] = true treats a unit
-- as a hill unit (tests: a Commander can stand on hills, the game's own data says hybrid).
local HILL_SCAN = 120
-- The game's own rule for a spot on a hill (PlacementCore.arena_spot_ok, hill branch): the surface is flat enough, and the hill stands >= 2.5 studs above the ground
-- at the spot and 0.5 studs around it. (Its last test, no terrain within 0.8 studs, is left to the server.)
local groundRp
local function hillSpotOk(pos)
    local T, rp = ctx.getTerrain()
    local hill = T and T:FindFirstChild("hill")
    local ground = T and T:FindFirstChild("ground")
    if not (hill and ground) then return false end
    groundRp = groundRp or RaycastParams.new()
    groundRp.FilterType, groundRp.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { ground }
    local top = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -4, 0), rp)
    if not top or top.Normal.Y < 0.6 or not top.Instance:IsDescendantOf(hill) then return false end
    local floor = workspace:Raycast(top.Position, Vector3.new(0, -60, 0), groundRp)
    if not floor or top.Position.Y - floor.Position.Y < 2.5 then return false end
    local hillRp = RaycastParams.new()
    hillRp.FilterType, hillRp.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { hill }
    for i = 0, 7 do
        local a = i * math.pi / 4
        local r = workspace:Raycast(pos + Vector3.new(math.cos(a) * 0.5, 4, math.sin(a) * 0.5), Vector3.new(0, -8, 0), hillRp)
        if not r or r.Position.Y - floor.Position.Y < 2.5 then return false end
    end
    return true
end

local allHillCache, hillCache = nil, {}
local arenaGeo, arenaGeoSig
local movedAt = {}

function StadiumPlay.clearCache()
    allHillCache = nil
    table.clear(hillCache)
    arenaGeo, arenaGeoSig = nil, nil
    table.clear(movedAt)
end

local function allArenaHills()
    ctx.syncLayout()
    local a = workspace:FindFirstChild("_arena")
    local base = arenaRing()
    if not (a and base) then return {} end
    local key = tostring(a:GetAttribute("_layout_seed")) .. "|" .. tostring(base)
    if allHillCache and allHillCache.key == key then return allHillCache.out end
    local out = {}
    local STEP = ctx.STEP
    local cx, cz = math.floor(base.X / STEP + 0.5), math.floor(base.Z / STEP + 0.5)
    local n = math.ceil(HILL_SCAN / STEP)
    for ix = cx - n, cx + n do
        if (ix - cx) % 12 == 0 then task.wait() end -- ~1000 raycasts + hill checks the first time: spread over frames
        for iz = cz - n, cz + n do
            local dx, dz = (ix - cx) * STEP, (iz - cz) * STEP
            if dx * dx + dz * dz <= HILL_SCAN * HILL_SCAN then
                local cl = ctx.cell(ix, iz, base.Y)
                if cl and cl.cls == "H" and hillSpotOk(cl.pos) then
                    table.insert(out, { pos = cl.pos, dx = dx, dz = dz, cls = "H", key = ix * 100003 + iz })
                end
            end
        end
    end
    allHillCache = { key = key, out = out }
    return out
end

local function nearestArenaHills(origin)
    local base = arenaRing()
    local o = origin or base
    if not o then return {} end
    local out = {}
    for _, h in allArenaHills() do
        local dx, dz = h.pos.X - o.X, h.pos.Z - o.Z
        table.insert(out, { pos = h.pos, score = -math.sqrt(dx * dx + dz * dz), cls = "H", key = h.key })
    end
    table.sort(out, function(x, y) return x.score > y.score end)
    return out
end

local function arenaHills(R0)
    ctx.syncLayout()
    local a = workspace:FindFirstChild("_arena")
    local base, ring = arenaRing()
    if not (a and base) then return {} end
    local sig = tostring(a:GetAttribute("_layout_seed")) .. "|" .. tostring(a:GetAttribute("_routes"))
    local hit = hillCache[R0]
    if hit and hit.sig == sig then return table.clone(hit.out) end
    local segs = {}
    for seg in tostring(a:GetAttribute("_routes")):gmatch("[^;]+") do
        local x1, z1, x2, z2, n = seg:match("^%s*([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+),?([%-%d.]*)")
        if x1 then
            local x, z = (tonumber(x1) + tonumber(x2)) / 2, (tonumber(z1) + tonumber(z2)) / 2
            if (x - base.X) ^ 2 + (z - base.Z) ^ 2 >= ring * ring then table.insert(segs, { x, z, tonumber(n) or 1 }) end
        end
    end
    local out = {}
    local reach2 = (R0 * 0.95) ^ 2
    for _, h in allArenaHills() do
        local cover = 0
        for _, g in segs do if (g[1] - h.pos.X) ^ 2 + (g[2] - h.pos.Z) ^ 2 <= reach2 then cover += g[3] end end
        if cover > 0 then table.insert(out, { pos = h.pos, score = cover * 100 - math.sqrt(h.dx * h.dx + h.dz * h.dz) * 0.1, cls = "H", key = h.key }) end
    end
    table.sort(out, function(x, y) return x.score > y.score end)
    hillCache[R0] = { sig = sig, out = out }
    return table.clone(out)
end
StadiumPlay.arenaHills = arenaHills

------------------------------------------------------------------ ranking helpers
function StadiumPlay.rankHills(h, R0, placed)
    local def = h.def
    if not (def.hill_unit or StadiumPlay.forceHill[h.id]) or ctx.roleOf(def) == "farm" then return nil end
    -- Stadium Vegito fusion (user, 2026-12-16): Carrot goes on the nearest hill (even off the path) so Vego can stand right beside him to fuse.
    if ctx.fuseOn() and h.id == ctx.FUSE_CARROT then
        local origin
        for _, pl in placed or {} do
            if pl.id == ctx.FUSE_VEGO then origin = pl.pos break end
        end
        local hills = nearestArenaHills(origin)
        if #hills > 0 then return hills end
    end
    local hills = arenaHills(R0)
    if #hills > 0 then return hills end
    return nil
end

function StadiumPlay.isFuseVego(h)
    return ctx.fuseOn() and h.id == ctx.FUSE_VEGO
end

-- Stadium buffers (user, 2026-12-13): a spot in range of every buffer standing (each other's range: the shorter one decides) first, then the
-- most damage units in range, even if some are left out. Copies too.
function StadiumPlay.scoreBuffers(out, R0, placed)
    local bufs, atk = {}, {}
    for _, pl in placed do
        if pl.buffer then table.insert(bufs, { pos = pl.pos, reach = math.min(R0, pl.range) * 0.95 })
        elseif pl.attacks then table.insert(atk, pl.pos) end
    end
    if #bufs + #atk > 0 then
        local function d(c, p) return (Vector3.new(c.pos.X - p.X, 0, c.pos.Z - p.Z)).Magnitude end
        -- a score, not a filter: when the best spot is taken or blocked, the next best one is tried
        for _, c in out do
            local all = true
            for _, b in bufs do if d(c, b.pos) > b.reach then all = false break end end
            local n = 0
            for _, p in atk do if d(c, p) <= R0 * 0.95 then n += 1 end end
            c.score += (all and 1e9 or 0) + n * 1e7
        end
    end
end

function StadiumPlay.scorePlacement(out, h, center)
    if StadiumPlay.isFuseVego(h) then -- Stadium Vegito fusion: Vego hugs Carrot's hill (base-facing side on a tie) so both stay in each other's range
        local base = arenaRing()
        for _, c in out do
            local dc = (Vector3.new(c.pos.X - center.X, 0, c.pos.Z - center.Z)).Magnitude
            local db = base and (Vector3.new(c.pos.X - base.X, 0, c.pos.Z - base.Z)).Magnitude or 0
            c.score = -dc * 10 - db * 0.1
        end
    else -- units line the base circle: a spot off the ring loses 4 points per stud
        local base, ring = arenaRing()
        if base then
            for _, c in out do c.score -= 4 * math.abs((Vector3.new(c.pos.X, 0, c.pos.Z) - Vector3.new(base.X, 0, base.Z)).Magnitude - ring) end
        end
    end
end

------------------------------------------------------------------ arena geometry & blocked checks
-- Stadium: the arena lists its cover and walls as "x0,z0,x1,z1;..." rectangles and keeps a circle around the base (_base_keep_out) free; a spot inside any
-- of them is refused by the game ("Cannot place unit here!"), so it is dropped here before any call.
local function arenaBlocked(pos, r, hill)
    local a = workspace:FindFirstChild("_arena")
    if not a then return false end
    local sig = tostring(a:GetAttribute("_cover")) .. tostring(a:GetAttribute("_walls"))
    if sig ~= arenaGeoSig then
        arenaGeoSig, arenaGeo = sig, {}
        for _, attr in { "_cover", "_walls" } do
            for rect in tostring(a:GetAttribute(attr) or ""):gmatch("[^;]+") do
                local x0, z0, x1, z1 = rect:match("([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+)")
                if x0 then
                    x0, z0, x1, z1 = tonumber(x0), tonumber(z0), tonumber(x1), tonumber(z1)
                    table.insert(arenaGeo, { math.min(x0, x1), math.min(z0, z1), math.max(x0, x1), math.max(z0, z1) })
                end
            end
        end
    end
    for _, q in (not hill and arenaGeo or {}) do -- the game checks the cover rects for ground spots only, a hill spot has its own rule (hillSpotOk)
        if pos.X > q[1] - r and pos.X < q[3] + r and pos.Z > q[2] - r and pos.Z < q[4] + r then return true end
    end
    local base = a:GetAttribute("_base_centre")
    if typeof(base) == "Vector3" then
        local keep = tonumber(a:GetAttribute("_base_keep_out")) or 9
        if (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(base.X, 0, base.Z)).Magnitude < keep + 0.3 then return true end -- the unit centre only has to clear the circle itself, not its own radius
    end
    return false
end
StadiumPlay.arenaBlocked = arenaBlocked

------------------------------------------------------------------ entry anchors & paths
-- The directions enemies reach the base from: route segments near the base are bucketed by angle (20 degrees, weighted by their route count), neighbouring
-- busy buckets form one entry. Following each door's lane does not work: at a fork the lane builder takes the busiest branch, so every door ends up on one side.
local function arenaEntries(a, base, ring)
    local w, sx, sz = {}, {}, {}
    for i = 0, 17 do w[i], sx[i], sz[i] = 0, 0, 0 end
    for seg in tostring(a:GetAttribute("_routes")):gmatch("[^;]+") do
        local x1, z1, _, _, n = seg:match("^%s*([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+),?([%-%d.]*)")
        if x1 then
            n = tonumber(n) or 1
            local dx, dz = tonumber(x1) - base.X, tonumber(z1) - base.Z
            local d = math.sqrt(dx * dx + dz * dz)
            if d >= ring - 4 and d <= ring + 26 and d > 0 then
                local b = math.floor((math.deg(math.atan2(dz, dx)) % 360) / 20)
                w[b] += n sx[b] += dx / d * n sz[b] += dz / d * n
            end
        end
    end
    local top, totx, totz = 0, 0, 0
    for i = 0, 17 do top = math.max(top, w[i]) totx += sx[i] totz += sz[i] end
    if top == 0 then return {} end
    local out = {}
    local function on(i) return w[i % 18] >= top * 0.1 end
    for i = 0, 17 do
        if on(i) and not on(i - 1) then
            local gw, gx, gz, j = 0, 0, 0, i
            while on(j) and j - i < 18 do gw += w[j % 18] gx += sx[j % 18] gz += sz[j % 18] j += 1 end
            if gx ~= 0 or gz ~= 0 then table.insert(out, { w = gw, dir = Vector3.new(gx, 0, gz).Unit }) end
        end
    end
    if #out == 0 and (totx ~= 0 or totz ~= 0) then out[1] = { w = 1, dir = Vector3.new(totx, 0, totz).Unit } end
    table.sort(out, function(p, q) return p.w > q.w end)
    return out
end

-- Group Survival Party Spread: when >1 player is in the server, fan each player's anchor angle slightly along the base ring by sorted UserId rank
-- so 2-4 hubs spread along the ring instead of fighting over the exact same cells.
local function partyAngleOffset()
    local list = Players:GetPlayers()
    if #list <= 1 then return 0 end
    table.sort(list, function(p, q) return p.UserId < q.UserId end)
    local rank = 1
    for i, p in list do if p == LP then rank = i break end end
    return (rank - (#list + 1) / 2) * math.rad(14)
end

local function entryAnchors(a, base, ring)
    local anchors = {}
    local off = partyAngleOffset()
    for i, e in arenaEntries(a, base, ring) do
        local ang = math.atan2(e.dir.Z, e.dir.X) + off
        anchors[i] = Vector3.new(base.X + math.cos(ang) * ring, base.Y, base.Z + math.sin(ang) * ring)
    end
    return anchors
end

-- Per entry (heaviest first): the busiest route segment about `dist` studs from the base, as { pos = its middle, dir = the way enemies walk along it (towards the
-- base), w = entry weight }. Defenses go there: traps on the path, cannons beside it.
function StadiumPlay.entryPaths(dist)
    local a = workspace:FindFirstChild("_arena")
    local base = a and a:GetAttribute("_base_centre")
    if typeof(base) ~= "Vector3" then return {} end
    local out = {}
    for _, e in arenaEntries(a, base, 13) do
        local best
        for seg in tostring(a:GetAttribute("_routes")):gmatch("[^;]+") do
            local x1, z1, x2, z2, n = seg:match("^%s*([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+),?([%-%d.]*)")
            if x1 then
                x1, z1, x2, z2, n = tonumber(x1), tonumber(z1), tonumber(x2), tonumber(z2), tonumber(n) or 1
                local dx, dz = x1 - base.X, z1 - base.Z
                local d = math.sqrt(dx * dx + dz * dz)
                if d > 0 and (dx * e.dir.X + dz * e.dir.Z) / d > 0.85 and (x2 ~= x1 or z2 ~= z1) then
                    local score = n * 100 - math.abs(d - dist)
                    if not best or score > best.score then best = { score = score, x1 = x1, z1 = z1, x2 = x2, z2 = z2 } end
                end
            end
        end
        if best then
            table.insert(out, {
                pos = Vector3.new((best.x1 + best.x2) / 2, base.Y, (best.z1 + best.z2) / 2),
                dir = Vector3.new(best.x2 - best.x1, 0, best.z2 - best.z1).Unit, w = e.w })
        end
    end
    return out
end

function StadiumPlay.entryAnchors(ring) -- for checks from the executor
    local a = workspace:FindFirstChild("_arena")
    local base = a and a:GetAttribute("_base_centre")
    return typeof(base) == "Vector3" and entryAnchors(a, base, ring or 13) or {}
end

------------------------------------------------------------------ Stadium Moves
-- Stadium Moves (budget = LocalPlayer attribute _arena_moves, spent by arena_move_unit(unit, cframe), both from the game's client code). A damage unit is
-- worth moving when it covers less than 60% of the enemy path it would cover at the best spot on the base circle (user, 2026-12-14: after the Survival
-- funnel a Muichiro on the far side covered 16 against 80 at the gap; the old rule, "no path in range at all", never fired because every path ends at the
-- base; with upgraded ranges of 31-37 studs it still reached 44%, so 40% was too low). Buffers stay. Coverage = route steps outside the base circle within the unit's range, weighted by how many routes share each step. The worst unit goes
-- first, to a free spot by the best angle; one Move per call, a unit at most once every 30 s. Called by src/stadium.lua.
function StadiumPlay.arenaMove()
    if Hub.Stadium and Hub.Stadium.knockedOut and Hub.Stadium.knockedOut() then return end
    local hb = ctx.getHotbar()
    if not (ctx.stad() and hb) then return end
    local moves = tonumber(LP:GetAttribute("_arena_moves")) or 0
    if moves < 1 then return end
    local a = workspace:FindFirstChild("_arena")
    local base, ring = arenaRing()
    if not (a and base) then return end
    local function readSegs()
        local out = {}
        for seg in tostring(a:GetAttribute("_routes")):gmatch("[^;]+") do
            local x1, z1, x2, z2, n = seg:match("^%s*([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+),?([%-%d.]*)")
            if x1 then
                local x, z = (tonumber(x1) + tonumber(x2)) / 2, (tonumber(z1) + tonumber(z2)) / 2
                if (x - base.X) ^ 2 + (z - base.Z) ^ 2 >= ring * ring then table.insert(out, { x, z, tonumber(n) or 1 }) end
            end
        end
        return out
    end
    local segs = readSegs()
    if #segs == 0 then return end
    local function cover(x, z, r)
        local c = 0
        for _, g in segs do if (g[1] - x) ^ 2 + (g[2] - z) ^ 2 <= r * r then c += g[3] end end
        return c
    end
    local floorY = tonumber(a:GetAttribute("_floor_y")) or base.Y
    local units = ctx.myUnits()
    local fused = false
    for _, u in units do if u._stats.id.Value == "vegito" then fused = true break end end
    local waitFuse = ctx.fuseOn() and not fused
    -- Keep 1 Move in reserve while Carrot + Vego are still waiting to fuse so Vegito can always move to the ground ring afterwards.
    if waitFuse and moves < 2 then return end
    local worst, worstRatio, worstAng, worstH, worstPos, worstR, worstBc, worstPrio, worstUrgent
    local bestFor = {} -- range -> best cover, its angle on the ring
    local function bestRing(r)
        if not bestFor[r] then
            local bc, ba = 0, 0
            for deg = 0, 355, 5 do
                local ang = math.rad(deg)
                local c = cover(base.X + math.cos(ang) * ring, base.Z + math.sin(ang) * ring, r)
                if c > bc then bc, ba = c, ang end
            end
            bestFor[r] = { bc, ba }
        end
        return bestFor[r][1], bestFor[r][2]
    end
    for _, u in units do
        if (movedAt[u] or 0) >= os.clock() then continue end
        local id = u._stats.id.Value
        if id == "vegito" then
            local def = ctx.defs[id]
            if def then
                local stR = u._stats:FindFirstChild("range")
                local r = math.max(stR and stR.Value or 0, def.range or 33)
                local bc, ba = bestRing(r)
                local pos = u:GetPivot().Position
                local ratio = bc > 0 and cover(pos.X, pos.Z, r) / bc or 1
                local onHill = (pos.Y - floorY) > 2.5
                local offRing = math.abs((flat(pos) - flat(base)).Magnitude - ring) > 6
                if onHill or offRing or ratio < 0.6 then
                    worst, worstRatio, worstAng, worstH, worstPos, worstR, worstBc, worstPrio, worstUrgent = u, ratio, ba, { id = id, def = def }, pos, r, bc, true, (onHill or offRing)
                end
            end
        elseif not worstPrio then
            local slot = ctx.slotOf(hb, u)
            local h = slot and hb[slot]
            -- Never pull Vego away from Carrot's hill before fusion.
            if h and not (waitFuse and h.id == ctx.FUSE_VEGO) and not ctx.isFarm(h.def) and not h.def.hill_unit and ctx.roleOf(h.def) ~= "buffer" then
                local r = ctx.plannedRange(slot, h)
                local bc, ba = bestRing(r)
                local pos = u:GetPivot().Position
                local ratio = bc > 0 and cover(pos.X, pos.Z, r) / bc or 1
                if ratio < 0.6 and (not worstRatio or ratio < worstRatio) then worst, worstRatio, worstAng, worstH, worstPos, worstR, worstBc = u, ratio, ba, h, pos, r, bc end
            end
        end
    end
    if not worst then return end
    local h, pos = worstH, worstPos
    -- Tries spot after spot until the game accepts one (user, 2026-12-15), and stops as soon as the move is not needed any more: the unit is gone or
    -- moved, no Move left, or fresh routes (a wall may have changed them meanwhile) already give it 60% of its best spot.
    movedAt[worst] = os.clock() + 30
    local tried, refused = 0, 0
    for k = 0, 40 do
        if not worst.Parent or (tonumber(LP:GetAttribute("_arena_moves")) or 0) < 1 then return end
        if tried > 0 then
            segs = readSegs()
            if #segs == 0 or (flat(worst:GetPivot().Position) - flat(pos)).Magnitude > 1 or (not worstUrgent and cover(pos.X, pos.Z, worstR) >= 0.6 * worstBc) then
                Core.log("stadium move", h.id, "not needed any more after", tried, "tries")
                return
            end
        end
        local ang = worstAng + (k % 2 == 1 and 1 or -1) * math.ceil(k / 2) * (2.2 * ctx.hitR(h.def) / ring)
        -- the ground point, like the game's own move (the unit's pivot is ~1.3 studs up: refused, seen live 2026-12-14)
        local p = Vector3.new(base.X + math.cos(ang) * ring, floorY, base.Z + math.sin(ang) * ring)
        local free = not arenaBlocked(p, 0.3)
        for _, o in ctx.myUnits() do if free and o ~= worst and (flat(o:GetPivot().Position) - flat(p)).Magnitude < 2 * ctx.hitR(h.def) then free = false end end
        if free then
            tried += 1
            local ok, res = pcall(Game.invoke, "arena_move_unit", worst, CFrame.new(p, Vector3.new(base.X, p.Y, base.Z)))
            Core.log("stadium move", h.id, ("(%.1f, %.1f) -> (%.1f, %.1f) cover %.0f%% of best try %d"):format(pos.X, pos.Z, p.X, p.Z, worstRatio * 100, tried), ok and tostring(res) or ("ERROR " .. tostring(res)))
            if ok and res then return true end
            refused += 1
            task.wait(0.4)
        end
    end
    Core.log("stadium move", h.id, ("no spot accepted (%d tried, cover %.0f%% of best)"):format(tried, worstRatio * 100))
end

------------------------------------------------------------------ arena center
-- Stadium: everything near the base. One group per entry (units take the entries in turn, in place order), a unique unit between the groups, farm units on
-- the side of the base away from every entry. Anchors sit `ring` studs from the base; the usual packing runs around them.
function StadiumPlay.arenaCenter(slot, h, placed, copyNo)
    local a = workspace:FindFirstChild("_arena")
    local base = a and a:GetAttribute("_base_centre")
    if typeof(base) ~= "Vector3" then return nil end
    local _, ring = arenaRing()
    local anchors = entryAnchors(a, base, ring)
    if #anchors == 0 then return nil end
    if ctx.isFarm(h.def) then
        local sum = Vector3.zero
        for _, p in anchors do sum += (flat(p) - flat(base)).Unit end
        local d1 = (flat(anchors[1]) - flat(base)).Unit
        local dir = sum.Magnitude > 0.3 and -sum.Unit or Vector3.new(-d1.Z, 0, d1.X)
        return Vector3.new(base.X + dir.X * (ring + 3), base.Y, base.Z + dir.Z * (ring + 3))
    end
    -- Stadium Vegito fusion (user, 2026-12-16): Vego stands on ground right next to Carrot's hill (or the nearest hill if Vego is placed first).
    if ctx.fuseOn() and h.id == ctx.FUSE_VEGO then
        for _, pl in placed or {} do
            if pl.id == ctx.FUSE_CARROT then return pl.pos end
        end
        local hills = nearestArenaHills(base)
        if #hills > 0 then return hills[1].pos end
    end
    -- Buffers (user, 2026-12-13): next to the buffers standing (they must be in each other's range), else where the most damage units
    -- stand within the buffer's range; rank() then picks the exact spot. Nothing standing yet = an entry, as below.
    if ctx.roleOf(h.def) == "buffer" and placed then
        local R = ctx.plannedRange(slot, h) * 0.95
        local best, bestN
        for _, pl in placed do if pl.buffer then return pl.pos end end
        for _, pl in placed do
            if pl.attacks then
                local n = 0
                for _, q in placed do if q.attacks and not q.buffer and (flat(q.pos) - flat(pl.pos)).Magnitude <= R then n += 1 end end
                if not bestN or n > bestN then best, bestN = pl.pos, n end
            end
        end
        if best then return best end
    end
    if ctx.placementCap(h) == 1 and #anchors > 1 then
        local sum = Vector3.zero
        for _, p in anchors do sum += (flat(p) - flat(base)).Unit end
        local d1 = (flat(anchors[1]) - flat(base)).Unit
        local dir = sum.Magnitude > 0.3 and sum.Unit or Vector3.new(-d1.Z, 0, d1.X) -- entries opposite each other: a point between them along the ring
        return Vector3.new(base.X + dir.X * ring, base.Y, base.Z + dir.Z * ring)
    end
    local n = 0 -- damage units placed before this one
    for sl, o in ctx.getHotbar() or {} do
        if sl ~= slot and not ctx.isFarm(o.def) and ctx.placementCap(o) ~= 1 and (ctx.placeOrd(sl) < ctx.placeOrd(slot) or (ctx.placeOrd(sl) == ctx.placeOrd(slot) and sl < slot)) then n += 1 end
    end
    return anchors[(n + (copyNo or 0)) % #anchors + 1]
end

return StadiumPlay
