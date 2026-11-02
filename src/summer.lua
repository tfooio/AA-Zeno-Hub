-- Summer tab (docs/features/summer-update.md): a saved team per weather, equipped by itself before every Hunt, and Auto Summer Hunt.
-- The current weather is the event pad's Weather value (lobby) / LevelData._weather (match); the map comes from get_lobby_more_params.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local env = getgenv()
local LOBBY = Hub.mode == "lobby"
local PAD = "_lobbytemplate_event3"

local cfg = Core.config.summer or {}
Core.config.summer = cfg
cfg.teams = cfg.teams or {} -- teams[weather or "default"] = { [slot 1..6] = unit_id }
if cfg.enable == nil then cfg.enable = false end
cfg.edit = cfg.edit or "default"

local Summer = {}
local Units, Weather = Game.data("Units"), Game.data("Weather")
local function alive() return env.ZenoHub == Hub end
local function profile() return Game.loader().load_client_service(script, "LobbyServiceClient").session.profile_data end
local function call(name, ...) local ok, res = pcall(Game.invoke, name, ...) if not ok then Core.log("ERROR summer", name, res) end return ok and res end
local function wait(pred, sec)
    local t = os.clock()
    while os.clock() - t < sec do if pred() then return true end task.wait(0.25) end
    return false
end

local ORDER = { "clear", "rain", "underwater", "windy", "snow", "fire", "sandstorm", "mana", "downpour", "meteor_shower" }
local WEATHERS = {}
for _, id in ORDER do if Weather[id] then table.insert(WEATHERS, id) end end
local function weatherName(id) return id == "default" and "Any weather (default)" or (Weather[id] and Weather[id].name) or id end

function Summer.weather()
    if LOBBY then
        local pad = workspace:FindFirstChild("_EVENT_CHALLENGES") and workspace._EVENT_CHALLENGES.Lobbies:FindFirstChild(PAD)
        local w = pad and pad:FindFirstChild("Weather")
        return w and w.Value ~= "" and w.Value or nil
    end
    return Game.loader().LevelData._weather
end

local function team(weather)
    local t = weather and cfg.teams[weather]
    if t and next(t) then return t end
    return cfg.teams.default
end

-- Best owned copy of a unit id (evolved, traits, xp: the same ranking Summer Skins uses).
local function best(unitId, owned, taken)
    local pick
    for uuid, o in owned do
        if o.unit_id == unitId and not taken[uuid] and (not pick or Hub.Skins.score(o) > Hub.Skins.score(owned[pick])) then pick = uuid end
    end
    return pick
end

-- Puts the weather's team on the hotbar. Slots left empty in the preset are not touched. Returns true when the hotbar matches.
function Summer.apply(weather)
    local t = team(weather)
    if not (LOBBY and t) then return false end
    local col = profile().collection
    local owned = col.owned_units
    local want, taken = {}, {}
    for slot = 1, 6 do
        local id = t[slot]
        if id and id ~= "" then
            want[slot] = best(id, owned, taken)
            if want[slot] then taken[want[slot]] = true else Core.log("summer: no copy of", id, "for slot", slot) end
        end
    end
    local function at(slot) return col.equipped_units[tostring(slot)] or col.equipped_units[slot] end
    -- The server drops calls sent right after another one (found live: back-to-back unequips left a unit on the hotbar), so every
    -- call is checked against the profile and sent again once if it did not take.
    local function step(fn, done)
        for _ = 1, 2 do
            if done() then return end
            fn()
            if wait(done, 2.5) then return end
        end
    end
    local out = {}
    for slot, uuid in want do
        local cur = at(slot)
        if cur and cur ~= uuid then out[cur] = true end
        if owned[uuid].equipped_slot and tostring(owned[uuid].equipped_slot) ~= tostring(slot) then out[uuid] = true end
    end
    for uuid in out do
        step(function() call("unequip_unit", uuid) end, function() return not owned[uuid].equipped_slot end)
    end
    for slot, uuid in want do
        step(function() call("equip_unit", uuid, tostring(slot)) end, function() return at(slot) == uuid end)
    end
    local ok = true
    for slot, uuid in want do if at(slot) ~= uuid then ok = false end end
    Core.log("summer: team for", weather or "default", ok and "equipped" or "NOT fully equipped")
    return ok
end

-- Hunt loop (lobby). One join per 40 s so a slow teleport is not repeated.
local busyUntil = 0
local function hunt()
    if os.clock() < busyUntil then return end
    local w = Summer.weather()
    if not w then return end
    busyUntil = os.clock() + 40
    if team(w) and not Summer.apply(w) then
        Core.log("ERROR summer: team not equipped, not joining")
        return
    end
    Core.save_config()
    Core.log("summer: joining the Hunt,", weatherName(w))
    call("request_join_lobby", PAD)
    task.wait(1.5)
    call("request_start_game", PAD)
end
if LOBBY then
    task.spawn(function()
        while alive() do
            if cfg.enable then local ok, err = pcall(hunt) if not ok then Core.log("ERROR summer hunt", err) end end
            task.wait(5)
        end
    end)
end

-- Match: the weather rotates every hour (told by the update log); a replay after the hour changed gets the new weather but the old
-- team, so go back to the lobby and let the hunt loop equip the right one. UNVERIFIED that the rotation lines up with the hour.
local hourAtLoad = math.floor(workspace:GetServerTimeNow() / 3600)
function Summer.want_lobby()
    if not (cfg.enable and not LOBBY) then return false end
    local ok, id = pcall(function() return Game.loader().LevelData.id end)
    if not (ok and id == "summer2_event") then return false end
    return math.floor(workspace:GetServerTimeNow() / 3600) ~= hourAtLoad
end

-- UI --------------------------------------------------------------------------------------------------------
local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs then
    local lib = Hub.UI.Library
    local hunt_box = Tabs.Summer:AddLeftGroupbox("Summer Hunt", "sun")
    if not LOBBY then hunt_box:AddLabel("Works in the lobby only (saved here).", true) end
    hunt_box:AddToggle("SummerHunt", { Text = "Auto Summer Hunt", Tooltip = "In the lobby: equips the team saved for the current weather, joins the Summer Hunt pad and starts it. Match end: goes back to the lobby when the hour changed so the next team fits the new weather.", Default = cfg.enable, Callback = function(v) cfg.enable = v Core.save_config() end })
    local status = hunt_box:AddLabel("Weather: -", true)
    hunt_box:AddButton({ Text = "Equip Team for Current Weather", Func = function()
        task.spawn(function()
            local w = Summer.weather()
            lib:Notify(w and (team(w) and (Summer.apply(w) and "Team equipped" or "Team not fully equipped, see the log") or "No team saved for " .. weatherName(w)) or "No weather found (lobby only)", 5)
        end)
    end })
    if LOBBY then
        task.spawn(function()
            while alive() do
                local w = Summer.weather()
                local ok, p = pcall(function() return Game.invoke("get_lobby_more_params") end)
                local map = ok and p and p[PAD] and p[PAD]._level_data and p[PAD]._level_data.map
                pcall(function() status:SetText(("Weather: %s | Map: %s"):format(w and weatherName(w) or "-", tostring(map or "-"))) end)
                task.wait(30)
            end
        end)
    end

    -- Team editor: one weather at a time, six slots (slot order is your hotbar order, so Auto Play's per-slot settings follow it).
    local box = Tabs.Summer:AddLeftGroupbox("Weather Teams", "users")
    local names, byLabel, labelOf = {}, {}, {}
    local function addUnit(id)
        if byLabel[labelOf[id] or ""] then return end
        local n = (Units[id] and Units[id].name) or id
        if byLabel[n] and byLabel[n] ~= id then n = ("%s [%s]"):format(n, id) end
        byLabel[n], labelOf[id] = id, n
        table.insert(names, n)
    end
    for _, t in cfg.teams do for _, id in t do addUnit(id) end end
    if LOBBY then
        local ok, pd = pcall(profile)
        if ok then for _, o in pd.collection.owned_units do addUnit(o.unit_id) end end
    end
    table.sort(names)
    local weatherLabels, weatherOf = {}, {}
    for _, id in { "default", table.unpack(WEATHERS) } do
        local n = weatherName(id)
        weatherOf[n] = id
        table.insert(weatherLabels, n)
    end
    local loading = false
    local slots = {}
    local function show()
        loading = true
        local t = cfg.teams[cfg.edit] or {}
        for i = 1, 6 do slots[i]:SetValue(t[i] and labelOf[t[i]] or nil) end
        loading = false
    end
    box:AddDropdown("SummerWeather", { Text = "Weather", Tooltip = "Pick a weather, then set its six slots. Any weather (default) is used when a weather has no team of its own.", Values = weatherLabels, Default = weatherName(cfg.edit), Callback = function(v)
        cfg.edit = weatherOf[v] or "default"
        show()
    end })
    for i = 1, 6 do
        slots[i] = box:AddDropdown("SummerSlot" .. i, { Text = "Slot " .. i, Values = names, AllowNull = true, Searchable = true, Callback = function(v)
            if loading then return end
            cfg.teams[cfg.edit] = cfg.teams[cfg.edit] or {}
            cfg.teams[cfg.edit][i] = v and byLabel[v] or nil
            Core.save_config()
        end })
    end
    show()
    box:AddButton({ Text = "Copy to All Weathers", Tooltip = "Copies this weather's team to every weather, then edit the ones that differ.", DoubleClick = true, Func = function()
        local src = cfg.teams[cfg.edit] or {}
        for _, id in WEATHERS do cfg.teams[id] = table.clone(src) end
        cfg.teams.default = table.clone(src)
        Core.save_config()
        lib:Notify("Copied to every weather", 4)
    end })
    box:AddButton({ Text = "Clear This Weather", DoubleClick = true, Func = function()
        cfg.teams[cfg.edit] = nil
        Core.save_config()
        show()
    end })
end

return Summer
