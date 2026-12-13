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
for k, v in { on = false, mode = "Fight", highest = true, floor = 1, upgrade = true, method = "Cheapest first (farms first)", ring = 0 } do
    if cfg[k] == nil then cfg[k] = v end
end

if cfg.ring == 22 then cfg.ring = 0 end -- 22 was the first default; 0 now means right alongside the base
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

local busyUntil = 0
local function enter()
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
        if Hub.mode == "lobby" and cfg.on and os.clock() > busyUntil then
            busyUntil = os.clock() + 25 -- a teleport takes a few seconds; a refused call is retried after this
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
    g:AddDropdown("StadiumMode", { Text = "Mode", Tooltip = "Fight replays a floor you cleared and loses no HP. Climb plays your next floor: a win moves you up, a loss costs HP and a floor.", Values = { "Fight", "Climb" }, Default = cfg.mode, Callback = set("mode") })
    g:AddToggle("StadiumHighest", { Text = "Highest Floor", Tooltip = "Fight: your best cleared floor. Climb: your next floor. Off uses the floor below.", Default = cfg.highest, Callback = set("highest") })
    g:AddSlider("StadiumFloor", { Text = "Floor", Default = cfg.floor, Min = 1, Max = 200, Rounding = 0, Callback = set("floor") })
    g:AddToggle("StadiumPlan", { Text = "Show Plan", Tooltip = "Draws where Auto Play would put your units around the enemy paths. Places nothing.", Default = false, Callback = function(v)
        planOn = v
        if Hub.AutoPlay and Hub.AutoPlay.showPlan then pcall(Hub.AutoPlay.showPlan, v) end
    end })
    label = g:AddLabel("off", true)

    -- Own copy of Auto Play's unit settings (cfg.unit_stadium in the Auto Play config): used only in Stadium matches, the Auto Play tab keeps its own.
    local AP = Hub.AutoPlay
    local box = T:AddRightGroupbox("Auto Play Settings", "bot")
    box:AddToggle("StadiumUpgrade", { Text = "Enable Auto Upgrade", Tooltip = "Upgrades the placed units in Stadium matches.", Default = cfg.upgrade, Callback = set("upgrade") })
    box:AddDropdown("StadiumMethod", { Text = "Upgrade Method", Tooltip = "Same choices as the Auto Play tab. Customize order follows the Upgrade Order numbers below.", Values = AP and AP.METHODS or { cfg.method }, Default = cfg.method, Callback = set("method") })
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
        { "order", "Place Order", 1, 6, "Who is placed first: 1 goes first. Groups are filled in this order." },
        { "uorder", "Upgrade Order", 1, 6, "Used by the Customize order method: 1 is upgraded first." },
    }
    local function value(f)
        local e = entry()
        local v = e and e[f[1]]
        if v ~= nil then return v end
        return (f[1] == "order" or f[1] == "uorder") and sel or 0
    end
    local function refresh()
        loading = true
        for _, f in FIELDS do if sliders[f[1]] then sliders[f[1]]:SetValue(value(f)) end end
        loading = false
    end
    -- Same layout as the Auto Play tab: the hotbar portrait strip, then Caps / Waves tabs for the clicked unit (plus an Order tab: the Auto Play tab keeps its orders in lists).
    local units = T:AddRightGroupbox("Units", "users")
    if AP and AP.addStrip then AP.addStrip(units, "StadiumUnitStrip", function(i) sel = i refresh() end) end
    local function perUnit(tab, name)
        local f
        for _, x in FIELDS do if x[1] == name then f = x end end
        sliders[name] = tab:AddSlider("Stadium_" .. name, { Text = f[2], Tooltip = f[5], Default = name:find("order") and 1 or 0, Min = f[3], Max = f[4], Rounding = 0, Callback = function(v)
            if loading then return end
            local e, st, id = entry(true)
            if not e then return end
            local rank = name == "order" or name == "uorder"
            if not rank and v == 0 then e[name] = nil else e[name] = v end
            if next(e) == nil then st[id] = nil end
            Core.save_config()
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
    local t3 = per:AddTab("Order")
    t3:AddLabel("Place Order: 1 is placed first, and gets the first entry. Upgrade Order: used by the Customize order method, 1 is upgraded first.", true)
    perUnit(t3, "order")
    perUnit(t3, "uorder")
    task.spawn(function() -- refresh only when the team changes, so a slider being dragged is not reset
        local last
        while alive() do
            local id = AP and AP.slotUnit(sel)
            if id ~= last then last = id pcall(refresh) end
            task.wait(3)
        end
    end)
end

return Stadium
