-- Takedown Farm (Joiner tab, own box and settings): farms takedowns (up to the evolve requirement) or worthiness (400%) on each selected
-- unit in turn, on an infinite stage. docs/features/takedown-farmer.md
-- Lobby: picks the next unfinished unit, equips [unit, Bulby, Griffin (Ascension), Idol, C.E.O., buffer] (missing ones left empty), joins.
-- Match: Auto Play runs on this module's own settings (the saved Auto Play config is not read or written), the selected unit stands where its
-- max range reaches the start of the path, the rest behind it; the match is left as soon as the goal is met.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local env = getgenv()
local LP = game:GetService("Players").LocalPlayer
local TD = {}

local jcfg = Core.config.joiner or {}
Core.config.joiner = jcfg
local cfg = jcfg.takedown or {}
jcfg.takedown = cfg
-- Fixed map, no dropdown (user): Ruined City (mha) was the fastest by far in the per-map timing (2026-11-30: 7,500 takedowns in 27.8 min, the next
-- best 34.2; Walled City 44.2). Only the timing test (test_maps) moves it.
local BEST_WORLD = "mha"
local defaults = { enable = false, goal = "Takedowns", units = {}, world = BEST_WORLD }
for k, v in defaults do if cfg[k] == nil then cfg[k] = v end end
if not cfg.test_maps then cfg.world = BEST_WORLD end

local Units = Game.data("Units")
local Worlds = Game.data("Worlds")
local GOALS = { "Takedowns", "Worthiness" }
local WORTH_CAP = 400 -- stat_luck: 1% per 100 takedowns, up to 400% (the game's own hover text)
local GRIFFIN_GAP = 45 -- studs between Griffin's group and the rest (his range is 20 in data): his sacrifice (src/abilities.lua) takes everything in range
local BULBY, CEO, GRIFFIN = "bulma", "speedwagon", "femto_egg"
local BUFFER = { magic = { "leafa_evolved", "leafa" }, physical = { "erwin" } } -- user: Leafa for magic units, Erwin for physical

local function log(...) Core.log("takedown:", ...) end
local function collection()
    local col
    pcall(function() col = Game.loader().load_client_service(script, "GUIService").session.collection.collection_profile_data end)
    if not col then local pd = Game.profile() col = pd and pd.collection end
    return col
end
local function need(u) -- evolve requirement of this copy, nil when the unit has no takedown evolve
    local d = Units[u.unit_id]
    local ev = d and d.evolve and (u.shiny and d.evolve.shiny or d.evolve.normal)
    return ev and ev._takedown_requirement
end
-- Progress of one owned copy: takedowns, or worthiness in %. `extra` = takedowns this round that the profile does not hold yet.
local function value(u, extra)
    extra = extra or 0
    if cfg.goal == "Worthiness" then return math.min(WORTH_CAP, (u.stat_luck or 0) + extra / 100), WORTH_CAP end
    local v = (u.total_takedowns or 0) + extra
    -- test only (no UI): cfg.gain = farm this many takedowns from where the run started (per-map timing test, feature note)
    if cfg.gain then return v, (cfg.target and cfg.target.uuid == u.uuid and cfg.target.start or v) + cfg.gain end
    return v, need(u)
end
local function done(u, extra)
    local v, goal = value(u, extra)
    return not goal or v >= goal
end

------------------------------------------------------------------ lobby
local function stageOf(wid)
    local w = Worlds[wid]
    return w and w.infinite and w.infinite.id
end
local function ownedId(owned, ids) -- first id in the list that is owned (the evolved Idol before the base one, and so on)
    for _, id in ids do for _, u in owned do if u.unit_id == id then return id end end end
end
local function idol(owned)
    local best
    for _, u in owned do
        if tostring(u.unit_id):find("^hoshino") and (not best or #u.unit_id > #best) then best = u.unit_id end -- longer id = evolved form
    end
    return best
end

-- Next unit to farm: the selected unit ids in the order of the list, the copy closest to its goal first.
local function nextTarget(owned)
    for _, id in TD.list() do
        if cfg.units[id] then
            -- one copy per selected unit (user): once any copy has reached the goal the unit is done, the other copies are left alone
            local pick, finished = nil, false
            for uuid, u in owned do
                if u.unit_id == id then
                    if done(u) and not (cfg.target and cfg.target.uuid == uuid) then finished = true
                    elseif not done(u) and (not pick or value(u) > value(owned[pick])) then pick = uuid end
                end
            end
            if cfg.target and owned[cfg.target.uuid] and owned[cfg.target.uuid].unit_id == id and not done(owned[cfg.target.uuid]) then pick = cfg.target.uuid end
            if pick and not finished then return pick end
        end
    end
end

function TD.plan()
    local col = collection()
    if not col then return nil, "profile not loaded" end
    local owned = col.owned_units
    local uuid = nextTarget(owned)
    if not uuid then
        if cfg.enable then
            cfg.enable, cfg.target = false, nil
            Core.save_config()
            log("every selected unit reached its goal, farm stopped")
            if Hub.UI then Hub.UI.Library:Notify("Takedown Farm: every selected unit is done", 8) end
        end
        return nil, "nothing to farm"
    end
    local u = owned[uuid]
    local lv = stageOf(cfg.world)
    if not lv or not Hub.Joiner.unlocked(lv) then return nil, "infinite stage locked" end
    local kind = Units[u.unit_id]._base_damage_type == "magic" and "magic" or "physical"
    local team = { uuid, ownedId(owned, { BULBY }), ownedId(owned, { GRIFFIN }), idol(owned), ownedId(owned, { CEO }), ownedId(owned, BUFFER[kind]) }
    team.clear = true -- a unit we do not own leaves its slot empty (user)
    if not (Hub.Summer and Hub.Summer.apply(team, "takedown farm")) then return nil, "team not equipped" end
    return {
        folder = workspace._LOBBIES.Story, level = lv, diff = "Hard",
        on_join = function()
            local v, goal = value(u)
            -- startedAt / start: for the log line when the goal is met (time and amount farmed for this unit on this map)
            if not (cfg.target and cfg.target.uuid == uuid) then cfg.target = { uuid = uuid, id = u.unit_id, startedAt = os.time(), start = v } end
            cfg.target.goal = cfg.target.goal or goal
            -- base = the lobby profile now (only the lobby copy is fresh); banked = takedowns of rounds finished since (see progress)
            cfg.target.base, cfg.target.banked = v, 0
            cfg.running = lv
            log("farming", u.unit_id, cfg.goal, v, "/", goal, "on", lv)
        end,
    }
end

-- Test only: `after_team` = hotbar uuids by slot to put back once the farm is off (rubithhh's Misty team, user 2026-11-29: the pause and the
-- end of the per-map test went back to Misty with the farm team still equipped).
if Hub.mode == "lobby" then
    task.spawn(function()
        if cfg.enable or not cfg.after_team or not Hub.Summer then return end
        TD.busy = true -- the joiner holds until the team is back (user: equip first, then queue; a queue started with the farm team, live)
        for _ = 1, 40 do if Hub.Game.profile() then break end task.wait(0.5) end
        local t = { clear = true }
        for slot = 1, 6 do t[slot] = cfg.after_team[tostring(slot)] end
        local ok = pcall(Hub.Summer.apply, t, "after takedown test")
        if ok then cfg.after_team = nil Core.save_config() end
        TD.busy = false
    end)
end

------------------------------------------------------------------ match
local function level() local ok, ld = pcall(function() return Game.loader().LevelData end) return ok and ld or nil end
function TD.piloting()
    if Hub.mode ~= "match" or not (cfg.enable and cfg.target and cfg.running) then return false end
    local ld = level()
    return ld ~= nil and ld.id == cfg.running
end

-- Takedowns of the target's placed copies this round.
local function roundTakedowns()
    local n = 0
    for _, m in workspace._UNITS:GetChildren() do
        local st = m:FindFirstChild("_stats")
        local id, td = st and st:FindFirstChild("uuid"), st and st:FindFirstChild("takedown_count")
        if id and td and id.Value == cfg.target.uuid then n += td.Value end
    end
    return n
end
-- The profile copy in a match may only change at the end of a round; while it has not moved since the round began, this round's
-- takedowns are added on top. UNVERIFIED which of the two happens (the feature note says what was seen).
-- The profile copy in a match never changes, not even across seamless replays (live 2026-11-29: Flutter read 163 after four ~27 min rounds while
-- one round alone gave 164), so progress is counted here: the lobby value at join + every finished round's takedowns (banked at game_finished,
-- saved) + this round's. The lobby read on the next join resets it to the real profile.
local roundBanked = false -- this round is in `banked` already (its units still stand until the next round starts)
local function progress()
    local t = cfg.target
    local n = (t.banked or 0) + (roundBanked and 0 or roundTakedowns())
    local v = (t.base or t.start or 0) + (cfg.goal == "Worthiness" and n / 100 or n)
    if cfg.goal == "Worthiness" then v = math.min(WORTH_CAP, v) end
    return v, t.goal
end
function TD.goalMet()
    if not TD.piloting() then return false end
    local v, goal = progress()
    return goal ~= nil and v >= goal
end

-- Max range of the target: last upgrade's range x its range stat x the stage's range modifier.
local function maxRange(u)
    local d = Units[u.unit_id]
    local r = d.range or 10
    for i = #(d.upgrade or {}), 1, -1 do if d.upgrade[i].range then r = d.upgrade[i].range break end end
    local scale = 1
    pcall(function() scale = workspace._DATA.LevelModifiers.player_range_scale.Value end)
    return r * (u.trait_stats and u.trait_stats.range_stat or 1) * scale
end
local function slotId(slot)
    local col = collection()
    local uuid = col and (col.equipped_units[tostring(slot)] or col.equipped_units[slot])
    local u = uuid and col.owned_units[uuid]
    return u and u.unit_id, uuid
end
-- Griffin (Ascension) turns into his buff form (griffith_reincarnation) after 100k yen is spent on buff units (user; UNVERIFIED live, no test
-- account owns him). Until then only buff units are upgraded; afterwards everything but the buffers.
local function griffinPending()
    if Hub.Abilities and Hub.Abilities.sacrificed then return false end -- set the moment the sacrifice is cast (src/abilities.lua)
    local hasGriffin = false
    for slot = 1, 6 do if slotId(slot) == GRIFFIN then hasGriffin = true end end
    if not hasGriffin then return false end
    for _, m in workspace._UNITS:GetChildren() do
        local st = m:FindFirstChild("_stats")
        local id, p = st and st:FindFirstChild("id"), st and st:FindFirstChild("player")
        if id and p and p.Value == LP and id.Value == "griffith_reincarnation" then return false end
    end
    return true
end
local function isBuffer(id) return id == "erwin" or id == "leafa" or id == "leafa_evolved" end
local function isBuffUnit(id) local d = id and Units[id] return d and d._show_as_buff_unit or isBuffer(id) end
-- Spots: the target on the longest lane at 80% of its max range from the spawn (straight line), so it reaches the start of the path;
-- helpers and Griffin placed as below. nil until Auto Play has read the lanes.
local spotCache
local function spots()
    if spotCache then return spotCache end
    local lanes = Hub.AutoPlay and Hub.AutoPlay.lanes and Hub.AutoPlay.lanes()
    local col = collection()
    local u = col and col.owned_units[cfg.target.uuid]
    if not (lanes and lanes[1] and u) then return nil end
    local lane
    for _, l in lanes do if not lane or l.length > lane.length then lane = l end end
    local reach = maxRange(u) * 0.8
    local front
    for _, s in lane.samples do
        if (s.p - lane.first).Magnitude >= reach then front = s.p break end
    end
    front = front or lane.samples[#lane.samples].p
    -- Helpers (buffers, farms, Idol) stand inside the buffer's range of the unit, on the side farthest from the path start, so they do not
    -- take the kills (user). Buffer range = the slot-6 unit's range (15 for Erwin) x its range stat, 80% of it for the hitbox spread.
    local col6 = slotId(6)
    local brange = (col6 and Units[col6] and Units[col6].range or 15) * 0.8
    local back, far = front, -1
    for a = 0, 345, 15 do
        local p = front + Vector3.new(math.cos(math.rad(a)), 0, math.sin(math.rad(a))) * brange
        local d = (p - lane.first).Magnitude
        if d > far then back, far = p, d end
    end
    -- Griffin's sacrifice takes every unit in his range (user), so he and his Erwins stand GRIFFIN_GAP studs from everyone else, on the lane
    local griffin
    for _, s in lane.samples do
        if (s.p - front).Magnitude >= GRIFFIN_GAP and (s.p - back).Magnitude >= GRIFFIN_GAP then griffin = s.p break end
    end
    griffin = griffin or lane.samples[#lane.samples].p
    log(("spots: range %.1f, front %.0f studs from spawn"):format(reach / 0.8, (front - lane.first).Magnitude))
    spotCache = { front = { front.X, front.Y, front.Z }, back = { back.X, back.Y, back.Z }, griffin = { griffin.X, griffin.Y, griffin.Z } }
    return spotCache
end

local function mine(id)
    local out = {}
    for _, m in workspace._UNITS:GetChildren() do
        local st = m:FindFirstChild("_stats")
        local uid, p = st and st:FindFirstChild("id"), st and st:FindFirstChild("player")
        if uid and p and p.Value == LP and (not id or uid.Value == id) then table.insert(out, m) end
    end
    return out
end
local function isFarm(id) local d = id and Units[id] return d and (d.farm_amount or 0) > 0 end
local function cap(id) return id == GRIFFIN and 1 or Units[id].spawn_cap or 3 end -- Auto Play's own default is 3; Griffin has none in data (live: three went down)
local function placedAll(id) return #mine(id) >= cap(id) end
-- Order (user, 2026-11-29): Bulby, every copy of the unit, the other farms, all farms upgraded to max, then Griffin alone with the Erwins he
-- sacrifices, then the unit is upgraded and the buffers (and Idol) go down beside it. Each step waits for the one before (Auto Play: wave = hold).
local function isIdol(id) return id and tostring(id):find("^hoshino") ~= nil end
local function lvlOf(id) local l = -1 for _, m in mine(id) do l = math.max(l, m._stats.upgrade.Value) end return l end -- -1 = not placed
local function maxed(id) local d = Units[id] return lvlOf(id) >= #(d.upgrade or {}) end
local function farmsMaxed()
    for slot = 1, 6 do
        local id = slotId(slot)
        if id and (isFarm(id) or isIdol(id)) then
            if not placedAll(id) then return false end
            for _, m in mine(id) do if m._stats.upgrade.Value < m._stats.max_upgrade.Value then return false end end
        end
    end
    return true
end
-- place cap, upgrade cap, hold (Auto Play: 0 = as many / max, -2 = never; hold = do not place yet)
local function rule(slot)
    local id = slotId(slot)
    if not id then return 0, 0, false end
    local target = slotId(1)
    if slot == 1 then return 0, (farmsMaxed() and not griffinPending()) and 0 or -2, false end
    if id == BULBY then return 0, 0, false end
    if isFarm(id) then return 0, 0, not placedAll(target) end
    -- Idol (user: her and Bulby maxed as early as possible; tools/farm-order/order.py): she costs more than her discount saves early, so she goes
    -- down once Bulby is at upgrade 3 and the other farms stand, takes upgrade 1, and her last upgrades wait for Bulby's max.
    if isIdol(id) then
        local ready = lvlOf(BULBY) >= 3
        for s2 = 1, 6 do local f = slotId(s2) if f and f ~= BULBY and isFarm(f) and not placedAll(f) then ready = false end end
        return 1, maxed(BULBY) and 0 or 1, not ready
    end
    local farmsDone = farmsMaxed()
    local pending = griffinPending()
    -- once he has ascended his model is griffith_reincarnation, so a femto_egg count of 0 must not place a second one (found live)
    if id == GRIFFIN then return 1, -2, not farmsDone or not pending end
    -- While Griffin waits: 6 buffers around him, upgraded by the Sacrifice rule (src/abilities.lua) to just over 100k. After: 4 beside the unit, never upgraded.
    if isBuffer(id) then
        if pending then return 6, -2, not (farmsDone and #mine(GRIFFIN) > 0) end
        return 4, -2, not farmsDone
    end
    return 0, 0, not farmsDone or pending -- anything else: with the buffers
end

function TD.pilot(defaults_, methods)
    if not TD.piloting() then return nil end
    local o = {}
    for k, v in defaults_ do o[k] = type(v) == "table" and table.clone(v) or v end
    o.enable, o.upgrade, o.upgrade_place, o.opening, o.fuse, o.focus_farm = true, true, false, false, false, true -- no Smart Opening: rule() sets the order
    o.method = methods[1] -- cheapest first, farms first
    o.place_custom = true
    -- order[slot] = its turn: Bulby (2), the unit (1), C.E.O. (5), Griffin (3), the buffer (6), Idol (4); rule() holds each until its step
    o.order = { 2, 1, 4, 6, 3, 5 }
    o.kind, o.mid, o.mode_preset, o.learned, o.use_learned = {}, {}, {}, {}, false
    o.follow = { enable = false, units = 0, wave = 0 }
    o.slotpos = setmetatable({}, { __index = function()
        local s = spots()
        if not s then return nil end
        local t = {}
        local pending = griffinPending()
        for slot = 1, 6 do
            local id = slotId(slot)
            -- Idol: her aura is global (_global) and she never attacks, so she gets no spot and Auto Play puts her on its own path point; next to the
            -- packed groups her 5-stud hitbox found no room at all (live, Walled City: 60 of 60 cells refused at both spots)
            if not isIdol(id) then
                t[tostring(slot)] = slot == 1 and s.front or (id == GRIFFIN or pending and isBuffer(id)) and s.griffin or s.back
            end
        end
        return t
    end })
    o.limit = setmetatable({}, { __index = function(_, slot) return (rule(slot)) end })
    o.ulimit = setmetatable({}, { __index = function(_, slot) return select(2, rule(slot)) end })
    o.wave = setmetatable({}, { __index = function(_, slot) return select(3, rule(slot)) and math.huge or 0 end })
    log("Auto Play on Takedown Farm settings")
    return o
end
function TD.pilotAbility(smartOrder)
    if not TD.piloting() then return nil end
    local o = { smart = true, normal = true, smart_units = {} }
    for _, id in smartOrder do o.smart_units[id] = true end -- femto_egg included: the Sacrifice rule (src/abilities.lua) is Auto Griffin
    return o
end

-- Goal check: leave as soon as the unit is done (user: farm up to the requirement, then leave). Logged with the time it took.
local function finish()
    local v = progress()
    local t = cfg.target
    local line = ("%s %s %s: %s -> goal %s in %d s on %s"):format(os.date("%Y-%m-%d %H:%M"), t.id, cfg.goal, tostring(t.start), tostring(t.goal), os.time() - (t.startedAt or os.time()), tostring(cfg.running))
    local path = Core.paths.data .. "/takedown_runs.log"
    pcall(function() writefile(path, (isfile(path) and readfile(path) or "") .. line .. "\n") end)
    log("goal met", line, "profile now", v)
    cfg.target, cfg.running = nil, nil
    -- test only: the per-map timing test walks a list of worlds, one run each
    if cfg.test_maps then
        cfg.world = table.remove(cfg.test_maps, 1)
        if not cfg.world then
            cfg.enable, cfg.test_maps, cfg.gain, cfg.world = false, nil, nil, BEST_WORLD
            -- test only: test_then = a joiner mode to turn back on when the list is done (rubithhh goes back to Misty Village)
            if cfg.test_then and jcfg[cfg.test_then] then jcfg[cfg.test_then].enable = true end
            cfg.test_then = nil
        end
    end
    Core.save_config()
    pcall(Game.invoke, "teleport_back_to_lobby")
end
if Hub.mode == "match" then
    task.spawn(function()
        local fin = workspace:WaitForChild("_DATA"):WaitForChild("GameFinished")
        -- bank the round's takedowns when it ends (the units are still standing at game_finished)
        table.insert(Hub.connections, game.ReplicatedStorage.endpoints.server_to_client.game_finished.OnClientEvent:Connect(function()
            if not TD.piloting() or roundBanked then return end
            local n = roundTakedowns()
            roundBanked = true
            cfg.target.banked = (cfg.target.banked or 0) + n
            Core.save_config()
            log("round banked", n, "takedowns, total", progress(), "/", tostring(cfg.target.goal))
        end))
        table.insert(Hub.connections, fin.Changed:Connect(function(v) if not v then roundBanked = false end end)) -- seamless replay: a new round
        while env.ZenoHub == Hub and TD.piloting() do
            local ok, met = pcall(TD.goalMet)
            if ok and met then finish() break end
            task.wait(2)
        end
    end)
end

------------------------------------------------------------------ UI
-- Selectable units: every owned unit id with a takedown evolve (Takedowns) or any owned unit (Worthiness), by display name.
local names, byName = {}, {}
function TD.list()
    local col = collection()
    local out, seen = {}, {}
    for _, u in col and col.owned_units or {} do
        if not seen[u.unit_id] and Units[u.unit_id] then seen[u.unit_id] = true table.insert(out, u.unit_id) end
    end
    table.sort(out, function(a, b) return Units[a].name < Units[b].name end)
    return out
end

local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs then -- lobby and match: the farm runs across both
    for _ = 1, 40 do if collection() then break end task.wait(0.5) end -- the unit list needs the profile
    local box = Tabs.Joiner:AddRightGroupbox("Takedown Farm", "swords")
    box:AddLabel("Farms takedowns to each selected unit's evolve requirement, or worthiness to 400%, one unit after another.", true)
    box:AddToggle("TDEnable", { Text = "Takedown Farm", Default = cfg.enable, Callback = function(v)
        cfg.enable = v
        if not v then cfg.target, cfg.running = nil, nil end
        Core.save_config()
    end })
    box:AddDropdown("TDGoal", { Text = "Farm", Values = GOALS, Default = cfg.goal, Callback = function(v) cfg.goal = v cfg.target = nil Core.save_config() end })
    for _, id in TD.list() do
        local n = Units[id].name
        if byName[n] then n = n .. " (" .. id .. ")" end
        byName[n] = id
        table.insert(names, n)
    end
    local sel = {}
    for n, id in byName do if cfg.units[id] then sel[n] = true end end
    box:AddDropdown("TDUnits", { Text = "Units", Values = names, Multi = true, Default = sel, Searchable = true, Callback = function(v)
        cfg.units = {}
        for n, on in v do if on and byName[n] then cfg.units[byName[n]] = true end end
        Core.save_config()
    end })
    local status = box:AddLabel("", true)
    task.spawn(function()
        while env.ZenoHub == Hub do
            local col = collection()
            local lines = {}
            for _, id in TD.list() do
                if cfg.units[id] then
                    for _, u in col.owned_units do
                        if u.unit_id == id then
                            local v, goal = value(u)
                            table.insert(lines, ("%s: %s"):format(Units[id].name, goal and ("%d / %d"):format(v, goal) or "no takedown evolve"))
                        end
                    end
                end
            end
            status:SetText(#lines > 0 and table.concat(lines, "\n") or "No unit selected.")
            task.wait(5)
        end
    end)
end

return TD
