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
cfg.orePriority = cfg.orePriority or "Shop First"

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
if cfg.placeDay == nil then cfg.placeDay = true end
local RANK = {}
for i, id in PRIORITY do RANK[id] = i end
-- Defenses per stage: cfg.stageDef[stage key] = { defense id = true }; no entry = every Defense is allowed there.
cfg.stageDef = cfg.stageDef or {}
local STAGE_TITLES = { day = "Day Stage", night = "Night Stage", blood = "Blood Moon", tower = "Misty Tower" }
local function stageKeyOf(id)
    return id == "swordsmith_day" and "day" or id == "swordsmith_night" and "night" or id == "swordsmith_blood_moon" and "blood" or "tower"
end
local function stageAllows(key, defId)
    local set_ = cfg.stageDef[key]
    return set_ == nil or set_[defId] == true
end
-- Auto Buy list (user, 2026-11-22): which Defenses the shop buys. A short type tag sits next to the name, rarity and price (shop price = GameplaySettings.DEFENSE_PRICES
-- by rarity: Rare 150, Epic 300, Legendary 600, Mythic 1,200, Secret 2,000). Default: the buffs and the incense on, traps and shrines off.
local DEFENSE_TYPE = { swordsmith_whetstone = "Damage buff", swordsmith_war_drum = "Speed buff", swordsmith_sun_lamp = "Damage buff", swordsmith_watchtower = "Range buff",
    swordsmith_ore_cart = "Economy buff", swordsmith_wisteria_incense = "Poison", swordsmith_spike_trap = "Trap", swordsmith_barricade = "Trap",
    swordsmith_rare_blood_shrine = "Night shrine", swordsmith_biwa_shrine = "Night shrine", swordsmith_blue_lily_shrine = "Night shrine" }
local buyLabel, buyId, buyLabels = {}, {}, {}
do
    local Items, prices = Game.data("Items"), Game.data("GameplaySettings").DEFENSE_PRICES or {}
    for _, id in PRIORITY do
        local it = Items[id]
        if it then
            local label = ("%s · %s · %s ore · %s"):format(it.name, it.rarity, tostring(prices[it.rarity] or "?"), DEFENSE_TYPE[id] or "")
            buyLabel[id], buyId[label] = label, id
            table.insert(buyLabels, label)
        end
    end
end
if cfg.buyList == nil then
    cfg.buyList = {}
    for _, id in PRIORITY do if not TRAPS[id] and not (DEFENSES[id] and DEFENSES[id].night_only) then cfg.buyList[id] = true end end
end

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
    forge:AddDropdown("MistyOrePriority", { Text = "Ore Priority", Tooltip = "Who gets the Scarlet Ore first. Shop First: feeding and upgrades leave enough for the cheapest Defense on your buy list (the shop only opens at the end of a Day Stage win, and the hub buys before it replays or leaves). Forge First: the forge takes everything above Keep Scarlet Ore, the shop gets what is left plus the ore the match just gave.", Values = { "Shop First", "Forge First" }, Default = cfg.orePriority, Callback = set("orePriority") })
    forge:AddSlider("MistyKeep", { Text = "Keep Scarlet Ore", Tooltip = "Feeding the forge and the forge upgrades never spend the last N ore. Repairs ignore it. Feeding also leaves enough for the repairs and for the cheapest Defense on your buy list.", Default = cfg.keep, Min = 0, Max = 2000, Rounding = 0, Callback = set("keep") })
    local ev = T:AddLeftGroupbox("Evolve Materials", "wrench")
    ev:AddDropdown("MistyCraft", { Text = "Auto Craft Evolve Material", Tooltip = "Crafts the selected item whenever you own its Dawn Coins and star fruits. Spends 3,000 Dawn Coins each.", Values = EVOLVE, Multi = true, Default = Core.keys(cfg.craft), Callback = function(v) cfg.craft = {} for n, on in v do if on then cfg.craft[n] = true end end Core.save_config() end })
    local def = T:AddRightGroupbox("Defenses", "shield")
    def:AddToggle("MistyEquip", { Text = "Auto Equip Defenses", Tooltip = "Fills your free Defense slots with your best grades, traps and buffs first.", Default = cfg.equip, Callback = set("equip") })
    def:AddToggle("MistyRepair", { Text = "Auto Repair Defenses", Tooltip = "Repairs worn Defenses with Scarlet Ore in the lobby.", Default = cfg.repair, Callback = set("repair") })
    def:AddToggle("MistyBuy", { Text = "Auto Buy From Village Shop", Tooltip = "Buys one Defense from your Defenses to Buy list when the shop opens after a Day Stage win.", Default = cfg.buy, Callback = set("buy") })
    -- Defenses to Buy: a picture grid like the Units tab (user, 2026-11-22). The game's own item picture (GUIService.make_item_frame: the model and the rarity border),
    -- click to buy that Defense in the shop, click again to skip it. A bought one has the accent outline and a tick, a skipped one is dimmed; the info line under the grid
    -- gives name, rarity, price, type and the game's text for the picture under the mouse.
    local lib = Hub.UI.Library
    local S = lib.Scheme
    local function mk(class, props, parent) local o = Instance.new(class) for k, v in props do o[k] = v end o.Parent = parent return o end
    local function keepIdentity(fn, ...) -- calls into the game's GUIService lower the thread identity (every Obsidian call after it fails): restore it
        local ident = getthreadidentity and getthreadidentity() or 8
        local res = table.pack(pcall(fn, ...))
        if setthreadidentity then pcall(setthreadidentity, math.max(ident, 8)) end
        return table.unpack(res, 1, res.n)
    end
    local GUI
    keepIdentity(function() GUI = Game.loader().load_client_service(script, "GUIService") end)
    local Items = Game.data("Items")
    -- One frame holds the grid and a text area of fixed size under it: the hover text changes the words, never the size of anything, so the box does not jump
    -- under the mouse (user, 2026-11-23: a label that changed height made the whole tab move while hovering).
    local INFO_H = 62
    local box = mk("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
    local infoLabel = mk("TextLabel", { BackgroundTransparency = 1, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
        TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 11, FontFace = S.Font, TextColor3 = S.FontColor, ZIndex = 5,
        Text = "Click a picture to buy that Defense in the shop, click again to skip it. Numbers run from grade C- to SSS." }, box)
    local info = { SetText = function(_, t) infoLabel.Text = t end }
    local holder = mk("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = S.AccentColor }, box)
    local COLS, GAP = 4, 8
    local layout = mk("UIGridLayout", { CellSize = UDim2.fromOffset(64, 64), CellPadding = UDim2.fromOffset(GAP, GAP), SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center }, holder)
    mk("UIPadding", { PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }, holder)
    local cells, placeholder = {}, {}
    -- Short, exact text with the numbers (grade C- to SSS) from Data/Defenses.lua, written by hand so every one fits the text area (user, 2026-11-23).
    local DEFENSE_TEXT = {
        swordsmith_whetstone = "Units in range deal +10% to +25% damage. Range 24 studs.",
        swordsmith_war_drum = "Units in range attack 8% to 20% faster. Range 24 studs.",
        swordsmith_sun_lamp = "Units in range deal +5% to +15% damage. Range 28 studs.",
        swordsmith_watchtower = "Units in range get +8% to +20% range. Range 44 studs.",
        swordsmith_ore_cart = "In range: place and upgrade cost 5% to 15% less, kills give 10% to 25% more yen. Range 28.",
        swordsmith_wisteria_incense = "Poisons enemies in range (stacks). On a hill it also hits flying ones. Range 12.",
        swordsmith_spike_trap = "On the path. Hurts every enemy that crosses it and makes it bleed for 10 s.",
        swordsmith_barricade = "On the path. Knocks each enemy back. Bosses wear it down 10x faster.",
        swordsmith_rare_blood_shrine = "Night only. Enemies in range +30% health; each kill gives 0.04 to 0.08 Dawn Coins. Range 21.",
        swordsmith_biwa_shrine = "Night only. Enemies +20% speed, +15% health; kills give 0.04 to 0.08 Dawn Coins. Range 21.",
        swordsmith_blue_lily_shrine = "Night only. Enemies +15% health, heal 1% a second; kills give 0.04 to 0.08 Dawn Coins. Range 21.",
    }
    local function describe(id)
        local it = Items[id]
        local price = (Game.data("GameplaySettings").DEFENSE_PRICES or {})[it and it.rarity] or "?"
        return ("%s · %s · %s ore\n%s"):format(it and it.name or id, it and it.rarity or "", tostring(price), DEFENSE_TEXT[id] or "")
    end
    local function paint(id)
        local c = cells[id]
        if not c then return end
        local on = cfg.buyList[id] == true
        c.stroke.Thickness, c.stroke.Color = on and 3 or 1, on and S.AccentColor or S.OutlineColor
        c.dim.Visible, c.tick.Visible = not on, on
    end
    local function build(id, order)
        local old = holder:FindFirstChild(id)
        if old then old:Destroy() end
        local f, game_picture
        if GUI then
            local ok, fr = keepIdentity(GUI.make_item_frame, id)
            if ok and typeof(fr) == "Instance" and fr:IsA("GuiButton") then
                f, game_picture = fr, true
                for _, k in fr:GetChildren() do if k:IsA("UIScale") or k:IsA("UIAspectRatioConstraint") then k:Destroy() end end
                for _, n in { "BlackedOut", "QuantityText", "Quantity", "EnhanceLevel", "Element", "Elements" } do
                    local o = fr:FindFirstChild(n, true)
                    if o and o:IsA("GuiObject") then o.Visible = false end
                end
                fr.AutoButtonColor = false
            end
        end
        if not f then
            f = mk("TextButton", { Text = "", BackgroundColor3 = S.MainColor, AutoButtonColor = false })
            mk("UICorner", { CornerRadius = UDim.new(0, 8) }, f)
        end
        f.Name, f.LayoutOrder = id, order
        local it = Items[id]
        local price = (Game.data("GameplaySettings").DEFENSE_PRICES or {})[it and it.rarity] or "?"
        mk("TextLabel", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.3,
            BorderSizePixel = 0, Text = ("%s\n%s ore"):format((it and it.name or id):gsub("%s*%b()", ""), tostring(price)), TextWrapped = true, TextSize = 10, FontFace = S.Font,
            TextColor3 = Color3.new(1, 1, 1), ZIndex = 20 }, f)
        local dim = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 18 }, f)
        mk("UICorner", { CornerRadius = UDim.new(0, 8) }, dim)
        local tick = mk("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 2), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = S.AccentColor, Text = "✓",
            TextSize = 12, FontFace = S.Font, TextColor3 = Color3.new(1, 1, 1), ZIndex = 22 }, f)
        mk("UICorner", { CornerRadius = UDim.new(1, 0) }, tick)
        cells[id] = { stroke = mk("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f), dim = dim, tick = tick }
        placeholder[id] = not game_picture or nil
        f.MouseButton1Click:Connect(function()
            cfg.buyList[id] = not cfg.buyList[id] or nil
            Core.save_config()
            paint(id)
            info:SetText((cfg.buyList[id] and "BUY: " or "SKIP: ") .. describe(id))
        end)
        f.MouseEnter:Connect(function() info:SetText(describe(id)) end)
        f.Parent = holder
        paint(id)
    end
    for i, id in PRIORITY do if Items[id] then build(id, i) end end
    local gridHeight = 170
    local pass = def:AddUIPassthrough("MistyBuyGrid", { Instance = box, Height = gridHeight + INFO_H })
    local function sizes() -- the grid takes the top share of the frame, the text area the rest
        local f = gridHeight / (gridHeight + INFO_H)
        holder.Size = UDim2.fromScale(1, f)
        infoLabel.Position, infoLabel.Size = UDim2.fromScale(0, f), UDim2.fromScale(1, 1 - f)
    end
    sizes()
    local function fit() -- the cell size follows the box width, the box height follows the rows
        if box.AbsoluteSize.Y <= 0 or box.AbsoluteSize.X <= 0 then return end
        local sc = box.AbsoluteSize.Y / (gridHeight + INFO_H) -- the window's UI scale
        local cell = math.clamp(math.floor((box.AbsoluteSize.X / sc - 8 - (COLS - 1) * GAP) / COLS), 48, 96)
        layout.CellSize = UDim2.fromOffset(cell, cell)
        local want = math.ceil(#PRIORITY / COLS) * (cell + GAP) + 4
        if math.abs(want - gridHeight) > 1 and pass and pass.SetHeight then gridHeight = want sizes() pass:SetHeight(want + INFO_H) end
    end
    box:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
    task.defer(fit)
    -- the game's pictures can be late (a match loads them seconds after the hub): a cell still on the plain placeholder is tried again for the first minute
    task.spawn(function()
        local started = os.clock()
        while os.clock() - started < 60 and not lib.Unloaded do
            task.wait(3)
            if not GUI then keepIdentity(function() GUI = Game.loader().load_client_service(script, "GUIService") end) end
            for i, id in PRIORITY do
                if placeholder[id] and GUI then pcall(build, id, i) end
            end
        end
    end)
    def:AddToggle("MistyPlace", { Text = "Auto Place Defenses", Tooltip = "Places your buff Defenses (Whetstone, War Drum, Sun Lamp, Watchtower, Ore Cart) and the Wisteria Incense where your units stand. Traps and shrines have their own switches below.", Default = cfg.place, Callback = set("place") })
    def:AddToggle("MistyPlaceDay", { Text = "Place Defenses in the Day Stage", Tooltip = "Off keeps your Defenses out of the Day Stage, so they wear out less and need fewer repairs.", Default = cfg.placeDay, Callback = set("placeDay") })
    def:AddToggle("MistyPlaceTraps", { Text = "Auto Place Traps", Tooltip = "Also places the Spike Trap and the Bamboo Barricade on the enemy path. They wear out as enemies cross them.", Default = cfg.placeTraps, Callback = set("placeTraps") })
    def:AddToggle("MistyPlaceShrines", { Text = "Auto Place Shrines", Tooltip = "Also places the demon shrines at night (enemies get stronger, every kill gives more Dawn Coins).", Default = cfg.placeShrines, Callback = set("placeShrines") })
    -- Defenses per stage (CartiHub parity, 2026-12-03): which Defenses Auto Place may put down in each stage; the switches above still apply on top.
    local items = Game.data("Items")
    local names, idOf = {}, {}
    for _, id in PRIORITY do
        local n = items[id] and items[id].name or id
        table.insert(names, n) idOf[n] = id
    end
    for _, key in { "day", "night", "blood", "tower" } do
        local title = STAGE_TITLES[key]
        local chosen = {}
        for _, n in names do if stageAllows(key, idOf[n]) then table.insert(chosen, n) end end
        def:AddDropdown("MistyDef_" .. key, { Text = "Defenses: " .. title, Tooltip = "Which Defenses Auto Place Defenses may put down in " .. title .. " stages. All ticked = all of them.", Values = names, Multi = true, Default = chosen, Callback = function(v)
            local set_ = {}
            for n, on in v do if on and idOf[n] then set_[idOf[n]] = true end end
            cfg.stageDef[key] = set_
            Core.save_config()
        end })
    end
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


-- Ore the other jobs need (user, 2026-11-23: with feed, repair and buy all on, the forge fed every ore away before the shop or a repair could use it).
-- Repair cost = DefenseServiceCore.repair_ore(item id, current durability, grade) (read live: a broken Whetstone 15, Ore Cart 30, Sun Lamp 60, shrine 100).
local function repairCost(it)
    local ok, c = pcall(Game.loader().load_core_service(script, "DefenseServiceCore").repair_ore, it.id, it.d, it.g)
    return ok and tonumber(c) or 0
end
local function damaged()
    local out = {}
    for _, it in defenseItems() do
        local max = DEFENSES[it.id].durability and DEFENSES[it.id].durability.max
        if max and it.d and it.d < max then it.cost = repairCost(it) table.insert(out, it) end
    end
    return out
end
local function repairNeed() -- ore to repair everything that is worn
    local sum = 0
    for _, it in damaged() do sum += it.cost end
    return sum
end
local function minBuyPrice() -- the cheapest Defense on the buy list: the shop after a win needs at least this much
    local prices, low = Game.data("GameplaySettings").DEFENSE_PRICES or {}, nil
    for id in cfg.buyList do
        local p = Game.data("Items")[id] and prices[Game.data("Items")[id].rarity]
        if p and (not low or p < low) then low = p end
    end
    return low or 0
end

-- Ore the forge (feed and upgrades) may spend (user, 2026-11-23: Ore Priority). Always above Keep Scarlet Ore and the ore the repairs need; with Shop First (default) also above the
-- price of the cheapest Defense on the buy list, so the shop after a Day win can still pay (the match adds its own 60 to 190 ore on top). Forge First leaves the shop only what is left.
local function spare()
    local reserve = cfg.keep
    if cfg.repair then reserve += repairNeed() end
    if cfg.buy and cfg.orePriority ~= "Forge First" then reserve += minBuyPrice() end
    return ore() - reserve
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
        task.wait(1.2)
        return type(r) == "table"
    end
    if cfg.sell and V.rack_value(v) > 0 then act("sold swords", "request_village_collect") end
    -- Two upgrades, each with its own switch (user, 2026-11-22): the Forge (a sword every N minutes) and the Swordsmith (sword quality). They are tried in the chosen
    -- order; one that is off is never bought, one that cannot be paid yet lets the next one go first (no saving up).
    local first = cfg.upgradeFirst == "Sword Quality" and { "swordsmith", "forge" } or { "forge", "swordsmith" }
    -- One level at a time (user, 2026-11-22: it bought one level per 30 s pass before): the first priority is bought again and again while the ore pays for the next
    -- level, then the second priority the same way, then it stops. A reply that is not the village table stops the run, so a refusing server is not hammered.
    local stopped = false
    for _, key in first do
        if stopped then break end
        if (key == "forge" and cfg.upgradeSpeed) or (key == "swordsmith" and cfg.upgradeQuality) then
            local field = key == "forge" and "f" or "s"
            for _ = 1, 40 do
                local lv = V.get_level(key, (v[field] or 1) + 1)
                if not (lv and spare() >= lv.cost) then break end
                if not act("upgrade " .. key .. " to " .. tostring((v[field] or 1) + 1), "request_village_upgrade", key) then stopped = true break end
            end
        end
    end
    local n = spare()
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
    -- Repairs ignore Keep Scarlet Ore (they cost a few ore and keep the Defenses usable); cheapest first while the ore lasts.
    local worn = damaged()
    table.sort(worn, function(a, b) return a.cost < b.cost end)
    local left, list = ore(), {}
    for _, it in worn do
        if it.cost <= left then table.insert(list, it.uuid) left -= it.cost end
    end
    if #list > 0 then log("repair", #list, "defenses for", ore() - left, "ore", tostring(Game.invoke("request_repair_defenses", list))) end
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
    -- One tick a second: the forge is read every 2 s (a purchase, a sword on the rack and a fed forge show up within seconds; the loop used to run every 30 s and
    -- bought one level per pass), the item jobs every 5 to 10 s. Nothing runs before the profile is readable, which is retried every half second.
    local EVERY = { forge = 2, equip = 5, repair = 10, craft = 10 }
    local JOBS = { { "forge", forge }, { "equip", equip }, { "repair", repair }, { "craft", craft } }
    task.spawn(function()
        task.wait(1)
        local last = {}
        while alive() do
            if not Game.profile() then
                task.wait(0.5)
            else
                for _, job in JOBS do
                    local name, fn = job[1], job[2]
                    local on = name == "forge" or name == "equip" and cfg.equip or name == "repair" and cfg.repair or name == "craft" and next(cfg.craft) ~= nil
                    if on and os.clock() - (last[name] or -1e9) >= EVERY[name] then
                        last[name] = os.clock()
                        local ok, err = xpcall(fn, debug.traceback)
                        if not ok then log("ERROR", name, err) end
                    end
                end
                task.wait(1)
            end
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
-- The shop is only there on the end screen of a Day stage win and its offers are gone once the match is left, so Match waits for Misty.hold before it replays or leaves.
-- Purchases ignore Keep Scarlet Ore (that is a forge setting).
local busyShop = false
local function pick(offers) -- the best-ranked offer on the buy list that the ore pays for
    local best, bi
    for i, o in offers do
        if cfg.buyList[o.item_id] and o.price and o.price <= ore() and (not best or (RANK[o.item_id] or 99) < (RANK[best.item_id] or 99)) then best, bi = o, i end
    end
    return best, bi
end
local function shop()
    local s = session()
    local offers = s and s.village_shop
    if type(offers) ~= "table" then return end
    for _ = 1, 20 do
        local best, bi = pick(offers)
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

-- Called by Match before it replays or leaves after a win (user, 2026-11-23: "make any possible purchases, and THEN replay or leave"): on a Day stage win the offers arrive
-- a moment after the result, so wait for them (at most 3 s; the second win of the day showed none, so a win without a shop costs 3 s), buy everything the list and the ore allow, and only then let the finish chain go (25 s at the most).
function Misty.hold(victory)
    if not (cfg.buy and victory and LD.id == "swordsmith_day") then return end
    local s = session()
    if not s then return end
    local t = os.clock()
    while os.clock() - t < 3 and type(s.village_shop) ~= "table" do task.wait(0.25) end
    if type(s.village_shop) ~= "table" then return end
    log("shop: finish held until the purchases are made")
    t = os.clock()
    local tries = 0
    while os.clock() - t < 25 and type(s.village_shop) == "table" and tries < 3 do -- three runs at most: a refusing server is not hammered
        if busyShop then task.wait(0.25)
        elseif not pick(s.village_shop) then break
        else tries += 1 tryShop() end
    end
    log("shop: finish released")
end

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
local function ownPositions() -- where each of our units (not Defenses) stands
    local out = {}
    for _, u in workspace._UNITS:GetChildren() do
        local st = u:FindFirstChild("_stats")
        local owner = st and st:FindFirstChild("player")
        local def = st and st:FindFirstChild("id") and DEFENSES[st.id.Value]
        if owner and owner.Value == LP and not def then table.insert(out, u:GetPivot().Position) end
    end
    return out
end

-- The buff Defenses of ours standing on the field (the Misty Tower places 3 to 6 of them itself before wave 1, at spots we do not choose): Auto Play stands its units
-- inside their reach (user, 2026-11-24: "they placed the whetstones immediately at the end of the map, nowhere near my units").
function Misty.auras()
    local out = {}
    for _, u in workspace._UNITS:GetChildren() do
        local st = u:FindFirstChild("_stats")
        local id, owner = st and st:FindFirstChild("id"), st and st:FindFirstChild("player")
        local def = id and DEFENSES[id.Value]
        if def and def.aura and owner and owner.Value == LP then
            local ud = Game.data("Units")[id.Value]
            table.insert(out, { pos = u:GetPivot().Position, range = ((ud and ud.range) or 24) - 4 })
        end
    end
    return out
end

local used = {} -- id -> how many were placed (spreads traps along the path)
local nextTry = {} -- unit_uuid -> os.clock()
local never = {} -- item_id -> true: the game refuses this kind here (for this match)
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
        -- Buff defenses (user, 2026-11-22: "if they are not in range of our units they are useless"): placed only once units stand, at the spot whose range (24 to 44
        -- studs) covers the most of them, nearest the middle of the pack on a tie. Units are packed within a few studs of each other, so the whole pack is normally covered.
        -- The spot is searched around every unit, not around the average of all of them: one unit standing apart (Auto Play's first unit, a roaming summon) pulled the
        -- average into empty ground and the buff reached nobody (user, 2026-11-23: "not placing the buffing traps anywhere near my units").
        local pts = ownPositions()
        local range = ((u and u.range) or 24) - 2
        local cand = {}
        local function flat(v) return Vector3.new(v.X, 0, v.Z) end
        for _, q in pts do
            for k = 0, 5 do
                for _, r in { 3, 6 } do
                    local p = q + Vector3.new(math.cos(k * 1.047) * r, 0, math.sin(k * 1.047) * r)
                    local covered, dsum = 0, 0
                    for _, o in pts do
                        local dist = (flat(o) - flat(p)).Magnitude
                        if dist <= range then covered += 1 dsum += dist end
                    end
                    cand[#cand + 1] = { p = p, covered = covered, d = dsum }
                end
            end
        end
        if #cand == 0 then cand[1] = { p = along(lanes[li], 0.5), covered = 0, d = 0 } end
        table.sort(cand, function(x, y) if x.covered ~= y.covered then return x.covered > y.covered end return x.d < y.d end)
        out.covered, out.total = cand[1].covered, #pts
        for _, x in cand do out[#out + 1] = x.p end
    end
    return out
end
local function placeOne(d)
    local u = Game.data("Units")[d.item_id]
    local list = candidates(d)
    -- A buff that would reach fewer than three of our units waits (re-checked every 15 s) until the lineup stands, or until wave 8.
    if list.covered and list.covered < math.min(3, list.total) and workspace._wave_num.Value < 8 then return false end
    for _, p in list do
        local pos = (u and u.road_unit and p) or ground(p)
        if pos then
            lastMsg = nil
            local ok, r = pcall(Game.invoke, "spawn_unit", d.unit_uuid, CFrame.new(pos))
            if ok and r == true then
                used[d.item_id] = (used[d.item_id] or 0) + 1
                log("placed", d.item_id, ("at (%.1f, %.1f)"):format(pos.X, pos.Z), list.covered and ("covers " .. list.covered .. " of " .. list.total .. " units") or "")
                return true
            end
            if lastMsg and lastMsgAt and os.clock() - lastMsgAt < 1 then
                log("refused", d.item_id, lastMsg)
                -- "Shrines can't be placed in the Misty Tower!": no spot will do, stop for this match (it was retried 13 times every 15 s)
                if lastMsg:find("can't be placed in") then never[d.item_id] = true return false end
            end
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
        if cfg.place and (cfg.placeDay or LD.id ~= "swordsmith_day") and started and not workspace._DATA.GameFinished.Value and s and type(s.defense_units) == "table" and #lanes > 0 then
            local list = {}
            for _, d in s.defense_units do
                local night = DEFENSES[d.item_id] and DEFENSES[d.item_id].night_only
                local allowed = night and cfg.placeShrines or TRAPS[d.item_id] and cfg.placeTraps or not night and not TRAPS[d.item_id]
                -- A buff (aura) Defense needs units to cover: wait for three of ours to stand, or wave 4 (a short lineup), before it goes down.
                if allowed and not night and not TRAPS[d.item_id] and DEFENSES[d.item_id].aura and #ownPositions() < 3 and workspace._wave_num.Value < 4 then allowed = false end
                if allowed and not stageAllows(stageKeyOf(LD.id), d.item_id) then allowed = false end
                if allowed and not never[d.item_id] and not d.placed and (d.d or 1) > 0 and (not night or LD._night) and (nextTry[d.unit_uuid] or 0) < os.clock() then table.insert(list, d) end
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
