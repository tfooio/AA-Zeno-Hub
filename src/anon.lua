-- Anonymous Mode (user, 2026-11-23, for recording the promo video): one switch in the Misc tab that hides who the account is. It only changes what THIS client draws
-- (nothing is sent to the server, other players still see the real account): the name and @username become the placeholder (Zeno Hub), the level a placeholder, the title the
-- Discord invite, the guild (name, rank, picture) disappears, avatar pictures of the account are blanked, currency numbers are scrambled, the character is stripped to one
-- plain colour without clothing, and Roblox's own player list and chat are hidden. Every changed value is remembered and put back when the switch goes off.
-- Where the account shows up (read live 2026-11-23 on GamingBros_YT): the overhead tag (Head._overhead: Name_Text, Level_Frame.Level, TitleFrame.Title_Text, Guild_Frame),
-- PartyUI, TradeUI, ProfileGUI, GuildsUI, TournamentRankingUI, UnitInfo ("Original Owner: @name"), the tournament boards in the workspace, avatar pictures
-- (rbxthumb://type=AvatarHeadShot&id=<UserId>), the guild picture (rbxthumb://type=Asset&id=<logo>) and the currency bar (spawn_units.Lives.Frame.Resource.<Currency>.Level).
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local UIS = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local env = getgenv()

local cfg = Core.config.anon or {}
cfg.enable = false -- the mode starts off in every load (user: it is for recording): a hub reload while it was on made the new copy remember masked values as the originals
if cfg.enable == nil then cfg.enable = false end
cfg.name = (cfg.name and cfg.name ~= "") and cfg.name or "Zeno Hub"
cfg.level = (cfg.level and tostring(cfg.level) ~= "") and tostring(cfg.level) or "100"
cfg.invite = nil -- the title is fixed (user, 2026-11-23): the script server invite below, not changeable
local INVITE = "discord.gg/WMPgSGT5Qz"

local Anon = {}
local function alive() return env.ZenoHub == Hub end

-- Remembered originals: orig[instance][property] = value before the first change.
local orig = setmetatable({}, { __mode = "k" })
local function set(d, prop, value)
    local o = orig[d]
    if not o then o = {} orig[d] = o end
    if o[prop] == nil then o[prop] = d[prop] end
    if d[prop] ~= value then d[prop] = value end
end
local function restoreAll()
    for d, props in orig do
        for prop, v in props do pcall(function() d[prop] = v end) end
    end
    table.clear(orig)
end

-- Who the account is, read again every few seconds (the profile can be late after a teleport).
local who, whoAt = nil, 0
local function identity()
    if who and os.clock() - whoAt < 4 then return who end
    local pd = Game.profile()
    if not pd then
        local ok, svc = pcall(Game.loader().load_client_service, script, "UnitServiceClient")
        pd = ok and svc and svc.session and svc.session.profile_data or nil
    end
    local w = { names = {}, numbers = {}, uid = tostring(LP.UserId) }
    local function addName(n) if n and n ~= "" then table.insert(w.names, n) end end
    addName("@" .. LP.Name) addName(LP.Name) addName("@" .. LP.DisplayName) addName(LP.DisplayName)
    table.sort(w.names, function(a, b) return #a > #b end) -- longest first, so "@name" goes before "name"
    if pd then
        local gd = pd.guild_data and pd.guild_data.current_cached_guild
        if gd then w.guild, w.logo = gd.guild_name, tostring(gd.guild_logo_id or "") end
        local okT, Titles = pcall(Game.data, "Titles")
        local t = okT and pd.equipped_title and Titles[pd.equipped_title]
        w.title = t and t.title or nil
        pcall(function()
            w.level = tostring(Game.loader().load_core_service(script, "LevelServiceCore").calculate_level(LP, pd.player_xp))
        end)
        local function num(v) if type(v) == "number" and v >= 1000 then w.numbers[tostring(math.floor(v))] = true end end
        num(pd.gem_amount) num(pd.gold_amount)
        for _, v in pd.resources or {} do num(v) end
        for _, v in pd.inventory and pd.inventory.normal_items or {} do num(v) end
    end
    local st = LP:FindFirstChild("_stats")
    if st then
        for _, c in st:GetChildren() do
            if c:IsA("NumberValue") or c:IsA("IntValue") then
                local v = c.Value
                if v >= 1000 and (c.Name:find("gem") or c.Name:find("gold") or c.Name:find("resource") or c.Name:find("Pearl")) then w.numbers[tostring(math.floor(v))] = true end
            end
        end
    end
    who, whoAt = w, os.clock()
    return w
end

local function esc(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
-- Same digits in the same places every time for the same text (so nothing flickers), but not the real number. The first digit is never 0.
local SEED = math.random(1, 9)
local function scramble(text)
    local i = 0
    return (text:gsub("%d", function(d)
        i += 1
        local n = (tonumber(d) * 3 + i * 7 + SEED) % 10
        if i == 1 and n == 0 then n = 7 end
        return tostring(n)
    end))
end

local function scrubText(d)
    local t = d.Text
    if t == "" or #t > 400 then return end
    local w = identity()
    local n = t
    local name = d.Name
    -- the overhead tag and any other place that shows the level on its own
    if w.level and name == "Level" and n == w.level then n = cfg.level end -- the overhead tag and the party panel show the number alone
    if w.level then
        -- "Level 409 [1558/2956]" (HUD, profile): the level goes to the placeholder and the experience bracket is dropped
        n = n:gsub("([Ll]evel%s+)(%d+)%s*%[[%d,%./%s]+%]", function(p, digits) if digits == w.level then return p .. cfg.level end end)
        n = n:gsub("([Ll][Vv][Ll]?%.?%s*)(%d+)", function(p, digits) if digits == w.level then return p .. cfg.level end end)
        n = n:gsub("([Ll]evel%s+)(%d+)", function(p, digits) if digits == w.level then return p .. cfg.level end end)
    end
    for _, needle in w.names do
        if n:find(needle, 1, true) then n = n:gsub(esc(needle), function() return cfg.name end) end
    end
    if w.guild and w.guild ~= "" and n:find(w.guild, 1, true) then
        n = n:gsub("%[" .. esc(w.guild) .. "%]", ""):gsub(esc(w.guild), "")
    end
    if w.title and n:find(w.title, 1, true) then
        n = n:gsub(esc(w.title), function() return INVITE end)
    end
    -- the overhead title line always carries the invite, also for an account without a title
    if name == "Title_Text" and n ~= INVITE and d:FindFirstAncestor("_overhead") then n = INVITE end
    if n:match("^#%d+$") then -- the guild rank in the overhead tag
        local p = d.Parent
        for _ = 1, 4 do if p and p.Name == "Guild_Frame" then n = "" break end p = p and p.Parent end
    end
    if cfg.scramble ~= false then
        local digits = n:gsub("<[^>]+>", ""):gsub("[,%s]", "")
        if digits:match("^%d+$") and (w.numbers[digits] or (name == "Level" and d.Parent and d.Parent.Parent and d.Parent.Parent.Name == "Resource")) and #digits >= 3 then
            n = scramble(n)
        end
    end
    if n ~= t then set(d, "Text", n) end
end

local function scrubImage(d)
    local img = d.Image
    if img == "" then return end
    local w = identity()
    if img:find("id=" .. w.uid, 1, true) or (w.logo and w.logo ~= "" and img:find("id=" .. w.logo, 1, true)) then
        set(d, "Image", "")
    end
end

-- The character: one plain colour, no clothing, no accessories, no effects.
local BASIC = { Head = true, Torso = true, ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true, HumanoidRootPart = true,
    UpperTorso = true, LowerTorso = true, LeftUpperArm = true, LeftLowerArm = true, LeftHand = true, RightUpperArm = true, RightLowerArm = true, RightHand = true,
    LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true, RightUpperLeg = true, RightLowerLeg = true, RightFoot = true }
local GRAY = Color3.fromRGB(163, 162, 165)
local function stripCharacter()
    local ch = LP.Character
    if not ch then return end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if hum then set(hum, "DisplayName", cfg.name) end
    for _, d in ch:GetDescendants() do
        if d:FindFirstAncestor("_overhead") or d.Name == "_overhead" then continue end
        if d:IsA("Shirt") then set(d, "ShirtTemplate", "")
        elseif d:IsA("Pants") then set(d, "PantsTemplate", "")
        elseif d:IsA("ShirtGraphic") then set(d, "Graphic", "")
        elseif d:IsA("Decal") or d:IsA("Texture") then set(d, "Transparency", 1)
        elseif d:IsA("SurfaceAppearance") then
            local p = d.Parent
            if p and p:IsA("BasePart") then set(p, "Transparency", 1) end
        elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") or d:IsA("PointLight") then set(d, "Enabled", false)
        elseif d:IsA("BasePart") then
            if BASIC[d.Name] and not d:FindFirstAncestorOfClass("Accessory") then
                if d.Name ~= "HumanoidRootPart" then
                    set(d, "Color", GRAY) set(d, "Material", Enum.Material.Plastic)
                    if d:IsA("MeshPart") then set(d, "TextureID", "") end
                end
            else
                set(d, "Transparency", 1)
            end
        end
    end
end

-- Roblox's own player list and chat show the name outside the game's UI: hidden while the mode is on.
local coreWas
local function coreGui(hide)
    if hide then
        if coreWas then return end
        coreWas = {}
        for _, t in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat } do
            local ok, on = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, t)
            coreWas[t] = ok and on
            pcall(StarterGui.SetCoreGuiEnabled, StarterGui, t, false)
        end
    elseif coreWas then
        for t, on in coreWas do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, t, on) end
        coreWas = nil
    end
end

local function scanRoot(root)
    if not root then return end
    local ok, list = pcall(root.GetDescendants, root)
    if not ok then return end
    for i, d in list do
        if i % 1500 == 0 then task.wait() if not (alive() and cfg.enable) then return end end
        if d:IsA("TextLabel") or d:IsA("TextButton") then pcall(scrubText, d)
        elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then pcall(scrubImage, d)
        elseif d.Name == "Guild_Frame" and d:IsA("GuiObject") then pcall(set, d, "Visible", false) end -- the whole guild badge in the overhead tag
    end
end

local scanning = false
local function scanAll()
    if scanning or not cfg.enable then return end
    scanning = true
    -- every step re-checks that the mode is still on: switching it off while a pass runs used to let the pass go on and mask everything again after the restore
    local function on() return cfg.enable and alive() end
    pcall(identity)
    if on() then scanRoot(LP.PlayerGui) end
    if on() then pcall(function() scanRoot(game:GetService("CoreGui")) end) end
    for _, n in { "_TOURNAMENT", "_LEADERBOARDS_" } do if on() then scanRoot(workspace:FindFirstChild(n)) end end
    if on() then scanRoot(LP.Character) end
    if on() then pcall(stripCharacter) end
    if on() then coreGui(true) end
    scanning = false
end

local function switchOff() -- waits for a running pass to stop, then puts everything back
    task.spawn(function()
        for _ = 1, 200 do if not scanning then break end task.wait(0.05) end
        if cfg.enable then return end -- switched on again in the meantime
        restoreAll()
        coreGui(false)
    end)
end

function Anon.set(on)
    cfg.enable = on and true or false
    Core.save_config()
    if cfg.enable then
        who = nil
        task.spawn(scanAll)
    else
        switchOff()
    end
end

if cfg.enable or Hub.UI then
    -- New interface pieces (a window being opened clones its rows) are scrubbed at once, before the next frame is drawn; a click triggers a full pass a moment later.
    local function added(d)
        if not cfg.enable then return end
        if d:IsA("TextLabel") or d:IsA("TextButton") then pcall(scrubText, d)
        elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then pcall(scrubImage, d) end
    end
    table.insert(Hub.connections, LP.PlayerGui.DescendantAdded:Connect(added))
    pcall(function() table.insert(Hub.connections, game:GetService("CoreGui").DescendantAdded:Connect(added)) end)
    table.insert(Hub.connections, LP.CharacterAdded:Connect(function() task.delay(1, function() if cfg.enable then pcall(stripCharacter) end end) end))
    local pending = false
    table.insert(Hub.connections, UIS.InputBegan:Connect(function(input)
        if cfg.enable and not pending and input.UserInputType == Enum.UserInputType.MouseButton1 then
            pending = true
            task.delay(0.2, function() pending = false scanAll() end)
        end
    end))
    task.spawn(function()
        while alive() do
            if cfg.enable then scanAll() end
            task.wait(1)
        end
        restoreAll()
        coreGui(false)
    end)
end
table.insert(Hub.connections, { Disconnect = function() restoreAll() coreGui(false) end })

local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs and Tabs.Misc then
    local box = Tabs.Misc:AddRightGroupbox("Anonymous Mode", "eye-off")
    box:AddToggle("AnonEnable", { Text = "Anonymous Mode", Tooltip = "Hides who you are on this screen, for recording: your name and level become placeholders, the title shows the Zeno Hub Discord invite, the guild and avatar pictures disappear, currency numbers are scrambled, your character is stripped to one plain colour, and the Roblox player list and chat are hidden. Only what you see changes.", Default = cfg.enable, Callback = function(v) Anon.set(v) end })
    box:AddInput("AnonName", { Text = "Placeholder Name", Tooltip = "Shown instead of your name and username.", Default = cfg.name, Placeholder = "Zeno Hub", Finished = true, Callback = function(v)
        cfg.name = (v and v ~= "") and v or "Zeno Hub"
        Core.save_config()
        if cfg.enable then restoreAll() who = nil task.spawn(scanAll) end
    end })
end

return Anon
