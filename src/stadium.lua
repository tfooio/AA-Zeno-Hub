-- Heaven's Stadium (update 21.6.0, 2026-12-13): own tab, own switch. docs/features/heavens-stadium.md
-- Lobby: enters Fight or Climb by itself (open_arena_portal, then request_start_game for the pad when the game opens one; both seen live).
-- Match: while piloting, Auto Play runs even if its own switch is off (lanes come from workspace._arena, src/autoplay.lua), and src/match.lua votes start,
-- skips waves and replays (set_game_finished_vote "replay" is the end screen's Next Floor / Replay button).
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local env = getgenv()

local cfg = Core.config.stadium or {}
Core.config.stadium = cfg
for k, v in { on = false, mode = "Climb", highest = true, floor = 1, upgrade = true, method = "Cheapest first (farms first)", ring = 0, defenses = true, upgrade_one = false, boosts = false, walls = true, repairWalls = true, wallReserve = 1, charm = true, heal = false, moves = true, funnel = true, hordeWave = 0, hordeThen = "No", buyWalls = false, buyMax = 20000, group = "", lastHosted = 0, regroupAt = 0 } do
    if cfg[k] == nil then cfg[k] = v end
end

if cfg.ring == 22 then cfg.ring = 0 end
-- Place Order list: Script = hotbar order, Custom = the list's order (same as the Auto Play tab). Anyone who set an order with the old sliders starts on Custom.
if cfg.place_custom == nil then
    cfg.place_custom = false
    for _, u in (Core.config.autoplay and Core.config.autoplay.unit_stadium) or {} do if u.order then cfg.place_custom = true end end
end -- 22 was the first default; 0 now means right alongside the base
local Stadium = {}
local Funnel = Hub.require("funnel")
function Stadium.cfg() return cfg end -- read by src/autoplay.lua
local function alive() return env.ZenoHub == Hub end
local function log(...) Core.log("stadium", ...) end
local function inArena() return Hub.mode == "match" and workspace:FindFirstChild("_arena") ~= nil end

-- Group Survival: true when the local player's base in workspace._arena.live_bases has fallen (verified from n_bf068c983ccf _own_arena_base_standing).
function Stadium.knockedOut()
    if not inArena() then return false end
    local data = workspace:FindFirstChild("_DATA")
    local started = data and data:FindFirstChild("GameStarted")
    local finished = data and data:FindFirstChild("GameFinished")
    if not (started and started.Value) or (finished and finished.Value) then return false end
    local a = workspace:FindFirstChild("_arena")
    local lb = a and a:FindFirstChild("live_bases")
    if not lb then return false end
    local children = lb:GetChildren()
    if #children == 0 then return false end
    for _, child in children do
        if child:GetAttribute("_owner") == LP.UserId then
            local hum = child:FindFirstChildWhichIsA("Humanoid", true)
            return hum ~= nil and hum.Health <= 0
        end
    end
    return true
end
-- True while the switch is on, we stand in a Stadium match, and our base is still standing: read by src/match.lua and src/autoplay.lua.
function Stadium.piloting() return cfg.on and inArena() and not Stadium.knockedOut() end
-- Own settings and placement apply in a Stadium match when the switch is on or Show Plan is previewing them (src/autoplay.lua).
local planOn = false
function Stadium.profile() return inArena() and (cfg.on or planOn) end

-- Defenses (the Defenses panel in a Stadium match): placed with spawn_unit(unit_uuid, cframe) like the Misty Defenses, uuids from session.defense_units
-- (GUIService.session.defense_units: a table keyed "arena_stock_N", one entry per kind with item_cap copies and item_used placed; the wall entry has no uuid). Mines and the Crusader Decoy go on the enemy path of each entry; cannons and the
-- lighthouse stand a little behind them, beside the path, facing the enemies. The game rotates in quarter turns, so the facing is rounded to an axis.
local lastMsg, lastMsgAt = nil, 0
do
    local ok, ev = pcall(function() return game:GetService("ReplicatedStorage").endpoints.server_to_client.show_message end)
    if ok then table.insert(Hub.connections, ev.OnClientEvent:Connect(function(text) lastMsg, lastMsgAt = tostring(text), os.clock() end)) end
end
-- kind -> { distance from the base along the path, studs beside the path (0 = on it), facing the enemies }
local KINDS = {
    arena_mine = { 22, 0, false }, arena_barricade = { 30, 0, false },
    arena_air_cannon = { 14, 5, true }, arena_gum_cannon = { 14, -5, true }, arena_lighthouse = { 9, 6, true },
}
local RANK = { arena_mine = 1, arena_barricade = 2, arena_air_cannon = 3, arena_gum_cannon = 4, arena_lighthouse = 5 }
local function guiService()
    local ok, svc = pcall(Game.loader().load_client_service, script, "GUIService")
    return ok and svc or nil
end
local function defenseSession()
    local svc = guiService()
    return svc and svc.session or nil
end
local function axis(v) -- a direction rounded to the nearest of the four axes
    if math.abs(v.X) >= math.abs(v.Z) then return Vector3.new(v.X >= 0 and 1 or -1, 0, 0) end
    return Vector3.new(0, 0, v.Z >= 0 and 1 or -1)
end
local nextTry, never = {}, {}
local defensesBusy, matchLoadedAt = false, os.clock()
-- The game's own rules for a Defense spot (PlacementCore.grid_snap / decoy_spot_ok): the centre snaps to a 4 stud grid anchored on the base centre; the 4 stud
-- square must not touch a cover or wall rectangle; at least _decoy_base_gap (the Crusader Decoy) or _defense_base_gap (the others) from the base; at least
-- _decoy_door_gap from every spawn door part. Checked here too so only legal cells are sent.
local GRID = 4
local function legal(a, p, lure)
    local base = a:GetAttribute("_base_centre")
    local flat = Vector3.new(p.X, 0, p.Z)
    local gap = tonumber(a:GetAttribute(lure and "_decoy_base_gap" or "_defense_base_gap")) or tonumber(a:GetAttribute("_decoy_base_gap"))
    if gap and typeof(base) == "Vector3" and (flat - Vector3.new(base.X, 0, base.Z)).Magnitude < gap then return false end
    for _, attr in { "_cover", "_walls" } do
        for x0, z0, x1, z1 in (tostring(a:GetAttribute(attr) or "") .. ";"):gmatch("([%-%d.]+),([%-%d.]+),([%-%d.]+),([%-%d.]+);") do
            x0, z0, x1, z1 = tonumber(x0), tonumber(z0), tonumber(x1), tonumber(z1)
            if p.X - 2 < math.max(x0, x1) - 0.05 and p.X + 2 > math.min(x0, x1) + 0.05 and p.Z - 2 < math.max(z0, z1) - 0.05 and p.Z + 2 > math.min(z0, z1) + 0.05 then return false end
        end
    end
    local door = tonumber(a:GetAttribute("_decoy_door_gap"))
    local spawns = a:FindFirstChild("spawns")
    if door and spawns then
        for _, c in spawns:GetChildren() do
            if c:IsA("BasePart") and (flat - Vector3.new(c.Position.X, 0, c.Position.Z)).Magnitude < door then return false end
        end
    end
    return true
end
-- Legal grid cells next to the wanted spot, nearest first (a spot beside an earlier Defense is skipped by the server's hitbox check, and then the next one is tried).
local function defenseSpots(a, d, count, keep)
    local kind = KINDS[d.item_id]
    local n = d.item_used or 0
    local along = kind[1] + keep + math.floor(n / count) * 5 -- copies take the entries in turn, then sit further along the path
    local P = Hub.AutoPlay.entryPaths(along)
    local q = P[(n % #P) + 1]
    if not q then return {} end
    local base = a:GetAttribute("_base_centre")
    local want = q.pos + Vector3.new(-q.dir.Z, 0, q.dir.X) * kind[2]
    local y = tonumber(a:GetAttribute("_floor_y")) or q.pos.Y
    local look = kind[3] and axis(-q.dir) or axis(q.dir)
    local cells = {}
    for i = -4, 4 do
        for j = -4, 4 do
            local x = base.X + (math.floor((want.X - base.X) / GRID) + 0.5 + i) * GRID
            local z = base.Z + (math.floor((want.Z - base.Z) / GRID) + 0.5 + j) * GRID
            local pos = Vector3.new(x, y, z)
            if legal(a, pos, d.item_id == "arena_barricade") then table.insert(cells, { pos = pos, look = look, dist = (Vector3.new(x, 0, z) - Vector3.new(want.X, 0, want.Z)).Magnitude }) end
        end
    end
    table.sort(cells, function(u, v) return u.dist < v.dist end)
    return { table.unpack(cells, 1, 6) }
end
local function hasPendingDefenses()
    local s = defenseSession()
    if not (cfg.defenses and s and type(s.defense_units) == "table") then return false end
    for _, d in s.defense_units do
        if KINDS[d.item_id] and not never[d.item_id] and d.unit_uuid and (d.item_used or 0) < (d.item_cap or 1) and (d.d or 1) > 0 and (nextTry[d.unit_uuid] or 0) < os.clock() then
            return true
        end
    end
    return false
end
local function placeDefenses()
    local a, s = workspace:FindFirstChild("_arena"), defenseSession()
    local AP = Hub.AutoPlay
    if not (a and s and type(s.defense_units) == "table" and AP and AP.entryPaths) then return end
    local keep = tonumber(a:GetAttribute("_base_keep_out")) or 9
    local paths = AP.entryPaths(KINDS.arena_mine[1] + keep)
    if #paths == 0 then return end
    local list = {}
    for _, d in s.defense_units do
        if KINDS[d.item_id] and not never[d.item_id] and d.unit_uuid and (d.item_used or 0) < (d.item_cap or 1) and (d.d or 1) > 0 and (nextTry[d.unit_uuid] or 0) < os.clock() then table.insert(list, d) end
    end
    if #list == 0 then return end
    table.sort(list, function(x, y) return RANK[x.item_id] < RANK[y.item_id] end)
    defensesBusy = true
    local okAll, errAll = xpcall(function()
        for _, d in list do
            if not alive() or Stadium.knockedOut() then break end
            local done
            for _, c in defenseSpots(a, d, #paths, keep) do
                lastMsg = nil
                local ok, res = pcall(Game.invoke, "spawn_unit", d.unit_uuid, CFrame.lookAt(c.pos, c.pos + c.look))
                if ok and res == true then
                    log("defense placed", d.item_id, ("at (%.1f, %.1f) facing (%d, %d)"):format(c.pos.X, c.pos.Z, c.look.X, c.look.Z))
                    done = true
                    break
                end
                if lastMsg and os.clock() - lastMsgAt < 1 then
                    log("defense refused", d.item_id, lastMsg)
                    if lastMsg:find("can't be placed in") then never[d.item_id] = true break end
                end
                task.wait(0.3)
            end
            if not done then nextTry[d.unit_uuid] = os.clock() + 15 end
            task.wait(1)
        end
    end, debug.traceback)
    defensesBusy = false
    if not okAll then error(errAll) end
end

-- Auto Use Active Charm (verified from n_7c5d0c3b607c & n_706915b0de3e): equipped active charms (e.g. arena_clockwork_round) are cast via
-- use_arena_charm_active(item_id); cooldown ready timestamps (server time) live in GUIService._arena_charm_ready[item_id] from s2c arena_charm_cooldown.
local charmNext = {}
local function useActiveCharms()
    local svc = guiService()
    local s = svc and svc.session
    if not (svc and s) then return end
    local activeIds = {}
    local panel = svc.arena_charms_panel_ui
    local activeMap = (panel and type(panel.ACTIVE_CHARMS) == "table") and panel.ACTIVE_CHARMS or { arena_clockwork_round = true }
    if panel and type(panel.slots) == "table" then
        for _, slot in panel.slots do
            local aid = typeof(slot) == "Instance" and slot:GetAttribute("_active_id")
            if type(aid) == "string" and aid ~= "" then activeIds[aid] = true end
        end
    end
    local okCore, core = pcall(Game.loader().load_core_service, script, "HeavensArenaCore")
    local pd = s.profile_data or Game.profile()
    if okCore and core and pd and pd._heavens_arena and s.inventory then
        local okEq, eq = pcall(core.equipped, pd._heavens_arena, s.inventory)
        for _, uuid in okEq and type(eq) == "table" and eq or {} do
            local okItem, item = pcall(core.charm_item, s.inventory, uuid)
            if okItem and type(item) == "table" and activeMap[item.item_id] then activeIds[item.item_id] = true end
        end
    end
    local readyMap = svc._arena_charm_ready or {}
    local nowSrv, nowClk = workspace:GetServerTimeNow(), os.clock()
    for aid in activeIds do
        local readyAt = tonumber(readyMap[aid]) or 0
        if nowSrv >= readyAt and nowClk >= (charmNext[aid] or 0) then
            charmNext[aid] = nowClk + 5
            local ok, res = pcall(Game.invoke, "use_arena_charm_active", aid)
            log("charm active", aid, ok and tostring(res) or ("ERROR " .. tostring(res)))
        end
    end
end

-- Auto Heal (Texture Gum, verified from n_171dc8a0affe & n_50b1be4e874d): HeavensArenaCore.read(_heavens_arena) -> floor, hp, t, max_hp;
-- item id GameplaySettings.HEAVENS_ARENA.heal_item ("arena_stretchy_band"); remote use_arena_heal() with no args (allowed in lobby, before Wave 1, or after match).
local healNext = 0
local function autoHeal()
    if not cfg.heal or os.clock() < healNext then return false end
    local s = defenseSession()
    local pd = (s and s.profile_data) or Game.profile()
    local data = pd and pd._heavens_arena
    if not data then return false end
    local okCore, core = pcall(Game.loader().load_core_service, script, "HeavensArenaCore")
    if not (okCore and core) then return false end
    local _, hp, _, maxHp = core.read(data)
    if not (tonumber(hp) and tonumber(maxHp) and math.ceil(hp) < maxHp) then return false end
    local okGs, gs = pcall(Game.data, "GameplaySettings")
    local healItem = (okGs and gs and gs.HEAVENS_ARENA and gs.HEAVENS_ARENA.heal_item) or "arena_stretchy_band"
    local inv = s and s.inventory
    local count = inv and (inv:get_number_of_owned_item(healItem) or 0) or 0
    if count <= 0 then return false end
    healNext = os.clock() + 2.5
    local ok, res = pcall(Game.invoke, "use_arena_heal")
    log("heal", ("%d/%d"):format(math.ceil(hp), maxHp), "gum", count, ok and tostring(res) or ("ERROR " .. tostring(res)))
    return ok and res ~= false
end
-- Results screen "Boost Your Rewards!": the game refuses Next Floor / Replay until Use Boosts or Don't Use is sent (seen live 2026-12-13: every replay
-- vote fell through to the lobby). Same calls as the window's buttons: claim_arena_boosts(buckets, teacups) with up to max_boosts each (12), or (0, 0);
-- Survival keeps them instead (keep_arena_boosts). Called by src/match.lua before the replay vote.
function Stadium.settleBoosts()
    local level = Game.loader().LevelData
    if level and level._heavens_arena_mode == "survival" then
        local ok, err = pcall(Game.invoke, "keep_arena_boosts")
        return log("boosts kept (survival)", ok and "" or err)
    end
    local b, t = 0, 0
    if cfg.boosts then
        local s = defenseSession()
        local inv = s and s.inventory
        local okc, gs = pcall(Game.data, "GameplaySettings")
        local cap = okc and gs and gs.HEAVENS_ARENA and tonumber(gs.HEAVENS_ARENA.max_boosts) or 12
        if inv then
            b = math.min(cap, inv:get_number_of_owned_item("arena_candy_bucket") or 0)
            t = math.min(cap, inv:get_number_of_owned_item("arena_fortune_teacup") or 0)
        end
    end
    local ok, res = pcall(Game.invoke, "claim_arena_boosts", b, t)
    log("boosts", b, t, ok and (type(res) == "table" and ("used " .. tostring(res.used) .. " teacups " .. tostring(res.teacups) .. " candies " .. tostring(res.candies)) or tostring(res)) or ("ERROR " .. tostring(res)))
end
-- Survival: a destroyed wall is put back on its own spot. Walls are terrain models with _box ("x0,z0,x1,z1") and an hp NumberValue (read live 2026-12-13);
-- the spot is the game's grid (PlacementCore.arena_wall_snap(centre, along)), the call request_place_arena_wall(along, gx, gz) (returns ok, walls left).
local wallSpots, wallNext, wallsOut = {}, {}, false
local function placementCore()
    local ok, pc = pcall(Game.loader().load_core_service, script, "PlacementCore")
    return ok and pc or nil
end
local function wallKey(m) return m:GetAttribute("_box") end
function Stadium.wallSpots() return wallSpots end -- for checks from the executor
-- A wall can go down while free walls are left, or (Buy Walls, user 2026-12-14) when they are gone and the game prices the next one: the same
-- request_place_arena_wall then takes the price from the match money (wall_price in session.defense_units.arena_wall: 2,500, then x1.5 each;
-- the game's own panel shows "expensive" when money < price).
local function canPlaceWall()
    local s = defenseSession()
    local w = s and s.defense_units and s.defense_units.arena_wall
    if not w then return not wallsOut end
    if (tonumber(w.count) or 0) > 0 then return true end
    local price = tonumber(w.wall_price)
    if not (cfg.buyWalls and w.free_wall and price) then return false end
    local res = LP:FindFirstChild("_stats") and LP._stats:FindFirstChild("resource")
    return price <= cfg.buyMax and res ~= nil and res.Value >= price
end
local function replaceWalls()
    local a = workspace:FindFirstChild("_arena")
    local t = workspace:FindFirstChild("_terrain") and workspace._terrain:FindFirstChild("terrain")
    local PC = placementCore()
    if not (a and t and PC) then return end
    local y = tonumber(a:GetAttribute("_floor_y")) or 0
    local aliveWalls = {}
    for _, m in t:GetChildren() do
        local box, hp = wallKey(m), m:FindFirstChild("hp")
        if m:IsA("Model") and type(box) == "string" and hp and hp:IsA("NumberValue") and (m:GetAttribute("_base") or type(hp:GetAttribute("max")) == "number") then
            if hp.Value > 0 then aliveWalls[box] = true end
            if not wallSpots[box] then
                local x0, z0, x1, z1 = box:match("([^,]+),([^,]+),([^,]+),([^,]+)")
                x0, z0, x1, z1 = tonumber(x0), tonumber(z0), tonumber(x1), tonumber(z1)
                if x0 then
                    local along = math.abs(x1 - x0) >= math.abs(z1 - z0) and "x" or "z"
                    local _, gx, gz = PC.arena_wall_snap(Vector3.new((x0 + x1) / 2, y, (z0 + z1) / 2), along)
                    wallSpots[box] = { along = along, gx = gx, gz = gz }
                end
            end
        end
    end
    -- Survival has no wall models: its walls are only the arena's _walls rects (read live 2026-12-14), a broken one drops out of the list.
    if not next(aliveWalls) then
        for _, r in Funnel.rects(a:GetAttribute("_walls")) do
            local box = ("%.2f,%.2f,%.2f,%.2f"):format(r[1], r[2], r[3], r[4])
            aliveWalls[box] = true
            if not wallSpots[box] then
                local along = math.abs(r[3] - r[1]) >= math.abs(r[4] - r[2]) and "x" or "z"
                local _, gx, gz = PC.arena_wall_snap(Vector3.new((r[1] + r[3]) / 2, y, (r[2] + r[4]) / 2), along)
                wallSpots[box] = { along = along, gx = gx, gz = gz }
            end
        end
    end
    for box, w in wallSpots do
        if not alive() or Stadium.knockedOut() then return end
        if not canPlaceWall() then return end
        if cfg.walls and not aliveWalls[box] and (wallNext[box] or 0) < os.clock() then
            wallNext[box] = os.clock() + 10
            -- the game's own check first (a map wall trimmed against cover cannot be rebuilt full length: "along_cover")
            local can = PC.arena_wall_spot_ok(w.along, w.gx, w.gz) or PC.arena_wall_repair_target(w.along, w.gx, w.gz) ~= nil
            if not can then continue end
            -- other players may have walled since: never close the last way in (the same check as the funnel)
            local base = a:GetAttribute("_base_centre")
            if typeof(base) == "Vector3" then
                local live = Funnel.map({ _cover = a:GetAttribute("_cover"), _walls = a:GetAttribute("_walls"), _open_doors = a:GetAttribute("_open_doors"), base = { base.X, base.Z } })
                Funnel.add(live, Funnel.wallRect(live, w.along, w.gx, w.gz), 1)
                if Funnel.evaluate(live).unreachable > 0 then continue end
            end
            local ok, placed, left = pcall(Game.invoke, "request_place_arena_wall", w.along, w.gx, w.gz)
            log("wall", w.along, w.gx, w.gz, ok and (tostring(placed) .. " left " .. tostring(left)) or ("ERROR " .. tostring(placed)))
            if ok and type(left) == "number" and left <= 0 and not cfg.buyWalls then wallsOut = true log("walls: none left") return end
            task.wait(0.5)
        elseif cfg.repairWalls and aliveWalls[box] and (wallNext[box] or 0) < os.clock() and PC.arena_wall_repair_target(w.along, w.gx, w.gz) ~= nil then
            wallNext[box] = os.clock() + 10
            local ok, placed, left = pcall(Game.invoke, "request_place_arena_wall", w.along, w.gx, w.gz)
            log("wall repair", w.along, w.gx, w.gz, ok and (tostring(placed) .. " left " .. tostring(left)) or ("ERROR " .. tostring(placed)))
            if ok and type(left) == "number" and left <= 0 and not cfg.buyWalls then wallsOut = true log("walls: none left") return end
            task.wait(0.5)
        end
    end
end
-- Survival wall funnel (user, 2026-12-14): our walls go where the path model (src/funnel.lua) gives the fewest entries into the base, then the longest
-- paths; Auto Play then groups the units at that entry by itself (its entries come from _routes). Planned at the start and again when new doors open,
-- with the walls still in stock (session.defense_units.arena_wall: count / wall_cap / wall_used, read live).
local funnelDoors, funnelBusy, refused = nil, false, false
local funnelTurnDoors, funnelTurnAt = nil, 0
local refusedSpots = {} -- "x,1,5" -> true: refused by the server, not tried again in this arena
local wasStarted = false
local function wallStock()
    local s = defenseSession()
    local w = s and s.defense_units and s.defense_units.arena_wall
    if not w then return 0 end
    if tonumber(w.wall_cap) and tonumber(w.wall_used) then return math.max(0, w.wall_cap - w.wall_used) end
    return tonumber(w.count) or 0
end
local function autoWalls()
    local a = workspace:FindFirstChild("_arena")
    local PC = placementCore()
    if funnelBusy or not (a and PC) then return end
    local doors = a:GetAttribute("_open_doors")
    if doors == funnelDoors then return end
    local reserve = math.max(0, tonumber(cfg.wallReserve) or 0)
    local left = math.max(0, wallStock() - reserve)
    if left <= 0 then funnelDoors = doors return end
    -- Group Survival: every hub planning at once from the same map closed every entry between them (user, 2026-12-14). They take turns in host
    -- order (A-Z), 30 s apart, so each plans around the walls already down.
    local turn = Stadium.groupTurn and Stadium.groupTurn() or 1
    if turn > 1 then
        if funnelTurnDoors ~= doors then funnelTurnDoors, funnelTurnAt = doors, os.clock() + 30 * (turn - 1) end
        if os.clock() < funnelTurnAt then return end
    end
    funnelBusy = true
    task.spawn(function()
        local ok, err = pcall(function()
            local base = a:GetAttribute("_base_centre")
            local m = Funnel.map({ _cover = a:GetAttribute("_cover"), _walls = a:GetAttribute("_walls"), _open_doors = doors, base = { base.X, base.Z } })
            -- arena_wall_spot_ok does not look at units; the server does ("overlap_unit", seen live): spots within 3 studs of a unit are skipped
            local units = {}
            local folder = workspace:FindFirstChild("_UNITS")
            for _, u in folder and folder:GetChildren() or {} do local p = u:GetPivot().Position table.insert(units, { p.X, p.Z }) end
            local spots = {}
            for gx = -6, 6 do
                for gz = -6, 6 do
                    for _, along in { "x", "z" } do
                        local r = Funnel.wallRect(m, along, gx, gz)
                        local free = true
                        for _, u in units do
                            if u[1] > r[1] - 3 and u[1] < r[3] + 3 and u[2] > r[2] - 3 and u[2] < r[4] + 3 then free = false break end
                        end
                        if free and not refusedSpots[along .. "," .. gx .. "," .. gz] and PC.arena_wall_spot_ok(along, gx, gz) then table.insert(spots, { along = along, gx = gx, gz = gz }) end
                    end
                end
            end
            -- one path solve per frame: a solve takes ~43 ms in game, 4 per frame dropped the game to ~6 fps while planning (measured 2026-12-14)
            local chosen, first, last = Funnel.plan(m, spots, left, function() task.wait() end)
            log("funnel", #spots, "spots, entries", first.entries, "->", last.entries, "path", math.floor(first.length), "->", math.floor(last.length), "walls", #chosen, "of", left)
            for _, w in chosen do
                if not alive() then break end
                -- the live map right before each wall (other players' walls included): never cut a door off from the base
                local live = Funnel.map({ _cover = a:GetAttribute("_cover"), _walls = a:GetAttribute("_walls"), _open_doors = a:GetAttribute("_open_doors"), base = { base.X, base.Z } })
                Funnel.add(live, Funnel.wallRect(live, w.along, w.gx, w.gz), 1)
                if Funnel.evaluate(live).unreachable > 0 then log("funnel wall", w.along, w.gx, w.gz, "skipped: would close the last way in") continue end
                local okp, placed, l2 = pcall(Game.invoke, "request_place_arena_wall", w.along, w.gx, w.gz)
                log("funnel wall", w.along, w.gx, w.gz, okp and (tostring(placed) .. " left " .. tostring(l2)) or ("ERROR " .. tostring(placed)))
                if not (okp and placed) then refused = true refusedSpots[w.along .. "," .. w.gx .. "," .. w.gz] = true end
                task.wait(0.6)
            end
        end)
        if not ok then log("ERROR funnel", err) end
        -- set also after an error, so a failing plan is not retried every 2 s; a refused wall = plan again with what is left (once per refusal)
        funnelDoors = (refused and ok) and nil or doors
        refused = false
        funnelBusy = false
    end)
end

-- True while initial defenses or funnel walls are still being placed before GameStarted (capped at 8 s so vote_start can never stall).
function Stadium.preStartBusy()
    if not Stadium.piloting() then return false end
    local data = workspace:FindFirstChild("_DATA")
    if data and ((data:FindFirstChild("GameStarted") and data.GameStarted.Value) or (data:FindFirstChild("GameFinished") and data.GameFinished.Value)) then
        return false
    end
    if os.clock() - matchLoadedAt >= 8 then return false end
    if defensesBusy or funnelBusy or hasPendingDefenses() then return true end
    local level = Game.loader().LevelData
    local a = workspace:FindFirstChild("_arena")
    if cfg.funnel and level and level._heavens_arena_mode == "survival" and a then
        local reserve = math.max(0, tonumber(cfg.wallReserve) or 0)
        if a:GetAttribute("_open_doors") ~= funnelDoors and math.max(0, wallStock() - reserve) > 0 then return true end
    end
    return false
end

-- Auto Hordes (user, 2026-12-14): the game's Yes / Ask / No switch under the health bar is two player settings, _settings.auto_skip_horde and
-- never_skip_horde, flipped with toggle_setting(name, bool) (n_de210bc98f62 _horde_auto_toggle). Before the chosen wave: Yes; from it: No or Ask.
local function hordeState()
    local st = LP:FindFirstChild("_settings")
    local yes, no = st and st:FindFirstChild("auto_skip_horde"), st and st:FindFirstChild("never_skip_horde")
    if not (yes and no) then return nil end
    return (yes.Value and "yes") or (no.Value and "no") or "ask", yes, no
end
local function setHorde(want)
    local cur, yes, no = hordeState()
    if not cur or cur == want then return end
    -- same steps as the game's buttons: turn the old one off, the new one on
    if cur == "yes" and want ~= "yes" then Game.invoke("toggle_setting", "auto_skip_horde", false) yes.Value = false end
    if cur == "no" and want ~= "no" then Game.invoke("toggle_setting", "never_skip_horde", false) no.Value = false end
    if want == "yes" then Game.invoke("toggle_setting", "auto_skip_horde", true) yes.Value = true end
    if want == "no" then Game.invoke("toggle_setting", "never_skip_horde", true) no.Value = true end
    log("auto hordes", cur, "->", want)
end
local function autoHordes()
    if (cfg.hordeWave or 0) <= 0 then return end
    local w = workspace:FindFirstChild("_wave_num")
    local wave = w and w.Value or 0
    setHorde(wave >= cfg.hordeWave and cfg.hordeThen:lower() or "yes")
end

local label
local function say(text) if label then label:SetText(text) end end

-- Floor to enter. Highest: Fight replays the best cleared floor, Climb the next uncleared one (HeavensArenaCore.read / fight_top, same as the game's window).
local function floorNow()
    if not cfg.highest then return cfg.floor end
    local pd = Game.profile()
    local data = pd and pd._heavens_arena
    local ok, core = pcall(function() return Game.loader().load_core_service(script, "HeavensArenaCore") end)
    if not (ok and core) then return nil end
    if cfg.mode == "Climb" then return (core.read(data)) end
    return math.max(1, core.fight_top(data))
end

-- The portal pad the game gave us after open_arena_portal (Climb needed request_start_game(pad); Fight / Training may teleport at once).
local function ownPad()
    local lobbies = workspace:FindFirstChild("_PORTALS") and workspace._PORTALS:FindFirstChild("Lobbies")
    for _, p in lobbies and lobbies:GetChildren() or {} do
        local owner = p:FindFirstChild("Owner")
        if owner and owner.Value == LP then return p end
    end
end

-- The main lobby is another place: the game's "Pick a Lobby" calls arena_lobby_enter(floor or nil when no lobby bracket yet, private) to teleport
-- to the Stadium lobby (n_054a5aa2164cf show_arena_lobby_picker). Survival joins need a public lobby, everything else goes private.
local function lobbyFloor()
    local pd = Game.profile()
    local data = pd and pd._heavens_arena
    local core = Game.loader().load_core_service(script, "HeavensArenaCore")
    local top = core.read(data)
    if core.cleared_top(data) or core.lobby_bracket(top) ~= 0 then return top end
    return nil
end
local function survivalJoin() return cfg.mode == "Join Survival" end

-- Join Survival: someone else's lobby from the game's Browse list (get_survival_lobbies -> { id, host, host_name, players, max, kicked }),
-- request_join_lobby(id) (n_d7cb22c3a090 _join). Joining is free; we never host, so no Host Key is spent. No open lobby for 2 minutes = a new public server.
local noneSince
local function inLobby()
    local ok, m = pcall(function() return Game.loader().load_client_service(script, "LobbyServiceClient").current_lobby_model end)
    return ok and m ~= nil and m.Parent ~= nil
end
local function joinSurvival()
    if inLobby() then noneSince = nil say("in a Survival lobby: waiting for the host to start") return end
    local ok, list = pcall(Game.invoke, "get_survival_lobbies")
    local best
    for _, l in ok and type(list) == "table" and list or {} do
        if type(l) == "table" and type(l.id) == "string" and not l.kicked and (tonumber(l.players) or 0) < (tonumber(l.max) or 4)
            and (not best or (tonumber(l.players) or 0) > (tonumber(best.players) or 0)) then best = l end
    end
    if best then
        noneSince = nil
        say(("joining %s's Survival lobby (%d/%d)"):format(tostring(best.host_name), tonumber(best.players) or 0, tonumber(best.max) or 4))
        local ok2, res = pcall(Game.invoke, "request_join_lobby", best.id)
        log("survival join", best.host_name, best.id, ok2, res)
        return
    end
    noneSince = noneSince or os.clock()
    if os.clock() - noneSince < 120 then say("no open Survival lobby yet, looking again") return end
    noneSince = nil
    say("no Survival lobby here: moving to another server")
    local ok3, err = pcall(Game.invoke, "arena_lobby_switch", lobbyFloor() or 1, false)
    log("survival: no lobby for 2 min, arena_lobby_switch", ok3, err)
end

-- Group Survival (user, 2026-12-14): the same players ticked on every account; host order is A-Z by username. Seen live with 3 accounts: a game party (party_invite)
-- goes along into arena_lobby_enter(1, true) (the lowest lobby, private, only the party) and onto the host's Survival pad (open_arena_portal) at once.
-- One host at a time without talking to each other: the host is the party owner (see groupStep). Back in the lobby
-- the group regroups: everyone goes to the main lobby and the others teleport to the first online name's server (Players:GetFriendsOnline, a public
-- server). A member gone from a match makes the rest leave (loop below groupStep).
local Players = game:GetService("Players")
local function groupNames()
    local t = {}
    for tok in tostring(cfg.group):gmatch("[^,;%s]+") do table.insert(t, tok:lower()) end
    table.sort(t) -- A-Z: every account gets the same host order without typing it in the same order
    return t
end
local function playerNamed(n)
    -- usernames only: display names are not unique, a stranger could take one and be invited or accepted
    for _, p in Players:GetPlayers() do if p.Name:lower() == n then return p end end
end
local groupSince, leftAt, startWait, joinTry, partySince = nil, 0, nil, 0, nil
local function hostKeys()
    local pd = Game.profile()
    local core = Game.loader().load_core_service(script, "HeavensArenaCore")
    return pd and core.survival_keys_left(pd._heavens_arena, workspace:GetServerTimeNow()) or 0
end
local function groupPad(set)
    local f = workspace:FindFirstChild("_PORTALS") and workspace._PORTALS:FindFirstChild("Lobbies")
    for _, pad in f and f:GetChildren() or {} do
        local owner = pad:FindFirstChild("Owner")
        if owner and owner.Value and set[owner.Value] then return pad, owner.Value end
    end
end
local function onPad(pad)
    local m = {}
    local f = pad:FindFirstChild("Players")
    for _, v in f and f:GetChildren() or {} do if v:IsA("ObjectValue") and v.Value then m[v.Value] = true end end
    return m
end
-- the first listed name that is in this game (Roblox friends online, or here): the one the others regroup with
local function friendsOnline() -- lowercased username -> Roblox friends-online entry (PlaceId, GameId = server)
    local ok, list = pcall(function() return LP:GetFriendsOnline(200) end)
    local t = {}
    for _, f in ok and list or {} do if f.UserName then t[tostring(f.UserName):lower()] = f end end
    return t
end
local function regroupWith(names, online)
    for _, n in names do
        if n == LP.Name:lower() then return nil end
        local f = online[n]
        if f and f.PlaceId and f.GameId then return f end
    end
end
local function groupStep()
    local names = groupNames()
    local here, set, me, absent = {}, {}, nil, {}
    for _, n in names do
        local p = playerNamed(n)
        if p then table.insert(here, p) set[p] = true if p == LP then me = #here end else table.insert(absent, n) end
    end
    if #names < 2 then say("Group Survival: type the group's names") return end
    if not me then say("Group Survival: your name is not in the group list") return end
    groupSince = groupSince or os.clock()
    local waited = os.clock() - groupSince
    local others = {}
    for _, p in here do if p ~= LP then table.insert(others, p) end end
    local arena = Game.loader().IsArenaLobby
    -- The host is the PARTY OWNER, the one who invited everyone (user, 2026-12-15: a host cannot be changed while still in a party; only the owner's
    -- lobby pulls the party). A host with no Host Keys leaves the party; the party passes on or ends, and the first one with keys (15 s apart in name
    -- order) forms a new one. Everyone else only accepts the invites of group members.
    local keys = hostKeys()
    local iOwn, follower = false, false
    if Hub.Party and #others > 0 then
        local ownerId = Hub.Party.owner()
        local ownerIn = false
        if ownerId then for _, p in here do if p.UserId == ownerId then ownerIn = true end end end
        iOwn = ownerId == LP.UserId
        if iOwn and keys <= 0 then
            say("no Host Keys: stepping down as host")
            if os.clock() - leftAt > 10 then leftAt = os.clock() log("group: out of Host Keys, party_leave", pcall(Game.invoke, "party_leave")) end
            return
        end
        if ownerId and not ownerIn then
            say("leaving a party of someone outside the group")
            log("group: party of a stranger, party_leave", pcall(Game.invoke, "party_leave"))
            return
        end
        if not ownerId then
            partySince = partySince or os.clock()
            Hub.Party.accept(others)
            if keys > 0 and os.clock() - partySince >= 15 * (me - 1) then
                say("forming the party")
                Hub.Party.invite(others)
            else
                say("waiting for a host with Host Keys to form the party")
            end
            return
        end
        partySince = nil
        if iOwn then Hub.Party.invite(others) else Hub.Party.accept(others) follower = true end
    end
    -- regroup: someone is missing. Right after a regroup leave (cfg.regroupAt) no waiting; while a missing one is online the group waits up to
    -- 10 min for them, an offline one 90 s (then the ones here go without them).
    local online = #absent > 0 and friendsOnline() or {}
    local anyOnline = false
    for _, n in absent do if online[n] then anyOnline = true end end
    if #absent > 0 and waited < (anyOnline and 600 or 90) then
        local hold = (os.time() - (cfg.regroupAt or 0) < 600) and 0 or 60
        if waited < hold then say(("waiting for %s (%d s)"):format(table.concat(absent, ", "), math.floor(hold - waited))) return end
        -- the arena leave once per 15 min: a member that stays away must not send the group round in circles (seen 2026-12-15: leave / enter every 3 min)
        if arena and os.time() - (cfg.regroupLeftAt or 0) > 900 then
            if os.clock() - leftAt > 30 then
                leftAt = os.clock()
                cfg.regroupLeftAt = os.time()
                Core.save_config()
                say("not everyone is here: going to the main lobby to regroup")
                log("group: regroup, arena_lobby_leave", pcall(Game.invoke, "arena_lobby_leave", "hub"))
            end
            return
        end
        local f = not arena and regroupWith(names, online)
        if f and f.PlaceId == game.PlaceId and f.GameId ~= game.JobId and os.clock() - leftAt > 30 then
            leftAt = os.clock()
            say("joining " .. f.UserName .. "'s server")
            Core.save_config()
            log("group: teleport to", f.UserName, pcall(function() game:GetService("TeleportService"):TeleportToPlaceInstance(f.PlaceId, f.GameId, LP) end))
            return
        end
        if not arena then
            say(("waiting for %s to regroup (%d s)"):format(table.concat(absent, ", "), math.floor((anyOnline and 600 or 90) - waited)))
            return
        end
        -- in the arena after a regroup: go on with the ones here
    end
    -- the party is not complete yet: give the invites a moment
    if Hub.Party and #others > 0 then
        local pid, whole = Hub.Party.id(LP), true
        for _, p in others do if not pid or Hub.Party.id(p) ~= pid then whole = false end end
        if not whole and waited < 60 then say("forming the party") return end
    end
    if not arena then
        -- the party owner takes the party to the lowest Stadium lobby (private: only the party)
        if not follower then
            say("taking the group to the Stadium lobby")
            log("group: arena_lobby_enter", pcall(Game.invoke, "arena_lobby_enter", 1, true))
        else
            say("waiting for the host to take the group to the Stadium")
        end
        return
    end
    local pad, owner = groupPad(set)
    if pad and owner == LP then
        local m, all = onPad(pad), true
        for _, p in here do if not m[p] then all = false end end
        startWait = startWait or os.clock()
        if all or os.clock() - startWait > 45 then
            say("starting Survival with " .. #here .. " players")
            cfg.lastHosted = os.time()
            Core.save_config()
            log("group: start", #here, "players", pcall(Game.invoke, "request_start_game", pad.Name))
        else
            say("hosting: waiting for the group on the pad")
        end
        return
    end
    startWait = nil
    if pad then
        -- someone else hosts; the party pulls us onto the pad, a direct join if not
        if not onPad(pad)[LP] and os.clock() - joinTry > 10 then
            joinTry = os.clock()
            local ok, list = pcall(Game.invoke, "get_survival_lobbies")
            for _, l in ok and type(list) == "table" and list or {} do
                if type(l) == "table" and (l.host == owner.UserId or tostring(l.host_name) == owner.Name) then
                    log("group: join the lobby of", owner.Name, pcall(Game.invoke, "request_join_lobby", l.id))
                end
            end
        end
        say("on " .. owner.Name .. "'s Survival lobby")
        return
    end
    if follower then say("waiting for the host to open Survival") return end
    if keys <= 0 then say("no Host Keys") return end
    say(("hosting Survival for the group (%d Host Keys left)"):format(keys))
    log("group: open survival", keys, "keys", pcall(Game.invoke, "open_arena_portal", { difficulty = "Hard", mode = "survival" }))
end
function Stadium.group() return cfg.mode == "Group Survival" end
-- my place in host order among the group members in this server (1 = first); 1 outside Group Survival
function Stadium.groupTurn()
    if not Stadium.group() then return 1 end
    local i = 0
    for _, n in groupNames() do
        if playerNamed(n) then i += 1 end
        if n == LP.Name:lower() then return math.max(i, 1) end
    end
    return 1
end

-- In a Group Survival match (user, 2026-12-14: "if one of us disconnect, then we all leave"): a group member who was in this match and has been gone
-- for 60 s makes everyone leave for the lobby, where groupStep regroups them without waiting (cfg.regroupAt).
task.spawn(function()
    local seen, goneSince, leaving = {}, {}, 0
    while alive() do
        task.wait(5)
        if Stadium.group() and cfg.on and inArena() then
            for _, n in groupNames() do
                if playerNamed(n) then
                    seen[n], goneSince[n] = true, nil
                elseif seen[n] then
                    goneSince[n] = goneSince[n] or os.clock()
                    if os.clock() - goneSince[n] > 60 and os.clock() - leaving > 30 then
                        leaving = os.clock()
                        cfg.regroupAt = os.time()
                        Core.save_config()
                        say(n .. " left the match: everyone back to the lobby to regroup")
                        log("group:", n, "gone 60 s, teleport_back_to_lobby", pcall(Game.invoke, "teleport_back_to_lobby"))
                    end
                end
            end
        end
    end
end)

local busyUntil = 0
local function enter()
    if Stadium.group() then return groupStep() end
    if not Game.loader().IsArenaLobby then
        say("going to the Stadium lobby")
        local ok, err = pcall(Game.invoke, "arena_lobby_enter", lobbyFloor(), not survivalJoin())
        log("arena_lobby_enter", ok, err)
        return
    end
    if survivalJoin() then return joinSurvival() end
    local args
    if cfg.mode == "Host Survival" then
        -- Solo Survival (user, 2026-12-14): the game's "Host Lobby (1 Key)", then start at once; the key is spent on start.
        local pd = Game.profile()
        local core = Game.loader().load_core_service(script, "HeavensArenaCore")
        local keys = pd and core.survival_keys_left(pd._heavens_arena, workspace:GetServerTimeNow()) or 0
        if keys <= 0 then say("no Host Keys left") return end
        say(("hosting Survival (%d Host Keys left)"):format(keys))
        args = { difficulty = "Hard", mode = "survival" }
    else
        local floor = floorNow()
        if not floor then say("waiting for the profile") return end
        say(("entering %s floor %d"):format(cfg.mode, floor))
        args = { difficulty = "Hard", floor = floor, mode = cfg.mode:lower() }
    end
    local ok, err = pcall(Game.invoke, "open_arena_portal", args)
    if not ok then log("ERROR open_arena_portal", err) say("could not open: " .. tostring(err)) return end
    task.wait(1.5)
    local pad = ownPad()
    if pad then
        local ok2, err2 = pcall(Game.invoke, "request_start_game", pad.Name)
        if not ok2 then log("ERROR request_start_game", err2) end
    end
end

-- Survival boosts saved during the run (keep_arena_boosts) are offered in the Stadium lobby ("Survival Boosts!", n_b6f7fdf52e02 offer_saved):
-- get_arena_saved_boost -> { pay, cap, waves, candies }; Use = claim_arena_saved_boosts(buckets, teacups) up to cap, Don't Use = (0, 0). Answered
-- from Use Boosts before the next entry, once per lobby visit, and the game's window is closed.
local savedDone = false
local function settleSavedBoosts()
    if savedDone then return end
    savedDone = true
    local ok, r = pcall(Game.invoke, "get_arena_saved_boost")
    if not (ok and type(r) == "table" and tonumber(r.pay) and r.pay > 0 and tonumber(r.cap) and r.cap >= 1) then return end
    local b, t = 0, 0
    if cfg.boosts then
        local s = defenseSession()
        local inv = s and s.inventory
        if inv then
            b = math.min(math.floor(r.cap), inv:get_number_of_owned_item("arena_candy_bucket") or 0)
            t = math.min(math.floor(r.cap), inv:get_number_of_owned_item("arena_fortune_teacup") or 0)
        end
    end
    local ok2, res = pcall(Game.invoke, "claim_arena_saved_boosts", b, t)
    log("saved survival boosts", b, t, ok2 and (type(res) == "table" and ("used " .. tostring(res.used) .. " teacups " .. tostring(res.teacups) .. " candies " .. tostring(res.candies)) or tostring(res)) or ("ERROR " .. tostring(res)))
    local w = LP.PlayerGui:FindFirstChild("ArenaBoostWindow", true)
    if w and w:IsA("GuiObject") then w.Visible = false end
end
Stadium.settleSavedBoosts = settleSavedBoosts

-- Entering is a mode of the Joiner tab (user, 2026-12-14): src/joiner.lua calls this in its priority order, after loading the Stadium team.
-- true = the Stadium has the lobby (entering, or a join in flight), so the modes below it wait; false = off or the Halloween challenge goes first.
function Stadium.join()
    if Hub.mode ~= "lobby" or not cfg.on then return false end
    if Hub.Halloween and Hub.Halloween.wantsChallenge and Hub.Halloween.wantsChallenge() then return false end
    if Game.loader().IsArenaLobby then
        local ok, err = pcall(settleSavedBoosts)
        if not ok then log("ERROR saved boosts", err) end
    end
    if cfg.heal then
        local okh, healed = pcall(autoHeal)
        if okh and healed then
            say("healing with Texture Gum before entering")
            return true
        end
    end
    if os.clock() > busyUntil then
        busyUntil = os.clock() + (Stadium.group() and 2 or survivalJoin() and Game.loader().IsArenaLobby and 10 or 25) -- a teleport takes a few seconds; a refused call is retried after this
        local ok, err = pcall(enter)
        if not ok then log("ERROR enter", err) end
    end
    return true
end

task.spawn(function()
    while alive() do
        task.wait(2)
        if Hub.mode == "lobby" and cfg.on then
            -- the label only: src/joiner.lua does the entering
        elseif cfg.on and inArena() and Stadium.knockedOut() then
            say("base fell (knocked out): waiting for match to end")
        elseif Stadium.piloting() then
            say("in a Stadium match: Auto Play is on")
        elseif cfg.on and Hub.mode == "match" then
            say("not in the Stadium: nothing to do here")
        elseif not cfg.on then
            say("off")
        end
    end
end)

-- Starts the Auto Play loop when a Stadium match begins with its own switch off (the loop checks Stadium.piloting() while it runs).
task.spawn(function()
    while alive() do
        task.wait(2)
        if Stadium.piloting() and Hub.AutoPlay and Hub.AutoPlay.ensureRunning then pcall(Hub.AutoPlay.ensureRunning) end
    end
end)

local T = Hub.UI and Hub.UI.Tabs and Hub.UI.Tabs.Stadium
if T then
    local function set(key) return function(v) cfg[key] = v Core.save_config() end end
    -- Organized (user, 2026-12-14): what to play, then match helpers, then Survival walls; settings that do not apply to the mode are hidden.
    local g = T:AddLeftGroupbox("Stadium Auto Play", "castle")
    local highest, floor, gd, hordeThen, buyMax
    local function showMode()
        local surv = tostring(cfg.mode):find("Survival") ~= nil
        if highest then highest:SetVisible(not surv) end
        if floor then floor:SetVisible(not surv) end
        if gd then gd:SetVisible(cfg.mode == "Group Survival") end
    end
    g:AddToggle("StadiumOn", { Text = "Auto Play", Tooltip = "In the lobby it enters the mode below. In a Stadium match it places and upgrades your units around the enemy paths, starts the match, skips waves and replays. Only works in Heaven's Stadium.", Default = cfg.on, Callback = set("on") })
    g:AddDropdown("StadiumMode", { Text = "Mode", Tooltip = "Fight replays a floor you cleared and loses no HP. Climb plays your next floor: a win moves you up, a loss costs HP and a floor. Host Survival starts a Survival run alone (1 Host Key each). Join Survival joins other players' Survival lobbies (free, never spends a Host Key). Group Survival plays Survival with the Group names below, one host at a time.", Values = { "Fight", "Climb", "Host Survival", "Join Survival", "Group Survival" }, Default = cfg.mode, Callback = function(v) set("mode")(v) showMode() end })
    highest = g:AddToggle("StadiumHighest", { Text = "Highest Floor", Tooltip = "Fight: your best cleared floor. Climb: your next floor. Off uses the floor below.", Default = cfg.highest, Callback = set("highest") })
    floor = g:AddSlider("StadiumFloor", { Text = "Floor", Default = cfg.floor, Min = 1, Max = 200, Rounding = 0, Callback = set("floor") })
    -- players in this server plus the ones already picked (a friend may be loading in)
    local function groupValues()
        local t, seen = {}, {}
        for _, p in Players:GetPlayers() do seen[p.Name] = true table.insert(t, p.Name) end
        for tok in tostring(cfg.group):gmatch("[^,;%s]+") do if not seen[tok] then seen[tok] = true table.insert(t, tok) end end
        table.sort(t, function(a, b) return a:lower() < b:lower() end)
        return t
    end
    local picked = {}
    for tok in tostring(cfg.group):gmatch("[^,;%s]+") do table.insert(picked, tok) end
    gd = g:AddDropdown("StadiumGroup", { Text = "Group", Tooltip = "Group Survival: tick the players to play with, yourself too. Everyone ticks the same players. The first one A-Z with Host Keys hosts.", Values = groupValues(), Multi = true, Default = picked, Callback = function(v)
        local t = {}
        for n, on in v do if on then table.insert(t, n) end end
        table.sort(t, function(a, b) return a:lower() < b:lower() end)
        cfg.group = table.concat(t, ", ")
        Core.save_config()
    end })
    local function refresh() task.defer(function() if alive() then pcall(function() gd:SetValues(groupValues()) end) end end) end
    Players.PlayerAdded:Connect(refresh)
    Players.PlayerRemoving:Connect(refresh)
    g:AddToggle("StadiumPlan", { Text = "Show Plan", Tooltip = "Draws where Auto Play would put your units around the enemy paths. Places nothing.", Default = false, Callback = function(v)
        planOn = v
        if Hub.AutoPlay and Hub.AutoPlay.showPlan then pcall(Hub.AutoPlay.showPlan, v) end
    end })
    label = g:AddLabel("off", true)
    showMode()

    local m = T:AddLeftGroupbox("In the Match", "swords")
    m:AddToggle("StadiumDefenses", { Text = "Auto Place Defenses", Tooltip = "Places your Defenses: mines and the Crusader Decoy on the enemy path at each entry, cannons a little behind them facing the enemies.", Default = cfg.defenses, Callback = set("defenses") })
    m:AddToggle("StadiumCharm", { Text = "Auto Use Active Charm", Tooltip = "Automatically casts equipped active charms (e.g. Clockwork Round) when off cooldown during a Stadium match.", Default = cfg.charm, Callback = set("charm") })
    m:AddToggle("StadiumHeal", { Text = "Auto Heal (Texture Gum)", Tooltip = "Uses Texture Gum automatically in the lobby (before entering) or before Wave 1 / after a match when your Stadium HP is below max.", Default = cfg.heal, Callback = set("heal") })
    m:AddToggle("StadiumMoves", { Text = "Use Moves", Tooltip = "Moves a unit that reaches much less of the enemy path than it would at the busiest entry (after walls or new doors change the paths).", Default = cfg.moves, Callback = set("moves") })
    m:AddToggle("StadiumBoosts", { Text = "Use Boosts", Tooltip = "At the results screen: on uses your Candy Buckets and Fortune Teacups (up to the game's limit each), off picks Don't Use. One of the two has to be picked before the next floor.", Default = cfg.boosts, Callback = set("boosts") })
    m:AddSlider("StadiumHordeWave", { Text = "Stop Auto Hordes at Wave", Tooltip = "0 = leave the game's Auto Hordes alone. Otherwise Auto Hordes is Yes before this wave and switches to the choice below from it (every run starts on Yes again).", Default = cfg.hordeWave, Min = 0, Max = 100, Rounding = 0, Callback = function(v) set("hordeWave")(v) if hordeThen then hordeThen:SetVisible(v > 0) end end })
    hordeThen = m:AddDropdown("StadiumHordeThen", { Text = "Then Auto Hordes", Values = { "No", "Ask" }, Default = cfg.hordeThen, Callback = set("hordeThen") })
    hordeThen:SetVisible((cfg.hordeWave or 0) > 0)

    local w = T:AddLeftGroupbox("Survival Walls", "brick-wall")
    w:AddToggle("StadiumFunnel", { Text = "Auto Walls (Funnel)", Tooltip = "Survival only: places your walls so the enemies come into the base through as few gaps as possible, on longer paths, and your units group at that gap. Planned again when new doors open.", Default = cfg.funnel, Callback = set("funnel") })
    w:AddToggle("StadiumWalls", { Text = "Replace Broken Walls", Tooltip = "Survival only: puts a wall back where one was destroyed, while you have walls left.", Default = cfg.walls, Callback = set("walls") })
    w:AddToggle("StadiumRepairWalls", { Text = "Repair Damaged Walls", Tooltip = "Survival only: repairs damaged walls (0 < HP < max) before they break.", Default = cfg.repairWalls, Callback = set("repairWalls") })
    w:AddSlider("StadiumWallReserve", { Text = "Reserve Walls for Repairs", Tooltip = "Keeps this many free walls in reserve when Auto Walls (Funnel) plans, so you have walls left for repairs or replacements.", Default = cfg.wallReserve, Min = 0, Max = 4, Rounding = 0, Callback = set("wallReserve") })
    w:AddToggle("StadiumBuyWalls", { Text = "Buy Walls to Replace", Tooltip = "When your free walls are used up, Replace Broken Walls buys the next wall with match money (the game's price: 2,500, then 1.5 times more each).", Default = cfg.buyWalls, Callback = function(v) set("buyWalls")(v) if buyMax then buyMax:SetVisible(v) end end })
    buyMax = w:AddSlider("StadiumBuyMax", { Text = "Max Wall Price", Tooltip = "No wall is bought above this price.", Default = cfg.buyMax, Min = 2500, Max = 100000, Rounding = 0, Callback = set("buyMax") })
    buyMax:SetVisible(cfg.buyWalls)

    -- Own copy of Auto Play's unit settings (cfg.unit_stadium in the Auto Play config): used only in Stadium matches, the Auto Play tab keeps its own.
    local AP = Hub.AutoPlay
    local box = T:AddRightGroupbox("Auto Play Settings", "bot")
    box:AddToggle("StadiumUpgrade", { Text = "Enable Auto Upgrade", Tooltip = "Upgrades the placed units in Stadium matches.", Default = cfg.upgrade, Callback = set("upgrade") })
    box:AddDropdown("StadiumMethod", { Text = "Upgrade Method", Tooltip = "Same choices as the Auto Play tab. Customize order follows the Upgrade Order list.", Values = AP and AP.METHODS or { cfg.method }, Default = cfg.method, Callback = function(v)
        cfg.method = v
        if AP and v ~= AP.METHODS[4] then cfg.method_script = v end -- what Script in the Upgrade Order list returns to
        Core.save_config()
        if AP and AP.refreshLists then AP.refreshLists() end
    end })
    box:AddSlider("StadiumRing", { Text = "Distance From Base", Tooltip = "0 = right alongside the base circle. Otherwise how many studs from the base the unit groups stand, on the enemy paths. Farm units stand on the side away from the paths.", Default = cfg.ring, Min = 0, Max = 60, Rounding = 0, Callback = set("ring") })
    local sel, loading, sliders = 1, false, {}
    local function entry(create)
        local id = AP and AP.slotUnit(sel)
        if not id then return nil end
        local st = AP.stadiumUnits()
        if create then st[id] = st[id] or {} end
        return st[id], st, id
    end
    local FIELDS = {
        { "limit", "Place Cap", -1, 10, "Copies to place. 0 = as many as allowed, -1 = leave this unit out." },
        { "ulimit", "Upgrade Cap", -2, 12, "Level to stop at. 0 = maximum, -1 = after the other units, -2 = never." },
        { "wave", "Place on Wave", 0, 60, "Wave the unit starts being placed. 0 = from the start." },
        { "uwave", "Upgrade on Wave", 0, 60, "Wave the unit starts being upgraded. 0 = from the start." },
    }
    local function value(f)
        local e = entry()
        local v = e and e[f[1]]
        if v ~= nil then return v end
        return 0
    end
    local function refresh()
        loading = true
        for _, f in FIELDS do if sliders[f[1]] then sliders[f[1]]:SetValue(value(f)) end end
        loading = false
    end
    -- Same layout as the Auto Play tab: the hotbar portrait strip, then Caps / Waves tabs for the clicked unit, then the Place / Upgrade Order lists.
    local units = T:AddRightGroupbox("Units", "users")
    if AP and AP.addStrip then AP.addStrip(units, "StadiumUnitStrip", function(i) sel = i refresh() end) end
    local function perUnit(tab, name)
        local f
        for _, x in FIELDS do if x[1] == name then f = x end end
        sliders[name] = tab:AddSlider("Stadium_" .. name, { Text = f[2], Tooltip = f[5], Default = 0, Min = f[3], Max = f[4], Rounding = 0, Callback = function(v)
            if loading then return end
            local e, st, id = entry(true)
            if not e then return end
            if v == 0 then e[name] = nil else e[name] = v end
            if next(e) == nil then st[id] = nil end
            Core.save_config()
            if AP.refreshLists then AP.refreshLists() end -- Use / Skip in the order lists follows the caps
        end })
    end
    local per = T:AddRightTabbox()
    local t1 = per:AddTab("Caps")
    t1:AddLabel("Place Cap: copies to place. 0 = as many as allowed, -1 = leave this unit out.", true)
    perUnit(t1, "limit")
    t1:AddLabel("Upgrade Cap: level to stop at. 0 = maximum, -1 = after the other units, -2 = never.", true)
    perUnit(t1, "ulimit")
    local t2 = per:AddTab("Waves")
    t2:AddLabel("Wave a unit starts being placed or upgraded. 0 = from the start.", true)
    perUnit(t2, "wave")
    perUnit(t2, "uwave")
    -- Place / Upgrade Order: the same lists as the Auto Play tab (src/autoplay.lua buildList), on the Stadium's own unit settings.
    if AP and AP.addOrderList then
        local SV = AP.stadiumView
        local function sync() pcall(refresh) end
        AP.addOrderList(T:AddRightGroupbox("Place Order", "list-ordered"), "Stadium_order_list", {
            field = "order", V = SV, hint = "Script = hotbar order. Custom = your order, kept per unit; the first unit takes the first entry. Skip leaves the unit out.",
            isCustom = function() return cfg.place_custom end,
            setCustom = function(v) cfg.place_custom = v Core.save_config() end,
            skipped = function(slot) return SV.limit[slot] == -1 end,
            toggle = function(slot) SV.limit[slot] = SV.limit[slot] == -1 and 0 or -1 Core.save_config() sync() end,
        })
        AP.addOrderList(T:AddRightGroupbox("Upgrade Order", "arrow-up-narrow-wide"), "Stadium_uorder_list", {
            field = "uorder", V = SV, hint = "Script = the Upgrade Method decides. Custom = your order, kept per unit. Skip never upgrades the unit.",
            extra = function(b)
                b:AddToggle("StadiumUpgradeOne", { Text = "One at a time", Default = cfg.upgrade_one, Callback = set("upgrade_one"),
                    Tooltip = "Custom order only. On: the first unit in the list is upgraded first and the hub waits for the money. Off: buys the first affordable unit in your order." })
            end,
            isCustom = function() return cfg.method == AP.METHODS[4] end,
            setCustom = function(v)
                local m = v and AP.METHODS[4] or (cfg.method_script ~= AP.METHODS[4] and cfg.method_script or AP.METHODS[1])
                Hub.UI.Library.Options.StadiumMethod:SetValue(m) -- the dropdown writes cfg.method and refreshes the lists
            end,
            skipped = function(slot) return SV.ulimit[slot] == -2 end,
            toggle = function(slot) SV.ulimit[slot] = SV.ulimit[slot] == -2 and 0 or -2 Core.save_config() sync() end,
        })
        AP.refreshLists()
    end
    task.spawn(function() -- refresh only when the team changes, so a slider being dragged is not reset
        local last
        while alive() do
            local id = AP and AP.slotUnit(sel)
            if id ~= last then last = id pcall(refresh) end
            task.wait(3)
        end
    end)
end

task.spawn(function()
    while alive() do
        task.wait(2)
        local data = workspace:FindFirstChild("_DATA")
        local started = data and data.GameStarted.Value
        local finished = data and data.GameFinished.Value
        local active = Stadium.piloting() and not finished
        local playing = active and started
        if cfg.heal and cfg.on and inArena() and (not started or finished) then
            local ok, err = pcall(autoHeal)
            if not ok then log("ERROR heal", err) end
        end
        if cfg.defenses and active then
            local ok, err = xpcall(placeDefenses, debug.traceback)
            if not ok then log("ERROR defenses", err) end
        end
        if cfg.charm and playing then
            local ok, err = xpcall(useActiveCharms, debug.traceback)
            if not ok then log("ERROR charm", err) end
        end
        local level = Game.loader().LevelData
        local survival = level and level._heavens_arena_mode == "survival"
        -- Before a run starts (also a replay "restarted in place"): forget the last run's walls, or Replace Broken Walls rebuilds them (seen live
        -- 2026-12-14: an old funnel wall took the new run's last free wall).
        if not started and wasStarted then wallSpots, wallNext, wallsOut, funnelDoors, refusedSpots, matchLoadedAt = {}, {}, false, nil, {}, os.clock() end
        wasStarted = started
        if active then
            local ok, err = pcall(autoHordes)
            if not ok then log("ERROR auto hordes", err) end
        end
        if cfg.funnel and survival and active then
            local ok, err = xpcall(autoWalls, debug.traceback)
            if not ok then log("ERROR funnel", err) end
        end
        if (cfg.walls or cfg.repairWalls) and playing and survival and not funnelBusy then
            local ok, err = xpcall(replaceWalls, debug.traceback)
            if not ok then log("ERROR walls", err) end
        end
        if cfg.moves and playing and Hub.AutoPlay and Hub.AutoPlay.arenaMove then
            local ok, err = xpcall(Hub.AutoPlay.arenaMove, debug.traceback)
            if not ok then log("ERROR moves", err) end
        end
    end
end)

return Stadium
