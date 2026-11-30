-- Unit badges (Info tab toggle): every owned unit's takedowns and worthiness drawn into the game's own unit cards and hover card,
-- with the same icon + text widgets the game uses in its unit info screen (docs/features/unit-badges.md).
-- Worthiness = owned_units[uuid].stat_luck (1% per 100 takedowns, capped at 400); takedowns = owned_units[uuid].total_takedowns.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local env = getgenv()
local Badges = {}

local cfg = Core.config.badges or { enable = true }
Core.config.badges = cfg

local PG = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local NAME = "ZenoUnitStats"
local fmt
pcall(function() fmt = Game.loader().load_core_service(script, "UnitServiceCore").fmt_count_txt end)
local function count(n) return "x" .. (fmt and fmt(n) or tostring(n)) end

local function collection()
    local col
    pcall(function() col = Game.loader().load_client_service(script, "GUIService").session.collection.collection_profile_data end)
    if not col then local pd = Game.profile() col = pd and pd.collection end
    return col
end

-- Text only, in the colors the game gives the takedowns and worthiness numbers in its unit info screen (user: no icons, bigger text).
local COLOR = { takedowns = Color3.new(1, 0.663, 0.667), worthiness = Color3.new(1, 0.914, 0.573) }
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local function label(kind, stroke)
    local t = Instance.new("TextLabel")
    t.Name, t.BackgroundTransparency, t.TextScaled, t.FontFace, t.ZIndex = kind, 1, true, FONT, 6
    t.TextColor3, t.Text = COLOR[kind], ""
    local st = Instance.new("UIStroke")
    st.Thickness = stroke
    st.Parent = t
    return t
end

-- Unit card: the two numbers one above the other.
local function make(parent, pos, size, stroke)
    local holder = Instance.new("Frame")
    holder.Name, holder.BackgroundTransparency, holder.Position, holder.Size, holder.ZIndex = NAME, 1, pos, size, 6
    for i, kind in { "takedowns", "worthiness" } do
        local t = label(kind, stroke)
        -- the takedowns line is above the price, so it can run wider
        t.Size, t.Position, t.TextXAlignment = UDim2.fromScale(i == 1 and 1.3 or 1, 0.5), UDim2.fromScale(0, (i - 1) * 0.5), Enum.TextXAlignment.Left
        t.Parent = holder
    end
    holder.Parent = parent
    return holder
end
-- Hover card: icon then number, like the game's stat row under it (user: icons next to the text, not above). Icons are the game's own
-- takedowns / worthiness icons from its unit info screen, tinted as there.
local ICON = { takedowns = { "rbxassetid://131927226459999", Color3.new(1, 0.298, 0.298) }, worthiness = { "rbxassetid://87840962008755", Color3.new(1, 0.843, 0.451) } }
local function makeRow(parent)
    local holder = Instance.new("Frame")
    holder.Name, holder.BackgroundTransparency, holder.ZIndex = NAME, 1, 6
    holder.AnchorPoint, holder.Position, holder.Size = Vector2.new(1, 0), UDim2.fromScale(0.985, 0.765), UDim2.fromScale(0.46, 0.19)
    for i, kind in { "takedowns", "worthiness" } do
        local item = Instance.new("Frame")
        item.Name, item.BackgroundTransparency, item.Position, item.Size = kind, 1, UDim2.fromScale((i - 1) * 0.5, 0), UDim2.fromScale(0.5, 1)
        local icon = Instance.new("ImageLabel")
        icon.Name, icon.BackgroundTransparency, icon.ZIndex, icon.Image, icon.ImageColor3 = "Icon", 1, 6, ICON[kind][1], ICON[kind][2]
        icon.Size = UDim2.fromScale(1, 1)
        local ar = Instance.new("UIAspectRatioConstraint")
        ar.DominantAxis = Enum.DominantAxis.Height
        ar.Parent = icon
        icon.Parent = item
        local t = label(kind, 1)
        t.Name, t.TextXAlignment = "text", Enum.TextXAlignment.Left
        t.Position, t.Size = UDim2.fromScale(0.32, 0.05), UDim2.fromScale(0.68, 0.9)
        t.Parent = item
        item.Parent = holder
    end
    holder.Parent = parent
    return holder
end
-- In a match the profile only moves when a round ends, so this round's takedowns of the unit's placed copies are added (as the Info tab does).
local function roundTakedowns(uuid)
    local n, folder = 0, Hub.mode == "match" and workspace:FindFirstChild("_UNITS")
    for _, m in folder and folder:GetChildren() or {} do
        local st = m:FindFirstChild("_stats")
        local id, td = st and st:FindFirstChild("uuid"), st and st:FindFirstChild("takedown_count")
        if id and td and id.Value == uuid then n += td.Value end
    end
    return n
end
local function fill(holder, u)
    if not (holder and u) then return end
    local td, wl = holder:FindFirstChild("takedowns"), holder:FindFirstChild("worthiness")
    local extra = u.uuid and roundTakedowns(u.uuid) or 0
    local n, w = (u.total_takedowns or 0) + extra, ("%d%%"):format(math.floor(math.min(400, (u.stat_luck or 0) + extra / 100)))
    if td:IsA("TextLabel") then td.Text, wl.Text = count(n), w
    else td.text.Text, wl.text.Text = fmt and fmt(n) or tostring(n), w end
end

-- Unit cards: any frame the game made for an owned unit carries a `_uuid` StringValue next to Main.LevelText.
-- The trait icon sits under "Lv." (one per unit at most) and the element icons on the right, so the badges go in the free
-- space on the left above the name (measured over the collection grid, 2026-11-29).
local cards = setmetatable({}, { __mode = "k" }) -- frame -> { h = holder, uuid = function() -> uuid of the unit it shows }
local function refreshOne(c, col)
    local u = col and c.uuid() and col.owned_units[c.uuid()]
    c.h.Visible = u ~= nil
    fill(c.h, u)
end
local function add(f, parent, pos, size, uuid)
    if cards[f] then return end
    local h = parent:FindFirstChild(NAME) or make(parent, pos, size, 2)
    cards[f] = { h = h, uuid = uuid }
    refreshOne(cards[f], collection())
end
local CARD_POS, CARD_SIZE = UDim2.fromScale(0.07, 0.44), UDim2.fromScale(0.5, 0.34)
local function card(v)
    local f = v.Parent
    local main = f and f:FindFirstChild("Main")
    if not (main and main:FindFirstChild("LevelText")) then return end
    add(f, main, CARD_POS, CARD_SIZE, function() return v.Value end)
end
local function equippedUuid(slot)
    local col = collection()
    return col and (col.equipped_units[tostring(slot)] or col.equipped_units[tonumber(slot)])
end
-- Hotbar cards (spawn_units.Lives.Frame.Units.<slot>): the same card layout without a _uuid; the slot number gives the unit.
local function hotbar()
    local units = PG:FindFirstChild("spawn_units")
    units = units and units:FindFirstChild("Lives") and units.Lives:FindFirstChild("Frame") and units.Lives.Frame:FindFirstChild("Units")
    for _, f in units and units:GetChildren() or {} do
        local main = tonumber(f.Name) and f:FindFirstChild("Main")
        if main and main:FindFirstChild("LevelText") then add(f, main, CARD_POS, CARD_SIZE, function() return equippedUuid(f.Name) end) end
    end
end
-- Placed-unit panel (UnitUpgrade2, match): Upgrade.UpgradeLevel._last_unit is an ObjectValue holding the placed model, whose _stats.uuid is the copy
-- (another player's unit shows nothing). Bottom-left of the unit picture: trait icons sit top-left on cards, the tags and damage line are outside the
-- picture (user: not in the way).
local function panel()
    local ui = PG:FindFirstChild("UnitUpgrade2")
    local m = ui and ui:FindFirstChild("Main") and ui.Main:FindFirstChild("Main")
    local icon = m and m:FindFirstChild("Icon")
    local last = m and m:FindFirstChild("Buttons") and m.Buttons:FindFirstChild("Upgrade") and m.Buttons.Upgrade:FindFirstChild("UpgradeLevel")
    last = last and last:FindFirstChild("_last_unit")
    if not (icon and last) or cards[icon] then return end
    add(icon, icon, UDim2.fromScale(0.08, 0.62), UDim2.fromScale(0.6, 0.3), function()
        local model = last.Value
        local st = typeof(model) == "Instance" and model:FindFirstChild("_stats")
        local owner, uuid = st and st:FindFirstChild("player"), st and st:FindFirstChild("uuid")
        return owner and uuid and owner.Value == game:GetService("Players").LocalPlayer and uuid.Value or nil
    end)
    table.insert(Hub.connections, last.Changed:Connect(function() if cards[icon] then refreshOne(cards[icon], collection()) end end))
end

-- Hover card (UnitOptions2): wrap the game's own update_xp_and_level, which every hover card calls with the unit's data.
-- The row goes to the right of "Lvl x/100", under the attribute tags (user's mark).
local hoverClass, origLevel
local function findHoverClass()
    for _, t in getgc(true) do
        if type(t) == "table" and type(rawget(t, "update_xp_and_level")) == "function" and type(rawget(t, "update_unit_desc_frame")) == "function" then return t end
    end
end
local function hookHover()
    hoverClass = findHoverClass()
    if not hoverClass then return Core.log("unit badges: hover card code not found") end
    origLevel = hoverClass.update_xp_and_level
    hoverClass.update_xp_and_level = function(self, u, ...)
        local r = table.pack(origLevel(self, u, ...))
        pcall(function()
            local desc = self._UnitOptions.Main.Desc
            local h = desc:FindFirstChild(NAME)
            if not cfg.enable or type(u) ~= "table" or not u.uuid then -- owned units only (a unit never used has neither field: shown as 0)
                if h then h.Visible = false end
                return
            end
            h = h or makeRow(desc)
            h.Visible = true
            fill(h, u)
            -- Start right after "/100" (its width changes with the level), so the numbers get all the room left of the card edge.
            task.defer(function()
                local m = desc.LevelFrame.LevelMax
                local x = (m.AbsolutePosition.X + m.AbsoluteSize.X - desc.AbsolutePosition.X) / desc.AbsoluteSize.X + 0.02
                if x > 0.3 and x < 0.8 then h.Size = UDim2.fromScale(0.985 - x, 0.19) end
            end)
        end)
        return table.unpack(r, 1, r.n)
    end
end

local function clear()
    if hoverClass and origLevel then hoverClass.update_xp_and_level = origLevel end
    hoverClass, origLevel = nil, nil
    for f, c in cards do pcall(c.h.Destroy, c.h) cards[f] = nil end
    for _, d in PG:GetDescendants() do if d.Name == NAME then d:Destroy() end end
end
local conn
local function start()
    clear()
    if conn then conn:Disconnect() conn = nil end
    if not cfg.enable then return end
    pcall(hookHover)
    for _, d in PG:GetDescendants() do if d.Name == "_uuid" and d:IsA("StringValue") then pcall(card, d) end end
    pcall(hotbar)
    pcall(panel)
    conn = PG.DescendantAdded:Connect(function(d)
        if d.Name == "_uuid" and d:IsA("StringValue") then task.defer(pcall, card, d) end
    end)
end
table.insert(Hub.connections, { Disconnect = function() if conn then conn:Disconnect() end clear() end })
task.spawn(start)

-- Takedowns change after every match and worthiness after a reroll: refresh the cards from the profile.
task.spawn(function()
    while env.ZenoHub == Hub do
        task.wait(Hub.mode == "match" and 1 or 3)
        if cfg.enable then
            pcall(hotbar) -- the hotbar is rebuilt when the team changes
            pcall(panel)
            local col = collection()
            for f, c in cards do if f.Parent then pcall(refreshOne, c, col) end end
        end
    end
end)

local UI = Hub.UI
if UI and UI.Tabs.Info then
    local box = UI.Tabs.Info:AddRightGroupbox("Unit Badges", "badge")
    box:AddToggle("UnitBadges", { Text = "Show Takedowns and Worthiness", Tooltip = "Shows each unit's takedowns and worthiness on its card and hover info.", Default = cfg.enable,
        Callback = function(v) cfg.enable = v Core.save_config() task.spawn(start) end })
end

return Badges
