-- Dungeon Run (Joiner tab): start, pick rooms, shop, shrine, chests, death (docs/features/dungeon.md).
-- No pad: everything is remotes on profile_data.dungeon_data. Options live in Core.config.joiner.dungeon
-- (hub.json) so they survive teleports. Lobby: the joiner calls Dungeon.next_room(). Match: after
-- game_finished this module resolves the room's shop/shrine/chest and enters the next room itself.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local env = getgenv()

local function alive() return env.ZenoHub == Hub end

-- Room order is the user's (2026-10-25: chests and shrines first), best first; shop, shrine and curse lists are the friend's.
local ROOM_DEFAULT = { "6", "3", "4", "7", "1", "2", "5", "0" }
local ROOM_LABEL = { ["5"] = "Final Boss", ["6"] = "Open Chest", ["3"] = "Rare Chest", ["1"] = "Shop", ["7"] = "Shrine", ["4"] = "Chest", ["2"] = "Hoard", ["0"] = "Curse" }
local BUY_ORDER = { "gold_branch", "gold_mask", "gold_shroom", "genie_lamp", "tome", "belt", "mage_coat", "hook", "hook2", "icebane",
    "hammer_legendary", "moon_fragment", "philospher_stone", "scythe", "stormbringer", "sword1", "sword2", "sword3", "boots", "bow3",
    "bow_legendary", "celestial_blade", "chest_mock_item", "cloak", "bow1", "bow2", "deathcap", "fire_axe", "frost_axe" }
local DECLINE_DEFAULT = { "_curse_super_health", "_curse_speed", "_curse_super_burst", "_curse_regen", "_curse_super_regen", "_curse_random", "_curse_fly" }
local function set(list) local s = {} for _, v in list do s[v] = true end return s end

local joiner = Core.config.joiner or {}
Core.config.joiner = joiner
local cfg = joiner.dungeon or {}
joiner.dungeon = cfg
local defaults = { enable = false, start = false, shrine = false, chest_depth = 20, rooms = ROOM_DEFAULT, buy = set(BUY_ORDER), decline = set(DECLINE_DEFAULT) }
for k, v in defaults do if cfg[k] == nil then cfg[k] = type(v) == "table" and table.clone(v) or v end end

local Dungeon = {}

local S
local function core()
    S = S or Game.loader().load_core_service(script, "DungeonServiceCore")
    return S
end
local svc
local function data()
    if not svc then
        local ok, res = pcall(Game.loader().load_client_service, script, "DungeonServiceClient")
        svc = ok and res or nil
    end
    local pd = svc and svc.session and svc.session.profile_data
    return pd and pd.dungeon_data
end

local function dump(t, d)
    if type(t) ~= "table" then return tostring(t) end
    if d == 0 then return "{..}" end
    local out = {}
    for k, v in t do if k ~= "_l" then table.insert(out, tostring(k) .. "=" .. dump(v, d - 1)) end end
    return "{" .. table.concat(out, ",") .. "}"
end
local function has(t, ty) return t and (t[ty] ~= nil or t[tonumber(ty)] ~= nil) end

-- What the server is waiting on, as one string: used to see whether a call took effect.
local function sig(d)
    local r = d._resources or {}
    local c = d.current_shops and d.current_shops[1]
    return table.concat({ r.money, r.treasure, r.treasure_gold, #(d._items or {}), #(d.current_shops or {}), c and c._t or "-",
        tostring(d._started), tostring(d._dead ~= nil), tostring(d.selected_next and d.selected_next.choice_str), tostring(d._finished) }, "|")
end
local function call(name, ...)
    local d = data()
    local before = d and sig(d)
    local ok, res = pcall(Game.invoke, name, ...)
    Core.log("dungeon", name, ..., "->", ok and tostring(res) or ("ERROR " .. tostring(res)))
    if not ok then return false end
    -- the server answers true even when nothing happened: wait for the profile to change
    for _ = 1, 12 do
        local nd = data()
        if nd and sig(nd) ~= before then return true end
        task.wait(0.25)
    end
    return false
end
local seen = {}
local function trace(tag, d)
    d = d or data()
    if not d then return end
    local r, c = d._resources or {}, d.current_shops and d.current_shops[1]
    local items = {}
    for _, it in d._items or {} do table.insert(items, it.id) end
    Core.log("dungeon state", tag, "lives", d.selected_next and d.selected_next.lives, "money", r.money, "chest", r.treasure, "rare", r.treasure_gold,
        "items", table.concat(items, ","), "room", c and c._t, "finished", d._finished, "dead", d._dead ~= nil)
    -- unseen rooms: keep the first raw dump of each kind (docs/features/dungeon.md verification)
    local kind = d._dead and "dead" or c and ("room" .. tostring(c._t)) or d._finished and "finished" or nil
    if kind and not seen[kind] then
        seen[kind] = true
        Core.log("dungeon first", kind, dump(c or d._dead or d, 4):sub(1, 1500))
    end
end

-- Depth of the room just played: the match knows it; in the lobby use the one saved when we entered it.
local function depth()
    local ld = Hub.mode == "match" and Game.loader().LevelData
    if ld and ld._dungeon then return ld._dungeon.depth end
    return cfg.depth or 0
end

local function buyRank()
    local rank, i = {}, 0
    for _, id in BUY_ORDER do i += 1 if cfg.buy[id] then rank[id] = i end end
    for id in cfg.buy do if not rank[id] then i += 1 rank[id] = i end end -- items outside the friend's list go last
    return rank
end

local function shop()
    local rank, bought = buyRank(), {}
    for _ = 1, 15 do
        local d = data()
        local cur = d and d.current_shops and d.current_shops[1]
        if not cur or cur._t ~= core().TYPES.SHOP then return end
        local mult = math.max(0, core().sum_item_values(d, "shop_prices") + 1)
        local money, best, bi, br = d._resources.money, nil, nil, nil
        for i, it in cur.data do
            local item = core().ITEMS[it.id]
            if item and rank[it.id] and not bought[it.id] and math.ceil(item.cost * mult) <= money and (not br or rank[it.id] < br) then
                best, bi, br = it.id, i, rank[it.id]
            end
        end
        if not best then break end
        bought[best] = true
        Core.log("dungeon buy", best, "slot", bi, "money", money)
        call("dungeon_buy_shop", bi)
    end
    call("dungeon_continue_shop")
end

local function shrine(cur)
    local ids, decline = {}, false
    for _, v in cur.data do
        if v._t == "Item" then
            table.insert(ids, v.id)
            if cfg.decline[v.id] then decline = true end
        end
    end
    Core.log("dungeon shrine offers", table.concat(ids, ","), "accept", cfg.shrine and not decline)
    if cfg.shrine and not decline and call("dungeon_shrine_accept") then
        local d = data()
        local now = d and d.current_shops and d.current_shops[1]
        if now and now._t == cur._t then call("dungeon_continue_shop") end -- still on the shrine
    else
        call("dungeon_continue_shop")
    end
end

local function chests(d)
    local want = cfg.chest_depth > 0 and depth() >= cfg.chest_depth
    Core.log("dungeon chest room depth", depth(), "open", want, "chest", d._resources.treasure, "rare", d._resources.treasure_gold)
    if want then
        for _, rare in { true, false } do
            local key = rare and "treasure_gold" or "treasure"
            for _ = 1, 60 do
                local n = data()._resources[key]
                if not n or n <= 0 then break end
                if not (rare and call("dungeon_open_chest", true) or not rare and call("dungeon_open_chest")) then break end
            end
        end
    end
    call("dungeon_continue_shop")
end

-- Best of the 1-3 offered rooms by the user's order; a room's score is its best flag, then the sum of its flags.
local function pick(d)
    local sel = d.selected_next and d.selected_next.choice_str
    local rank, worst = {}, #cfg.rooms + 1
    for i, ty in cfg.rooms do if ty then rank[ty] = i end end
    local best, bk, bs
    local seen = {}
    for c = 1, 3 do
        local room = d.next and d.next[tostring(c)]
        if room then
            local top, sum, names = worst, 0, {}
            for ty, on in room._t or {} do
                local r = rank[tostring(ty)] or worst
                if on then top = math.min(top, r) sum += r table.insert(names, ROOM_LABEL[tostring(ty)] or tostring(ty)) end
            end
            table.insert(seen, ("%d: %s (depth %s)"):format(c, #names > 0 and table.concat(names, "+") or "plain", tostring(room._d)))
            if not best or top < bk or (top == bk and sum < bs) then best, bk, bs = tostring(c), top, sum end
        end
    end
    local desc = table.concat(seen, " | ")
    if sel and d.next and d.next[tostring(sel)] then return tostring(sel), desc .. " -> room " .. sel .. " (locked: already entered, lives " .. tostring(d.selected_next.lives) .. ")" end
    return best, desc .. (best and (" -> room " .. best .. " by your room priority") or "")
end

local lastPick -- UI label, set below

local backoff = 0
-- Resolves what the server is waiting on, then returns the room to enter ("1".."3"), or nil + reason.
function Dungeon.next_room()
    if os.clock() < backoff then return nil, "cooling down" end
    for _ = 1, 30 do
        local d = data()
        if not d then return nil, "no dungeon data" end
        local cur = d.current_shops and d.current_shops[1]
        local before = sig(d)
        if d._dead then
            trace("dead", d)
            if not call("dungeon_continue_death") then backoff = os.clock() + 15 return nil, "death not accepted" end
        elseif cur then
            trace("room", d)
            local T = core().TYPES
            if cur._t == T.SHOP then shop()
            elseif cur._t == T.SHRINE then shrine(cur)
            elseif cur._t == T.OPEN_CHEST then chests(d)
            else
                Core.log("dungeon unknown room state", dump(cur, 3))
                if not call("dungeon_continue_shop") then backoff = os.clock() + 15 return nil, "unknown room state" end
            end
            local nd = data()
            if nd and sig(nd) == before then backoff = os.clock() + 15 return nil, "room not resolved" end
        elseif not d._started then
            if not cfg.start then return nil, "not started" end
            if not call("dungeon_start") then backoff = os.clock() + 15 return nil, "start refused" end
        else
            local c, desc = pick(d)
            if not c then return nil, "no rooms" end
            cfg.depth = d.next[c]._d
            trace("pick " .. c, d)
            Core.log("dungeon pick", desc)
            if lastPick then lastPick:SetText("Last pick: " .. desc) end
            return c
        end
    end
    return nil, "stuck"
end

-- Match: this module ends dungeon matches (Match skips its own next/replay/lobby chain).
local isDungeon = false
if Hub.mode == "match" then
    local ld = Game.loader().LevelData
    isDungeon = ld ~= nil and ld._dungeon ~= nil
end
function Dungeon.owns_finish() return isDungeon and cfg.enable end

if isDungeon then
    -- The room we are in decides whether the server hands us a shop / shrine / chest after the win.
    -- nil until the profile has the room; read again at the end if it was not there at load.
    local expect
    local function roomExpect()
        if expect ~= nil then return expect end
        local d0 = data()
        local room = d0 and d0.next and d0.next[tostring(Game.loader().LevelData._dungeon.choice_str)]
        if not room then return nil end
        expect = false
        for _, ty in { "1", "5", "6", "7" } do if has(room._t, ty) then expect = true end end
        return expect
    end
    roomExpect()
    local s2c = game:GetService("ReplicatedStorage"):WaitForChild("endpoints"):WaitForChild("server_to_client")
    table.insert(Hub.connections, s2c:WaitForChild("game_finished").OnClientEvent:Connect(function(result)
        if not cfg.enable then return end
        local victory = type(result) == "table" and result.victory
        task.wait((Core.config.auto and Core.config.auto.finish_delay) or 3)
        local t, e = os.clock(), roomExpect()
        -- unknown room = wait a little; a known shop/shrine/chest room = wait for the server to hand it over
        local limit = e == nil and 10 or e and 25 or 0
        while alive() and victory and os.clock() - t < limit and not (data() and data().current_shops and data().current_shops[1]) do task.wait(0.5) end
        trace("finished victory=" .. tostring(victory) .. " expect=" .. tostring(e))
        for _ = 1, 3 do
            if not alive() then return end
            local c, why = Dungeon.next_room()
            if not c then Core.log("dungeon: nothing to enter:", why) break end
            Core.log("dungeon enter", c, "from match")
            Core.save_config()
            pcall(Game.invoke, "dungeon_enter_room", c)
            task.wait(20)
        end
        if alive() and Core.config.auto and Core.config.auto.lobby then
            Core.log("dungeon: back to lobby")
            Core.save_config()
            pcall(Game.invoke, "teleport_back_to_lobby")
        end
    end))
end

-- UI (own tab; "Dungeon Run" is also a mode in the Joiner tab's priority list)
local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs then
    local function set1(key) return function(v) cfg[key] = v Core.save_config() end end
    local T = Tabs.Dungeon
    local run = T:AddLeftGroupbox("Dungeon Run", "skull")
    run:AddToggle("JoinDungeonRun", { Text = "Auto Join Dungeon Run", Tooltip = "Enters the best room of the current run (lobby, and after each dungeon match), and handles shop, shrine and chest rooms.", Default = cfg.enable, Callback = set1("enable") })
    run:AddToggle("DungeonStart", { Text = "Auto Start Dungeon", Tooltip = "Starts a new run when none is active (may use a Dungeon Run Key).", Default = cfg.start, Callback = set1("start") })
    run:AddSlider("DungeonChestDepth", { Text = "Open All Chest after Depth", Tooltip = "In a chest room at or after this depth, open all chests. 0 disables.", Default = cfg.chest_depth, Min = 0, Max = 20, Rounding = 0, Callback = set1("chest_depth") })
    lastPick = run:AddLabel("Last pick: -", true)

    local labels, byLabel = {}, {}
    for _, ty in ROOM_DEFAULT do table.insert(labels, ROOM_LABEL[ty]) byLabel[ROOM_LABEL[ty]] = ty end
    local rooms = T:AddRightGroupbox("Room Priority", "list-ordered")
    rooms:AddLabel("The room with the best flag by this order is entered; ties go to the room with more good flags.", true)
    for i = 1, #ROOM_DEFAULT do
        rooms:AddDropdown("DungeonRoom" .. i, { Text = "Priority " .. i, Values = labels, Default = ROOM_LABEL[cfg.rooms[i] or ""], AllowNull = true, Callback = function(v)
            cfg.rooms[i] = v and byLabel[v] or false
            Core.save_config()
        end })
    end

    -- Item names for the dropdowns; the module's data may not be loaded yet right after a teleport.
    local ok, items = pcall(function() return core().ITEMS end)
    if ok and items then
        local buyNames, curseNames, idOf = {}, {}, {}
        local function addShop(id) if items[id] then table.insert(buyNames, items[id].name) idOf[items[id].name] = id end end
        for _, id in BUY_ORDER do addShop(id) end
        local curses = {}
        for id, it in items do
            if id:find("^_curse_") then table.insert(curses, id) idOf[it.name] = id
            elseif not table.find(BUY_ORDER, id) then addShop(id) end
        end
        table.sort(curses)
        for _, id in curses do table.insert(curseNames, items[id].name) end
        local function pickSet(key) return function(v)
            local out = {}
            for name, on in v do if on and idOf[name] then out[idOf[name]] = true end end
            cfg[key] = out
            Core.save_config()
        end end
        local function names(setT) local out = {} for id in setT do if items[id] then table.insert(out, items[id].name) end end return out end
        local shrine = T:AddLeftGroupbox("Shrine", "flame")
        shrine:AddToggle("DungeonShrine", { Text = "Auto Accept Shrine", Tooltip = "Accept a shrine's curse unless it is in Decline Shrine Curse. Off = always skip shrines.", Default = cfg.shrine, Callback = set1("shrine") })
        shrine:AddDropdown("DungeonDecline", { Text = "Decline Shrine Curse", Values = curseNames, Multi = true, Default = names(cfg.decline), Callback = pickSet("decline") })
        local shop = T:AddRightGroupbox("Shop", "shopping-cart")
        shop:AddDropdown("DungeonBuy", { Text = "Auto Buy Dungeon Shop", Tooltip = "Items to buy in shops, in the friend's priority order (best first). Needs the coins; none selected = buy nothing.", Values = buyNames, Multi = true, Default = names(cfg.buy), Callback = pickSet("buy") })
    end
end

Dungeon.cfg, Dungeon.data = cfg, data
return Dungeon
