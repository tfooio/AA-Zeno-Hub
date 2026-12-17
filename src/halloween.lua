-- Halloween / Heaven's Stadium lobby jobs (update 21.6.0): Auto Summon Halloween Banner, Auto Candy Shop, Auto Stadium Shop (priorities), Auto NPC Challenges
-- (Pink Gunner, ...). docs/features/heavens-stadium.md. Everything runs in the lobby only; the jobs make Lobby.hold wait for one pass (Hub.Halloween.busy).
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local env = getgenv()
local LOBBY = Hub.mode == "lobby"

local cfg = Core.config.halloween or {}
Core.config.halloween = cfg
cfg.banner = cfg.banner or { enable = false, keep = 0 } -- Halloween2026: 100 Halloween Candies a pull
cfg.candy = cfg.candy or { enable = false, keep = 0, items = {}, known = {} } -- event_shop2: the 3,500 candy items
cfg.shop = cfg.shop or { enable = false, keep = 0, items = {}, prio = {} } -- Stadium shop, paid with arena_ticket
cfg.sellSkins = cfg.sellSkins or { enable = false, rarity = { Rare = true } } -- Auto Sell Skins, as on the Summer tab
cfg.equip = cfg.equip or { enable = false, all = false } -- Auto Equip Halloween Skins / also the older Halloween skins
cfg.challenge = cfg.challenge or { enable = false, ids = {}, known = {} } -- NPC challenges of the Stadium lobby (Pink Gunner, ...)

local Halloween = {}
local function alive() return env.ZenoHub == Hub end
local function log(...) Core.log("halloween", ...) end
local function ready() return Game.profile() ~= nil end
local function session() return Game.loader().load_client_service(script, "LobbyServiceClient").session end
local function call(name, ...) local ok, res = pcall(Game.invoke, name, ...) if not ok then log("ERROR", name, res) end return ok and res end
local function wait(pred, sec)
    local t = os.clock()
    while os.clock() - t < sec do if pred() then return true end task.wait(0.25) end
    return false
end
local Items = Game.data("Items")
local function name(id) return (Items[id] and Items[id].name) or id end
local function stat(n)
    local st = LP:FindFirstChild("_stats")
    local v = st and st:FindFirstChild(n)
    return v and v.Value or 0
end
local function candies() return stat("_resourceHalloweenCandies") end
local function owned(id)
    local ok, n = pcall(function() return session().inventory:get_number_of_owned_item(id) end)
    return ok and n or 0
end

-- Auto Sell Skins: the banner's capsule is capsule_halloween3, so this event's skins are set halloween3 (older halloween2 ones are left alone).
-- One copy of every skin always stays (user, 2026-12-13), so the equip below never runs out.
function Halloween.sellSkins() return Hub.Skins.sell("halloween3", cfg.sellSkins.rarity, "halloween", true) end
-- Auto Equip: the Summer tab's equip (src/skins.lua) with Halloween skins. A unit wearing a Halloween or this summer's skin is left alone.
local function isHalloween(sk) return sk._skin_set == "halloween3" or (cfg.equip.all and (sk._skin_set == "halloween2" or sk.id:find("_halloween$") ~= nil)) end
local function keepWorn(sk) return isHalloween(sk) or sk._skin_set == "halloween2" or sk._skin_set == "summer2" end
function Halloween.equipPlan() return Hub.Skins.plan(isHalloween, keepWorn) end
function Halloween.equipSkins() Hub.Skins.run(isHalloween, keepWorn, "Halloween") end
-- Banner: the pull loop is the Summer one (src/summer.lua): buy_from_banner(banner, "gems" | "gems10"), success = the currency dropping, 3.4 s between pulls.
local BANNER, PULL = "Halloween2026", 100
local function summonBanner()
    for _, n in { 10, 1 } do
        while alive() and cfg.banner.enable and candies() - cfg.banner.keep >= PULL * n do
            local before = candies()
            local taken, sent
            for _ = 1, 8 do
                sent = os.clock()
                call("buy_from_banner", BANNER, n == 10 and "gems10" or "gems")
                taken = wait(function() return candies() < before end, 0.7)
                if taken then break end
            end
            if not taken then log("ERROR banner: a pull of", n, "was not taken") return end
            log("banner: summoned", n, "candies left", candies())
            task.wait(1.5)
            if cfg.sellSkins.enable then pcall(Halloween.sellSkins) end -- after each pull: a full inventory refuses new items
            local rest = sent + 3.4 - os.clock()
            if rest > 0 then task.wait(rest) end
        end
    end
end

-- Candy shop: event_shop2 (GUIService.event_shop2.items_table, ItemsForSaleEvent): buy_item_generic(id, "event", "event_shop2", "1"). The 3,500 items are
-- one-offs: owned = skipped. Bought before the banner so the banner only gets what is left above Keep.
local function candyItems()
    local ok, list = pcall(function() return Game.loader().load_client_service(script, "GUIService").event_shop2.items_table end)
    local out, data = {}, Game.data("ItemsForSaleEvent")
    for _, id in ok and list or {} do
        local it = data[id]
        local rc = it and it.resource_cost
        if it and rc and rc.id == "HalloweenCandies" and not it.buy10 then table.insert(out, { id = id, cost = rc.amount, order = it.order or 9 }) end
    end
    return out
end
local candyFail = {} -- id -> candies count when refused: skipped until candies increase
local function buyCandyItems()
    for _, it in candyItems() do
        if cfg.candy.known[it.id] == nil then cfg.candy.known[it.id] = true cfg.candy.items[it.id] = true end
        local cur = candies()
        if candyFail[it.id] and cur <= candyFail[it.id] then continue end
        if alive() and cfg.candy.enable and cfg.candy.items[it.id] and owned(it.id) == 0 and cur - cfg.candy.keep >= it.cost then
            local before = cur
            call("buy_item_generic", it.id, "event", "event_shop2", "1")
            if wait(function() return candies() < before end, 4) then
                candyFail[it.id] = nil
                log("candy shop: bought", it.id, "for", it.cost)
            else
                candyFail[it.id] = before
                log("candy shop:", it.id, "was not taken, pausing until currency changes")
            end
            task.wait(0.5)
        end
    end
end

-- Stadium shop (request_current_arena_shop, buy_arena_shop_item(id, "1" | "10" | "100"), paid with the arena_ticket item): everything the shop lists, bought in
-- priority order (lowest number first, ties by the shop's own order). A refused buy (maxed, locked) stops that item for this visit.
local SHOP_DEFAULT = { "arena_max_health", "arena_stretchy_band", "arena_mine", "arena_barricade", "arena_air_cannon", "arena_gum_cannon", "arena_lighthouse", "arena_wall", "arena_candy_bucket", "arena_fortune_teacup" }
local function tickets() return owned("arena_ticket") end
local blocked = {}
local function buyShop()
    local ok, shop = pcall(Game.invoke, "request_current_arena_shop")
    if not (ok and type(shop) == "table") then return end
    local list = {}
    for id, it in shop do
        if cfg.shop.items[id] and not blocked[id] and it.item_cost and it.item_cost.item_id == "arena_ticket" then table.insert(list, { id = id, cost = it.item_cost.amount, order = it.LayoutOrder or 0 }) end
    end
    table.sort(list, function(a, b)
        local pa, pb = cfg.shop.prio[a.id] or 5, cfg.shop.prio[b.id] or 5
        if pa ~= pb then return pa < pb end
        return a.order < b.order
    end)
    for _, it in list do
        for _ = 1, 40 do
            if not (alive() and cfg.shop.enable) or tickets() - cfg.shop.keep < it.cost then break end
            local before = tickets()
            call("buy_arena_shop_item", it.id, "1")
            if not wait(function() return tickets() < before end, 3) then blocked[it.id] = true log("stadium shop:", it.id, "refused or maxed, skipped this visit") break end
            log("stadium shop: bought", it.id, "for", before - tickets()) -- the real price (the list shows the base one)
            task.wait(0.4)
        end
    end
end

-- NPC challenges (Levels with _npc_challenge = { npc, gate, quest }): gate = best cleared floor needed. accept_npc_quest(quest), then
-- open_magician_rematch(level id) teleports into the match (the Stadium Auto Play plays it); when the quest reads complete, redeem_quest(uuid) claims it.
local function challenges()
    local out = {}
    for id, lv in Game.data("Levels") do
        local nc = lv._npc_challenge
        if nc and nc.quest then table.insert(out, { level = id, npc = nc.npc, gate = nc.gate or 0, quest = nc.quest }) end
    end
    table.sort(out, function(a, b) return a.gate < b.gate end)
    return out
end
local CHALLENGES = challenges()
local function bestCleared()
    local pd = Game.profile()
    local ok, core = pcall(function() return Game.loader().load_core_service(script, "HeavensArenaCore") end)
    if not (pd and ok and core) then return 0 end
    local ok2, v = pcall(core.best_cleared, pd._heavens_arena)
    return ok2 and tonumber(v) or 0
end
local function questDone(q)
    local qh = Game.profile().quest_handler
    return qh and qh.unique_quests_completed and qh.unique_quests_completed[q] == true
end
local tries, lastTry = {}, {}
local function nextChallenge()
    local best = bestCleared()
    for _, c in CHALLENGES do
        if cfg.challenge.ids[c.level] and best >= c.gate and not questDone(c.quest) and (tries[c.level] or 0) < 5 then return c end
    end
end
function Halloween.wantsChallenge() return LOBBY and cfg.challenge.enable and ready() and nextChallenge() ~= nil end
local function runChallenge()
    local c = nextChallenge()
    if not c then return end
    local s = session()
    local core = Game.loader().load_core_service(script, "QuestClassesCore")
    local q = s.quest_handler:get_first_unique_quest_by_id(c.quest)
    if not q then
        call("accept_npc_quest", c.quest)
        task.wait(1)
        q = s.quest_handler:get_first_unique_quest_by_id(c.quest)
    end
    if q and core.is_quest_complete(s, q) then
        log("challenge:", c.npc, "claim", call("redeem_quest", q.uuid))
        return
    end
    if os.clock() - (lastTry[c.level] or -1e9) < 90 then return end
    lastTry[c.level] = os.clock()
    tries[c.level] = (tries[c.level] or 0) + 1
    log("challenge:", c.npc, "enter, try", tries[c.level])
    call("open_magician_rematch", c.level)
end

-- Lobby jobs: busy while one runs and until it has made one pass this visit (Lobby.hold calls Halloween.busy).
local jobs = {
    candy = { enabled = function() return cfg.candy.enable end, fn = buyCandyItems },
    banner = { enabled = function() return cfg.banner.enable end, fn = summonBanner },
    shop = { enabled = function() return cfg.shop.enable end, fn = buyShop },
    challenge = { enabled = function() return cfg.challenge.enable end, fn = runChallenge },
}
function Halloween.busy()
    for n, j in jobs do
        if j.enabled() and (j.running or not j.passed) then return "halloween " .. n end
    end
end
if LOBBY then
    task.spawn(function()
        while alive() do
            if ready() then
                if cfg.equip.enable then local ok, err = pcall(Halloween.equipSkins) if not ok then log("ERROR equip skins", err) end end
                if cfg.sellSkins.enable then local ok, err = pcall(Halloween.sellSkins) if not ok then log("ERROR sell skins", err) end end
                for _, n in { "candy", "banner", "shop", "challenge" } do
                    local j = jobs[n]
                    if j.enabled() then
                        j.running = true
                        local ok, err = pcall(function()
                            if Hub.Lobby and Hub.Lobby.quietly then Hub.Lobby.quietly(j.fn) else j.fn() end
                        end)
                        j.running, j.passed = false, true
                        if not ok then log("ERROR", n, err) end
                    end
                end
            end
            task.wait(10)
        end
    end)
end

local T = Hub.UI and Hub.UI.Tabs and Hub.UI.Tabs.Halloween
if T then
    local function section(tbl, key) return function(v) tbl[key] = v Core.save_config() end end
    -- Same parts as the Summer and Dungeon tabs (user, 2026-12-13: one box per job, item dropdowns, the shared rank list for priorities).
    local b = T:AddLeftGroupbox("Halloween Banner", "ghost")
    b:AddToggle("HalloweenBanner", { Text = "Auto Summon Halloween Banner", Tooltip = "Summons the Halloween banner (100 Candies a pull, x10 while the candies allow, then singles).", Default = cfg.banner.enable, Callback = section(cfg.banner, "enable") })
    b:AddSlider("HalloweenBannerKeep", { Text = "Keep Candies", Tooltip = "The banner leaves this many Candies untouched.", Default = cfg.banner.keep, Min = 0, Max = 20000, Rounding = 0, Callback = section(cfg.banner, "keep") })

    b:AddToggle("HalloweenSellSkins", { Text = "Auto Sell Skins (DELETES them)", Tooltip = "Permanently deletes this event's skins of the rarities below (the game has no sell for skins). One copy of every skin always stays.", Default = cfg.sellSkins.enable, Callback = section(cfg.sellSkins, "enable") })
    b:AddDropdown("HalloweenSellRarity", { Text = "Select Auto Sell Rarity (Skins)", Tooltip = "Rare is Sakura's, Epic Bulma's and Speedwagon's, Legendary Usopp's, Albedo's, Sasuke's and Elyssia's, Mythic Megumin's and Rukia's.", Values = { "Rare", "Epic", "Legendary", "Mythic" }, Multi = true, Default = Core.keys(cfg.sellSkins.rarity), Callback = function(v)
        cfg.sellSkins.rarity = {}
        for k, on in v do if on then cfg.sellSkins.rarity[k] = true end end
        Core.save_config()
    end })

    -- Same parts as the Summer tab's Summer Skins box.
    local sk = T:AddLeftGroupbox("Halloween Skins", "shirt")
    if not LOBBY then sk:AddLabel("Works in the lobby only.", true) end
    sk:AddToggle("HalloweenEquip", { Text = "Auto Equip Halloween Skins", Tooltip = "Puts each owned Halloween skin on the best copy of its unit (evolved first, then traits, then xp). Hotbar units are taken off and put back in the same slot.", Default = cfg.equip.enable, Callback = section(cfg.equip, "enable") })
    sk:AddToggle("HalloweenEquipAll", { Text = "Include older Halloween skins", Tooltip = "Off: only this event's skins. On: every owned *_halloween skin too.", Default = cfg.equip.all, Callback = section(cfg.equip, "all") })
    sk:AddButton({ Text = "Show Plan", Tooltip = "Lists which skin would go on which unit. Changes nothing.", Func = function()
        if not ready() then return Hub.UI.Library:Notify("Needs the lobby: your profile is not readable here", 5) end
        local ok, plan = pcall(Halloween.equipPlan)
        if not ok then return log("ERROR equip plan", plan) end
        for _, s in plan do log("skins plan:", s.skin, "->", s.unitId, s.wearing and ("(replaces " .. s.wearing .. ")") or "") end
        Hub.UI.Library:Notify(#plan == 0 and "Nothing to equip" or (#plan .. " skins to equip, the list is in the log"), 5)
    end })
    sk:AddButton({ Text = "Equip Halloween Skins", Tooltip = "Equips them once now.", Func = function() task.spawn(Halloween.equipSkins) end })

    local cs = T:AddLeftGroupbox("Candy Shop", "candy")
    cs:AddToggle("HalloweenCandy", { Text = "Auto Buy Candy Shop", Tooltip = "Buys the selected 3,500-Candy items (one each) before the banner summon.", Default = cfg.candy.enable, Callback = section(cfg.candy, "enable") })
    local labels, byLabel = {}, {}
    for _, it in candyItems() do
        local l = ("%s (%d)"):format(name(it.id), it.cost)
        table.insert(labels, l) byLabel[l] = it.id
        if cfg.candy.known[it.id] == nil then cfg.candy.known[it.id] = true cfg.candy.items[it.id] = true end
    end
    if #labels > 0 then
        local def = {}
        for l, id in byLabel do def[l] = cfg.candy.items[id] or nil end
        cs:AddDropdown("HalloweenCandyItems", { Text = "Select Candy Items", Values = labels, Multi = true, Default = def, Callback = function(v)
            for l, id in byLabel do cfg.candy.items[id] = v[l] == true end
            Core.save_config()
        end })
    end
    cs:AddSlider("HalloweenCandyKeep", { Text = "Keep Candies", Tooltip = "The candy shop leaves this many Candies untouched.", Default = cfg.candy.keep, Min = 0, Max = 20000, Rounding = 0, Callback = section(cfg.candy, "keep") })

    -- Stadium parts live on the Stadium tab (user, 2026-12-14); the code stays here, the option ids are unchanged so saved choices carry over.
    local ST = Hub.UI.Tabs.Stadium or T
    local s = ST:AddRightGroupbox("Stadium Shop", "shopping-bag")
    s:AddToggle("HalloweenShop", { Text = "Auto Buy Stadium Shop", Tooltip = "Spends your Arena Tickets in the Stadium shop on the selected items, top of the Buy Order first.", Default = cfg.shop.enable, Callback = section(cfg.shop, "enable") })
    s:AddSlider("HalloweenShopKeep", { Text = "Keep Tickets", Tooltip = "Leaves this many Arena Tickets unspent.", Default = cfg.shop.keep, Min = 0, Max = 50000, Rounding = 0, Callback = section(cfg.shop, "keep") })
    local shopLabels, shopId, shopDef = {}, {}, {}
    for i, id in SHOP_DEFAULT do
        if cfg.shop.items[id] == nil then cfg.shop.items[id] = i <= 8 end -- upgrades and Defenses on, the two consumable Boosts off
        if cfg.shop.prio[id] == nil then cfg.shop.prio[id] = i end
        table.insert(shopLabels, name(id)) shopId[name(id)] = id
        if cfg.shop.items[id] then shopDef[name(id)] = true end
    end
    s:AddDropdown("HalloweenShopItems", { Text = "Select Shop Items", Values = shopLabels, Multi = true, Default = shopDef, Callback = function(v)
        for l, id in shopId do cfg.shop.items[id] = v[l] == true end
        Core.save_config()
    end })
    local o = ST:AddRightGroupbox("Stadium Shop Buy Order", "list-ordered")
    o:AddLabel("Top is bought first. Type a number or use the arrows to reorder.", true)
    if Hub.UIKit then
        local ICON = { arena_max_health = "heart", arena_stretchy_band = "move-horizontal", arena_mine = "bomb", arena_barricade = "shield", arena_air_cannon = "wind",
            arena_gum_cannon = "circle-dot", arena_lighthouse = "lamp", arena_wall = "brick-wall", arena_candy_bucket = "candy", arena_fortune_teacup = "coffee" }
        local items = {}
        for _, id in SHOP_DEFAULT do items[#items + 1] = { key = id, text = name(id), icon = ICON[id] } end
        Hub.UIKit.rankList(Hub.UI.Library, o, "HalloweenShopOrder", {
            items = items,
            get = function() -- cfg.shop.prio stays the saved form (buyShop sorts by it): rank n = prio n
                local keys = table.clone(SHOP_DEFAULT)
                table.sort(keys, function(x, y)
                    local px, py = cfg.shop.prio[x] or 99, cfg.shop.prio[y] or 99
                    if px ~= py then return px < py end
                    return table.find(SHOP_DEFAULT, x) < table.find(SHOP_DEFAULT, y)
                end)
                return keys
            end,
            set = function(keys) for i, id in keys do cfg.shop.prio[id] = i end Core.save_config() end,
        })
    end

    local c = ST:AddLeftGroupbox("NPC Challenges", "swords")
    c:AddToggle("HalloweenChallenge", { Text = "Auto NPC Challenges", Tooltip = "Accepts the Stadium NPC quests you have unlocked (Pink Gunner, ...), plays their challenge and claims the reward. Turn on Stadium Auto Play too, it plays the match.", Default = cfg.challenge.enable, Callback = section(cfg.challenge, "enable") })
    local clabels, cby = {}, {}
    for _, ch in CHALLENGES do
        local l = ("%s (floor %d)"):format(ch.npc, ch.gate)
        table.insert(clabels, l) cby[l] = ch.level
        if cfg.challenge.known[ch.level] == nil then cfg.challenge.known[ch.level] = true cfg.challenge.ids[ch.level] = true end
    end
    if #clabels > 0 then
        local def = {}
        for l, id in cby do def[l] = cfg.challenge.ids[id] or nil end
        c:AddDropdown("HalloweenChallengeIds", { Text = "Select Challenges", Values = clabels, Multi = true, Default = def, Callback = function(v)
            for l, id in cby do cfg.challenge.ids[id] = v[l] == true end
            Core.save_config()
        end })
    end
end

return Halloween
