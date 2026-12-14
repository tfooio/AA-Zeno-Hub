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
for k, v in { on = false, mode = "Climb", highest = true, floor = 1, upgrade = true, method = "Cheapest first (farms first)", ring = 0, defenses = true, upgrade_one = false, boosts = false, walls = true, moves = true } do
    if cfg[k] == nil then cfg[k] = v end
end

if cfg.ring == 22 then cfg.ring = 0 end
-- Place Order list: Script = hotbar order, Custom = the list's order (same as the Auto Play tab). Anyone who set an order with the old sliders starts on Custom.
if cfg.place_custom == nil then
    cfg.place_custom = false
    for _, u in (Core.config.autoplay and Core.config.autoplay.unit_stadium) or {} do if u.order then cfg.place_custom = true end end
end -- 22 was the first default; 0 now means right alongside the base
local Stadium = {}
function Stadium.cfg() return cfg end -- read by src/autoplay.lua
local function alive() return env.ZenoHub == Hub end
local function log(...) Core.log("stadium", ...) end
local function inArena() return Hub.mode == "match" and workspace:FindFirstChild("_arena") ~= nil end

-- True while the switch is on and we stand in a Stadium match: read by src/match.lua and src/autoplay.lua.
function Stadium.piloting() return cfg.on and inArena() end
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
local function defenseSession()
    local ok, svc = pcall(Game.loader().load_client_service, script, "GUIService")
    return ok and svc and svc.session or nil
end
local function axis(v) -- a direction rounded to the nearest of the four axes
    if math.abs(v.X) >= math.abs(v.Z) then return Vector3.new(v.X >= 0 and 1 or -1, 0, 0) end
    return Vector3.new(0, 0, v.Z >= 0 and 1 or -1)
end
local nextTry, never = {}, {}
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
    table.sort(list, function(x, y) return RANK[x.item_id] < RANK[y.item_id] end)
    for _, d in list do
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
local function replaceWalls()
    local a = workspace:FindFirstChild("_arena")
    local t = workspace:FindFirstChild("_terrain") and workspace._terrain:FindFirstChild("terrain")
    local PC = placementCore()
    if not (a and t and PC) then return end
    local y = tonumber(a:GetAttribute("_floor_y")) or 0
    local alive = {}
    for _, m in t:GetChildren() do
        local box, hp = wallKey(m), m:FindFirstChild("hp")
        if m:IsA("Model") and type(box) == "string" and m:GetAttribute("_base") and hp then
            if hp.Value > 0 then alive[box] = true end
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
    if wallsOut then return end
    for box, w in wallSpots do
        if not alive[box] and (wallNext[box] or 0) < os.clock() then
            wallNext[box] = os.clock() + 10
            -- the game's own check first (a map wall trimmed against cover cannot be rebuilt full length: "along_cover")
            local can = PC.arena_wall_spot_ok(w.along, w.gx, w.gz) or PC.arena_wall_repair_target(w.along, w.gx, w.gz) ~= nil
            if not can then continue end
            local ok, placed, left = pcall(Game.invoke, "request_place_arena_wall", w.along, w.gx, w.gz)
            log("wall", w.along, w.gx, w.gz, ok and (tostring(placed) .. " left " .. tostring(left)) or ("ERROR " .. tostring(placed)))
            if ok and type(left) == "number" and left <= 0 then wallsOut = true log("walls: none left") return end
            task.wait(0.5)
        end
    end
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

local busyUntil = 0
local function enter()
    if not Game.loader().IsArenaLobby then
        say("going to the Stadium lobby")
        local ok, err = pcall(Game.invoke, "arena_lobby_enter", lobbyFloor(), not survivalJoin())
        log("arena_lobby_enter", ok, err)
        return
    end
    if survivalJoin() then return joinSurvival() end
    local floor = floorNow()
    if not floor then say("waiting for the profile") return end
    local mode = cfg.mode:lower()
    say(("entering %s floor %d"):format(cfg.mode, floor))
    local ok, err = pcall(Game.invoke, "open_arena_portal", { difficulty = "Hard", floor = floor, mode = mode })
    if not ok then log("ERROR open_arena_portal", err) say("could not open: " .. tostring(err)) return end
    task.wait(1.5)
    local pad = ownPad()
    if pad then
        local ok2, err2 = pcall(Game.invoke, "request_start_game", pad.Name)
        if not ok2 then log("ERROR request_start_game", err2) end
    end
end

task.spawn(function()
    while alive() do
        task.wait(2)
        if Hub.mode == "lobby" and cfg.on and os.clock() > busyUntil and not (Hub.Halloween and Hub.Halloween.wantsChallenge and Hub.Halloween.wantsChallenge()) then
            busyUntil = os.clock() + (survivalJoin() and Game.loader().IsArenaLobby and 10 or 25) -- a teleport takes a few seconds; a refused call is retried after this
            local ok, err = pcall(enter)
            if not ok then log("ERROR enter", err) end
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
    local g = T:AddLeftGroupbox("Stadium Auto Play", "castle")
    g:AddToggle("StadiumOn", { Text = "Auto Play", Tooltip = "In the lobby it enters the mode below. In a Stadium match it places and upgrades your units around the enemy paths, starts the match, skips waves and replays. Only works in Heaven's Stadium.", Default = cfg.on, Callback = set("on") })
    g:AddDropdown("StadiumMode", { Text = "Mode", Tooltip = "Fight replays a floor you cleared and loses no HP. Climb plays your next floor: a win moves you up, a loss costs HP and a floor. Join Survival joins other players' Survival lobbies (free, never spends a Host Key).", Values = { "Fight", "Climb", "Join Survival" }, Default = cfg.mode, Callback = set("mode") })
    g:AddToggle("StadiumHighest", { Text = "Highest Floor", Tooltip = "Fight: your best cleared floor. Climb: your next floor. Off uses the floor below.", Default = cfg.highest, Callback = set("highest") })
    g:AddSlider("StadiumFloor", { Text = "Floor", Default = cfg.floor, Min = 1, Max = 200, Rounding = 0, Callback = set("floor") })
    g:AddToggle("StadiumPlan", { Text = "Show Plan", Tooltip = "Draws where Auto Play would put your units around the enemy paths. Places nothing.", Default = false, Callback = function(v)
        planOn = v
        if Hub.AutoPlay and Hub.AutoPlay.showPlan then pcall(Hub.AutoPlay.showPlan, v) end
    end })
    g:AddToggle("StadiumDefenses", { Text = "Auto Place Defenses", Tooltip = "Places your Defenses: mines and the Crusader Decoy on the enemy path at each entry, cannons a little behind them facing the enemies.", Default = cfg.defenses, Callback = set("defenses") })
    g:AddToggle("StadiumWalls", { Text = "Replace Broken Walls", Tooltip = "Survival only: puts a wall back where one was destroyed, while you have walls left.", Default = cfg.walls, Callback = set("walls") })
    g:AddToggle("StadiumMoves", { Text = "Use Moves", Tooltip = "Moves a unit only when no enemy path is in its range any more (a wall or door changed the paths), to the entry with the fewest of your units.", Default = cfg.moves, Callback = set("moves") })
    g:AddToggle("StadiumBoosts", { Text = "Use Boosts", Tooltip = "At the results screen: on uses your Candy Buckets and Fortune Teacups (up to the game's limit each), off picks Don't Use. One of the two has to be picked before the next floor.", Default = cfg.boosts, Callback = set("boosts") })
    label = g:AddLabel("off", true)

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
        local started = workspace:FindFirstChild("_DATA") and workspace._DATA.GameStarted.Value
        local playing = Stadium.piloting() and started and not workspace._DATA.GameFinished.Value
        if cfg.defenses and playing then
            local ok, err = xpcall(placeDefenses, debug.traceback)
            if not ok then log("ERROR defenses", err) end
        end
        local level = Game.loader().LevelData
        if cfg.walls and playing and level and level._heavens_arena_mode == "survival" then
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
