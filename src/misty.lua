-- Misty Village (update 21.5, 2026-11-22): Village Forge, Defenses (equip, buy, repair, place). docs/features/misty-village.md
-- Stages are joined by Joiner > Misty Village Joiner; the Dawn Coin banner is Lobby > Auto Summon (Event) > MistyVillage (item_cost banner, already supported).
-- Everything here is built from the game's client code. The accounts tested had no Defenses and a locked Forge, so every call below is UNVERIFIED live.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local RS = game:GetService("ReplicatedStorage")
local env = getgenv()

local cfg = Core.config.misty or {}
Core.config.misty = cfg
for k, v in { feed = false, sell = false, keep = 0, equip = false, repair = false, buy = false, place = false } do
    if cfg[k] == nil then cfg[k] = v end
end

cfg.craft = cfg.craft or {} -- evolve material display name -> true
-- The single Auto Upgrade Forge switch became two (speed, quality) with a priority.
if cfg.upgradeSpeed == nil then cfg.upgradeSpeed, cfg.upgradeQuality = cfg.upgrade == true, cfg.upgrade == true end
cfg.upgrade = nil
cfg.upgradeFirst = cfg.upgradeFirst or "Forge Speed"

local Misty = {}
local ORE, DEFENSES = "swordsmith_scarlet_ore", Game.data("Defenses")
-- Craft Evolve Materials (Dawn Coins + star fruits): the four blades / horn of the Misty units. craft_item(id, "craft_evolve_items_ui") is the call the
-- game's crafting window sends (read from the client code, UNVERIFIED live).
local EVOLVE, byName = {}, {}
for id, it in Game.data("Items") do
    if it._craft_type == "evolve_materials" and it.crafting_recipe and it.crafting_recipe.swordsmith_dawn_coin then
        table.insert(EVOLVE, it.name) byName[it.name] = id
    end
end
table.sort(EVOLVE)
local function alive() return env.ZenoHub == Hub end
local function log(...) Core.log("misty", ...) end
local function session()
    local ok, svc = pcall(Game.loader().load_client_service, script, Hub.mode == "lobby" and "LobbyServiceClient" or "UnitServiceClient")
    return ok and svc and svc.session or nil
end
local function ore()
    local s = session()
    return s and s.inventory:get_number_of_owned_item(ORE) or 0
end
-- Best first: the buffs for the units, then the incense, then the traps, shrines last (night only, they make enemies stronger). The Spike Trap placed in a
-- matchmade Day stage on 2026-11-22 was still at 1000 / 1000 durability at wave 9: no enemy crossed it, so traps are not worth ore (user: "they seem useless").
local PRIORITY = { "swordsmith_whetstone", "swordsmith_war_drum", "swordsmith_sun_lamp", "swordsmith_watchtower", "swordsmith_ore_cart", "swordsmith_wisteria_incense",
    "swordsmith_spike_trap", "swordsmith_barricade", "swordsmith_rare_blood_shrine", "swordsmith_biwa_shrine", "swordsmith_blue_lily_shrine" }
local TRAPS = { swordsmith_spike_trap = true, swordsmith_barricade = true }
if cfg.placeTraps == nil then cfg.placeTraps = false end
if cfg.placeShrines == nil then cfg.placeShrines = false end
local RANK = {}
for i, id in PRIORITY do RANK[id] = i end

local Tabs = Hub.UI and Hub.UI.Tabs
local forgeLabel
if Tabs and Tabs.Misty then
    local T = Tabs.Misty
    local function set(key) return function(v) cfg[key] = v Core.save_config() end end
    local forge = T:AddLeftGroupbox("Village Forge", "hammer")
    forge:AddToggle("MistyFeed", { Text = "Auto Feed Forge", Tooltip = "Puts Scarlet Ore into the Forge so the Blacksmith keeps making swords.", Default = cfg.feed, Callback = set("feed") })
    forge:AddToggle("MistySell", { Text = "Auto Sell Swords", Tooltip = "Sells every sword on the rack for Dawn Coins.", Default = cfg.sell, Callback = set("sell") })
    forge:AddToggle("MistyUpgradeSpeed", { Text = "Auto Upgrade Forge Speed", Tooltip = "Upgrades the Forge: a sword is made faster.", Default = cfg.upgradeSpeed, Callback = set("upgradeSpeed") })
    forge:AddToggle("MistyUpgradeQuality", { Text = "Auto Upgrade Sword Quality", Tooltip = "Upgrades the Swordsmith: better swords, worth more Dawn Coins.", Default = cfg.upgradeQuality, Callback = set("upgradeQuality") })
    forge:AddDropdown("MistyUpgradeFirst", { Text = "Upgrade Priority", Tooltip = "Which upgrade is bought first when both are on. If the first one cannot be paid yet, the other is bought.", Values = { "Forge Speed", "Sword Quality" }, Default = cfg.upgradeFirst, Callback = set("upgradeFirst") })
    forgeLabel = forge:AddLabel("Forge: not read yet", true)
    forge:AddSlider("MistyKeep", { Text = "Keep Scarlet Ore", Tooltip = "The forge jobs and Auto Repair never spend the last N ore.", Default = cfg.keep, Min = 0, Max = 2000, Rounding = 0, Callback = set("keep") })
    local ev = T:AddLeftGroupbox("Evolve Materials", "wrench")
    ev:AddDropdown("MistyCraft", { Text = "Auto Craft Evolve Material", Tooltip = "Crafts the selected item whenever you own its Dawn Coins and star fruits. Spends 3,000 Dawn Coins each.", Values = EVOLVE, Multi = true, Default = Core.keys(cfg.craft), Callback = function(v) cfg.craft = {} for n, on in v do if on then cfg.craft[n] = true end end Core.save_config() end })
    local def = T:AddRightGroupbox("Defenses", "shield")
    def:AddToggle("MistyEquip", { Text = "Auto Equip Defenses", Tooltip = "Fills your free Defense slots with your best grades, traps and buffs first.", Default = cfg.equip, Callback = set("equip") })
    def:AddToggle("MistyRepair", { Text = "Auto Repair Defenses", Tooltip = "Repairs worn Defenses with Scarlet Ore in the lobby.", Default = cfg.repair, Callback = set("repair") })
    def:AddToggle("MistyBuy", { Text = "Auto Buy From Village Shop", Tooltip = "Buys the best Defense you can afford when the shop opens after a Day Stage win.", Default = cfg.buy, Callback = set("buy") })
    def:AddToggle("MistyPlace", { Text = "Auto Place Defenses", Tooltip = "Places your buff Defenses (Whetstone, War Drum, Sun Lamp, Watchtower, Ore Cart) and the Wisteria Incense where your units stand. Traps and shrines have their own switches below.", Default = cfg.place, Callback = set("place") })
    def:AddToggle("MistyPlaceTraps", { Text = "Auto Place Traps", Tooltip = "Also places the Spike Trap and the Bamboo Barricade on the enemy path. They wear out as enemies cross them.", Default = cfg.placeTraps, Callback = set("placeTraps") })
    def:AddToggle("MistyPlaceShrines", { Text = "Auto Place Shrines", Tooltip = "Also places the demon shrines at night (enemies get stronger, every kill gives more Dawn Coins).", Default = cfg.placeShrines, Callback = set("placeShrines") })
end

------------------------------------------------------------------ lobby
local function defenseItems()
    local out, s = {}, session()
    for _, it in s and s.profile_data.inventory.unique_items or {} do
        local d = it._unique_item_data and it._unique_item_data._unique_defense_data
        if d and DEFENSES[it.item_id] then table.insert(out, { uuid = it.uuid, id = it.item_id, g = d.g or 0, d = d.d, e = d._e }) end
    end
    return out
end

local function forge()
    local v = Game.invoke("get_swordsmith_village")
    local function say(t) if forgeLabel then forgeLabel:SetText(t) end end
    if type(v) ~= "table" then say("Forge: no answer from the game") return end
    if not v.unlocked then say("Forge: locked. Clear a Misty Village Day Stage once to unlock it.") return end
    local V = Game.loader().load_core_service(script, "VillageServiceCore")
    local function take(r) if type(r) == "table" then v = r end end
    local function status()
        local ok, value = pcall(V.rack_value, v)
        say(("Forge: Forge Lv %s, Swordsmith Lv %s, %s ore waiting, %s swords on the rack%s, %s Scarlet Ore in hand"):format(tostring(v.f), tostring(v.s), tostring(v.fuel or 0), tostring(#(v.rack or {})), ok and value and (" worth " .. tostring(value) .. " Dawn Coins") or "", tostring(ore())))
    end
    -- The server drops a call sent right after another one (seen 2026-11-22: a forge upgrade sent straight after a swordsmith upgrade did nothing), so each call
    -- is followed by a pause, and a reply that is not the village table is logged.
    local function act(label, name, ...)
        local r = Game.invoke(name, ...)
        take(r)
        log("forge:", label, type(r) == "table" and "ok" or ("no answer: " .. tostring(r)))
        task.wait(1.5)
        return type(r) == "table"
    end
    if cfg.sell and V.rack_value(v) > 0 then act("sold swords", "request_village_collect") end
    -- Two upgrades, each with its own switch (user, 2026-11-22): the Forge (a sword every N minutes) and the Swordsmith (sword quality). They are tried in the chosen
    -- order; one that is off is never bought, one that cannot be paid yet lets the next one go first (no saving up).
    local first = cfg.upgradeFirst == "Sword Quality" and { "swordsmith", "forge" } or { "forge", "swordsmith" }
    for _, key in first do
        if (key == "forge" and cfg.upgradeSpeed) or (key == "swordsmith" and cfg.upgradeQuality) then
            local field = key == "forge" and "f" or "s"
            local lv = V.get_level(key, (v[field] or 1) + 1)
            if lv and ore() - cfg.keep >= lv.cost then act("upgrade " .. key .. " to " .. tostring((v[field] or 1) + 1), "request_village_upgrade", key) end
        end
    end
    local n = ore() - cfg.keep
    if cfg.feed and n >= 1 then act("fed " .. n .. " ore", "request_village_add_ore", n) end
    status()
end

local function equip()
    local max = Game.data("GameplaySettings").MAX_EQUIPPED_DEFENSES or 9
    local used, free = 0, {}
    for _, it in defenseItems() do
        if it.e then used += 1 elseif (it.d or 1) > 0 then table.insert(free, it) end
    end
    table.sort(free, function(a, b)
        if (RANK[a.id] or 99) ~= (RANK[b.id] or 99) then return (RANK[a.id] or 99) < (RANK[b.id] or 99) end
        return a.g > b.g
    end)
    local have = {}
    for _, it in defenseItems() do if it.e then have[it.id] = true end end
    -- one of each kind first, then the rest of the best grades
    local pick = {}
    for _, it in free do if not have[it.id] then have[it.id] = true table.insert(pick, it) end end
    for _, it in free do if not table.find(pick, it) then table.insert(pick, it) end end
    for _, it in pick do
        if used >= max then break end
        Game.invoke("request_equip_defense", it.uuid)
        used += 1
        log("equip", it.id, "grade", it.g)
        task.wait(1)
    end
end

local function repair()
    if ore() <= cfg.keep then return end
    local list = {}
    for _, it in defenseItems() do
        local max = DEFENSES[it.id].durability and DEFENSES[it.id].durability.max
        if max and it.d and it.d < max then table.insert(list, it.uuid) end
    end
    if #list > 0 then log("repair", #list, "defenses", tostring(Game.invoke("request_repair_defenses", list))) end
end

local function craft()
    local s, Items = session(), Game.data("Items")
    for name in cfg.craft do
        local id = byName[name]
        local ok = id ~= nil
        for ing, n in ok and Items[id].crafting_recipe or {} do
            if s.inventory:get_number_of_owned_item(ing) < n then ok = false break end
        end
        if ok then log("craft", id, tostring(Game.invoke("craft_item", id, "craft_evolve_items_ui"))) task.wait(2) end
    end
end

if Hub.mode == "lobby" then
    task.spawn(function()
        task.wait(15)
        while alive() do
            for name, fn in { forge = forge, equip = equip, repair = repair, craft = craft } do
                local on = name == "forge" or name == "equip" and cfg.equip or name == "repair" and cfg.repair or name == "craft" and next(cfg.craft) ~= nil
                if on then
                    local ok, err = xpcall(fn, debug.traceback)
                    if not ok then log("ERROR", name, err) end
                end
            end
            task.wait(30)
        end
    end)
end

------------------------------------------------------------------ match
if Hub.mode ~= "match" then return Misty end
-- The game's own test: true in the Misty Village stages and in the Misty Tower (read live: the tower level has no _swordsmith flag).
local LD = Game.loader().LevelData
local okD, uses = pcall(Game.loader().load_core_service(script, "DefenseServiceCore").uses_own_defenses, LD)
if not (LD and (okD and uses or LD._swordsmith)) then return Misty end

local s2c = RS:WaitForChild("endpoints"):WaitForChild("server_to_client")
local lastMsg, lastMsgAt
table.insert(Hub.connections, s2c:WaitForChild("show_message").OnClientEvent:Connect(function(text) lastMsg, lastMsgAt = text, os.clock() end))

-- Leave a Day match when the stage the Misty joiner wants (Night First: Night while it is night) opens, so the joiner takes it (user, 2026-11-22).
-- The joiner has to be on: without it the player picked this Day match by hand.
-- Also from Night to Blood Moon (a Blood Moon night is a night too): any stage the joiner ranks below one it wants now (Day < Night < Blood Moon).
local STAGE_RANK = { swordsmith_day = 1, swordsmith_night = 2, swordsmith_blood_moon = 3 }
if STAGE_RANK[LD.id] and STAGE_RANK[LD.id] < 3 then
    task.spawn(function()
        while alive() do
            task.wait(5)
            local j = Core.config.joiner and Core.config.joiner.misty
            local ok, want = pcall(function() return Hub.Joiner and j and j.enable and j.leave and Hub.Joiner.mistyWant() end)
            if ok and want and (STAGE_RANK[want] or 0) > STAGE_RANK[LD.id] and not workspace._DATA.GameFinished.Value then
                log("leaving", LD.id, "for", want)
                Game.invoke("teleport_back_to_lobby")
                task.wait(30)
            end
        end
    end)
end

-- Village Shop: offers = { { item_id, price }, ... }, buy = request_buy_village_shop(index, item_id). A full bag leaves a pending offer, which is discarded for its ore.
local busyShop = false
local function shop()
    local s = session()
    local offers = s and s.village_shop
    if type(offers) ~= "table" then return end
    for _ = 1, 20 do
        local best, bi
        for i, o in offers do
            if o.price and o.price <= ore() - cfg.keep and (not best or (RANK[o.item_id] or 99) < (RANK[best.item_id] or 99)) then best, bi = o, i end
        end
        if not best then break end
        log("shop buy", best.item_id, best.price, tostring(Game.invoke("request_buy_village_shop", bi, best.item_id)))
        task.wait(1)
        if s.defense_offer then log("shop: bag full, discarding the offer") Game.invoke("request_discard_defense_offer") task.wait(1) end
        offers = s.village_shop
        if type(offers) ~= "table" then break end
    end
end
-- The offers can already be in the session when the match ends (read live 2026-11-22: two offers, Barricade and Spike Trap, 150 ore each; one purchase
-- closed the shop), so the shop is also checked on a timer, not only on village_shop_changed.
local function tryShop()
    if cfg.buy and not busyShop then
        busyShop = true
        local ok, err = xpcall(shop, debug.traceback)
        if not ok then log("ERROR shop", err) end
        busyShop = false
    end
end
table.insert(Hub.connections, s2c:WaitForChild("village_shop_changed").OnClientEvent:Connect(function() task.delay(1, tryShop) end))
task.spawn(function() while alive() do task.wait(3) tryShop() end end)

-- Placement. Lanes: _BASES.pve.LANES.<n> holds spawn, 1..k, final (same read as Auto Play).
local function lane(l)
    local pts, num = {}, {}
    for _, p in l:GetChildren() do if p:IsA("BasePart") and tonumber(p.Name) then table.insert(num, p) end end
    table.sort(num, function(a, b) return tonumber(a.Name) < tonumber(b.Name) end)
    if l:FindFirstChild("spawn") then table.insert(pts, l.spawn.Position) end
    for _, p in num do table.insert(pts, p.Position) end
    if l:FindFirstChild("final") then table.insert(pts, l.final.Position) end
    return pts
end
local function along(pts, frac) -- point and direction at a fraction of the polyline
    local total = 0
    for i = 1, #pts - 1 do total += (pts[i + 1] - pts[i]).Magnitude end
    local want, run = frac * total, 0
    for i = 1, #pts - 1 do
        local len = (pts[i + 1] - pts[i]).Magnitude
        if run + len >= want and len > 0 then return pts[i]:Lerp(pts[i + 1], (want - run) / len), (pts[i + 1] - pts[i]).Unit end
        run += len
    end
    return pts[#pts], Vector3.xAxis
end
local lanes = {}
local root = workspace:FindFirstChild("_BASES") and workspace._BASES:FindFirstChild("pve") and workspace._BASES.pve:FindFirstChild("LANES")
for _, l in root and root:GetChildren() or {} do
    local pts = lane(l)
    if #pts >= 2 then table.insert(lanes, pts) end
end

local terrain = workspace:FindFirstChild("_terrain")
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { terrain }
local function ground(p)
    local r = workspace:Raycast(Vector3.new(p.X, p.Y + 80, p.Z), Vector3.new(0, -400, 0), rp)
    return r and r.Position
end
local function centroid() -- where our units stand: the buffs reach 24 to 44 studs
    local sum, n = Vector3.zero, 0
    for _, u in workspace._UNITS:GetChildren() do
        local st = u:FindFirstChild("_stats")
        local owner = st and st:FindFirstChild("player")
        local def = st and st:FindFirstChild("id") and DEFENSES[st.id.Value]
        if owner and owner.Value == LP and not def then sum += u:GetPivot().Position n += 1 end
    end
    return n > 0 and sum / n or nil
end

local used = {} -- id -> how many were placed (spreads traps along the path)
local nextTry = {} -- unit_uuid -> os.clock()
local function candidates(d)
    local def, out = DEFENSES[d.item_id], {}
    local u = Game.data("Units")[d.item_id]
    local n = used[d.item_id] or 0
    local li = (n % #lanes) + 1
    if u and u.road_unit then
        for k = 0, 12 do out[#out + 1] = (along(lanes[li], 0.45 + 0.05 * ((n + k) % 10))) end
    elseif def.night_only then
        for k = 0, 12 do out[#out + 1] = (along(lanes[li], 0.5 + 0.04 * ((n + k) % 8))) end
    else
        local c = centroid() or (along(lanes[li], 0.5))
        for k = 0, 24 do
            local a, r = k * 2.4, 3 + (k // 8) * 3 + n
            out[#out + 1] = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
        end
    end
    return out
end
local function placeOne(d)
    local u = Game.data("Units")[d.item_id]
    for _, p in candidates(d) do
        local pos = (u and u.road_unit and p) or ground(p)
        if pos then
            lastMsg = nil
            local ok, r = pcall(Game.invoke, "spawn_unit", d.unit_uuid, CFrame.new(pos))
            if ok and r == true then
                used[d.item_id] = (used[d.item_id] or 0) + 1
                log("placed", d.item_id, ("at (%.1f, %.1f)"):format(pos.X, pos.Z))
                return true
            end
            if lastMsg and lastMsgAt and os.clock() - lastMsgAt < 1 then log("refused", d.item_id, lastMsg) end
            task.wait(0.3)
        end
    end
    return false
end

task.spawn(function()
    while alive() do
        task.wait(2)
        local s = session()
        local started = workspace:FindFirstChild("_DATA") and workspace._DATA.GameStarted.Value
        if cfg.place and started and not workspace._DATA.GameFinished.Value and s and type(s.defense_units) == "table" and #lanes > 0 then
            local list = {}
            for _, d in s.defense_units do
                local night = DEFENSES[d.item_id] and DEFENSES[d.item_id].night_only
                local allowed = night and cfg.placeShrines or TRAPS[d.item_id] and cfg.placeTraps or not night and not TRAPS[d.item_id]
                if allowed and not d.placed and (d.d or 1) > 0 and (not night or LD._night) and (nextTry[d.unit_uuid] or 0) < os.clock() then table.insert(list, d) end
            end
            table.sort(list, function(a, b) return (RANK[a.item_id] or 99) < (RANK[b.item_id] or 99) end)
            for _, d in list do
                local ok, res = xpcall(placeOne, debug.traceback, d)
                if not ok then log("ERROR place", res) end
                if not (ok and res) then nextTry[d.unit_uuid] = os.clock() + 15 end
                task.wait(1.2)
            end
        end
    end
end)

return Misty
