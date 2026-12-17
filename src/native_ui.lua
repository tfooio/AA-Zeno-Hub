-- Native UI (2026-12-03): the hub window drawn from the game's own Settings window (PlayerGui.settings_new) instead of Obsidian.
-- It implements the part of Obsidian's API the modules use (Window:AddTab, Groupboxes / Tabboxes, Toggle, Slider, Dropdown, Input, Button, Label,
-- Divider, KeyPicker, AddUIPassthrough, Library:Notify ...) so no module changes. ui.lua falls back to Obsidian when this errors.
-- Looks come from the clones: Outer (frame, title bar, close button), Configuration.ToggleSetting / SliderSetting / ExtraSetting (rows), and the
-- HUD's own left button column (launcher). UNVERIFIED on other places than the lobby; the game rebuilds its UI on some places, hence the watchers.
local Hub = ...
local Core = Hub.Core
local env = getgenv()
local Players, UIS, TS = game:GetService("Players"), game:GetService("UserInputService"), game:GetService("TweenService")
local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local function alive() return env.ZenoHub == Hub end

-- The game's Settings window is the source of every piece; it exists a moment after the place loads.
local SN
-- 30 s, not 10: a dungeon room (place 14229839966) had no settings_new for over 10 s after the load (log 2026-12-03 20:35, "using Obsidian"), and the fallback lasts the whole visit.
for _ = 1, 120 do
    SN = PG:FindFirstChild("settings_new")
    if SN and SN:FindFirstChild("Outer") and SN.Outer:FindFirstChild("Inner") then break end
    task.wait(0.25)
end
assert(SN and SN:FindFirstChild("Outer"), "native_ui: settings_new not found")
local CFG = SN.Outer.Inner.SettingsList.Configuration
local T = { toggle = CFG.ToggleSetting, slider = CFG.SliderSetting, extra = CFG.ExtraSetting }

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local FONT_MED = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Medium)
-- Theme presets (2026-12-16 template): Zeno Purple (default, AA Collection banner), Stadium Crimson/Gold, AA Classic Gold/Navy.
local THEMES = {
    ["Zeno Purple"] = {
        bg = Color3.fromHex("0d0b14"), sidebar = Color3.fromHex("110d1b"), panel = Color3.fromHex("171225"), row = Color3.fromHex("211a33"),
        line = Color3.fromHex("0a0810"), grey = Color3.fromHex("32284a"),
        on = Color3.fromHex("00e858"), off = Color3.fromHex("641010"), text = Color3.new(1, 1, 1), dim = Color3.fromHex("b8b0cc"),
        risky = Color3.fromHex("c62828"), risky1 = Color3.fromRGB(255, 82, 82), risky2 = Color3.fromRGB(183, 28, 28),
        p1 = Color3.fromRGB(184, 107, 255), p2 = Color3.fromRGB(108, 36, 210), pDark = Color3.fromRGB(48, 22, 92), pLine = Color3.fromRGB(224, 186, 255),
        bodyTop = Color3.fromRGB(27, 19, 43), bodyBot = Color3.fromRGB(13, 11, 20),
        btn1 = Color3.fromRGB(92, 124, 250), btn2 = Color3.fromRGB(54, 79, 199),
        drop1 = Color3.fromRGB(48, 40, 72), drop2 = Color3.fromRGB(26, 21, 41),
        titleStroke = Color3.fromRGB(40, 0, 80),
    },
    ["Stadium Crimson"] = {
        bg = Color3.fromHex("0c0a0e"), sidebar = Color3.fromHex("130d10"), panel = Color3.fromHex("1a1217"), row = Color3.fromHex("261a21"),
        line = Color3.fromHex("0a0608"), grey = Color3.fromHex("442832"),
        on = Color3.fromHex("00e858"), off = Color3.fromHex("641010"), text = Color3.new(1, 1, 1), dim = Color3.fromHex("ccb0b8"),
        risky = Color3.fromHex("c62828"), risky1 = Color3.fromRGB(255, 82, 82), risky2 = Color3.fromRGB(183, 28, 28),
        p1 = Color3.fromRGB(239, 68, 68), p2 = Color3.fromRGB(153, 27, 27), pDark = Color3.fromRGB(88, 16, 28), pLine = Color3.fromRGB(253, 230, 138),
        bodyTop = Color3.fromRGB(29, 18, 22), bodyBot = Color3.fromRGB(12, 10, 14),
        btn1 = Color3.fromRGB(245, 158, 11), btn2 = Color3.fromRGB(180, 83, 9),
        drop1 = Color3.fromRGB(58, 36, 46), drop2 = Color3.fromRGB(30, 18, 24),
        titleStroke = Color3.fromRGB(68, 8, 12),
    },
    ["AA Classic Gold"] = {
        bg = Color3.fromHex("0a0e1a"), sidebar = Color3.fromHex("0d1324"), panel = Color3.fromHex("141d36"), row = Color3.fromHex("1d2848"),
        line = Color3.fromHex("070a14"), grey = Color3.fromHex("2b3c68"),
        on = Color3.fromHex("00e858"), off = Color3.fromHex("641010"), text = Color3.new(1, 1, 1), dim = Color3.fromHex("b2c0dc"),
        risky = Color3.fromHex("c62828"), risky1 = Color3.fromRGB(255, 82, 82), risky2 = Color3.fromRGB(183, 28, 28),
        p1 = Color3.fromRGB(250, 204, 21), p2 = Color3.fromRGB(217, 119, 6), pDark = Color3.fromRGB(29, 78, 216), pLine = Color3.fromRGB(254, 240, 138),
        bodyTop = Color3.fromRGB(19, 27, 49), bodyBot = Color3.fromRGB(10, 14, 26),
        btn1 = Color3.fromRGB(59, 130, 246), btn2 = Color3.fromRGB(29, 78, 216),
        drop1 = Color3.fromRGB(38, 52, 92), drop2 = Color3.fromRGB(20, 29, 54),
        titleStroke = Color3.fromRGB(72, 42, 0),
    },
}
local themeName = (Core.config.ui and THEMES[Core.config.ui.theme]) and Core.config.ui.theme or "Zeno Purple"
local C = THEMES[themeName]

-- Verified native AA icon asset IDs (from PlayerGui.LeftUI_test.Buttons & items, 2026-12-16)
local TAB_ICONS = {
    ["Stadium"]      = "rbxassetid://85224815436524", -- Stadium Shop / Arena
    ["Auto Play"]    = "rbxassetid://82634775887645", -- Play
    ["Macro"]        = "rbxassetid://100082807370629", -- List
    ["Dungeon"]      = "rbxassetid://116933489417523", -- Dungeon
    ["Summer"]       = "rbxassetid://102811640779299", -- Star/Shiny
    ["Misty"]        = "rbxassetid://134106316084943", -- Event
    ["Halloween"]    = "rbxassetid://125056716364172", -- Event
    ["Lobby"]        = "rbxassetid://109836798518962", -- Store/Lobby
    ["Joiner"]       = "rbxassetid://97384838667383", -- Servers
    ["Units"]        = "rbxassetid://117774993156931", -- Units
    ["Game"]         = "rbxassetid://118139639656698", -- Summon/Game
    ["Webhook"]      = "rbxassetid://102567798639802", -- Trade/Send
    ["Misc"]         = "rbxassetid://82420156250500", -- Items
    ["Info"]         = "rbxassetid://110817000724077", -- Search/Info
    ["Settings"]     = "rbxassetid://85179001780358", -- Settings/Lock
}
-- Sidebar grouping: PLAY / EVENTS / HUB (LayoutOrder keeps tabs cleanly grouped without changing ui.lua)
local TAB_ORDER = {
    ["Stadium"] = 11, ["Auto Play"] = 12, ["Macro"] = 13, ["Dungeon"] = 14,
    ["Summer"] = 21, ["Misty"] = 22, ["Halloween"] = 23,
    ["Lobby"] = 31, ["Joiner"] = 32, ["Units"] = 33, ["Game"] = 34, ["Webhook"] = 35,
    ["Misc"] = 36, ["Info"] = 37, ["Settings"] = 38,
}

local Library = { Options = {}, Toggles = {}, Unloaded = false, IsMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled, Native = true }
Library.Scheme = { BackgroundColor = C.bg, MainColor = C.row, OutlineColor = C.grey, AccentColor = C.on, FontColor = C.text, Font = FONT }
local unloadFns = {}
function Library:OnUnload(fn) table.insert(unloadFns, fn) end

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in props do o[k] = v end
    o.Parent = parent
    return o
end
local function corner(o, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) end
local function stroke(o, col, th) return new("UIStroke", { Color = col or C.line, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end
local function label(parent, props)
    props.BackgroundTransparency = 1
    props.FontFace = props.FontFace or FONT
    props.TextColor3 = props.TextColor3 or C.text
    props.TextSize = props.TextSize or 15
    return new("TextLabel", props, parent)
end
local function strip(o, names) for _, n in names do local c = o:FindFirstChild(n) if c then c:Destroy() end end end
-- the game's signature: white text with a black outline (returns the label for chaining)
local function outline(l, th) new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = th or 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, l) return l end
local function gradient(o, a, b, rot) return new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 }, o) end

-- The game's own spring (also used for the window slide); without it the buttons simply tween.
local okS, Spring = pcall(function() return require(game:GetService("ReplicatedStorage").imported.SpringModule) end)
if not okS then Spring = nil end
-- Button bounce, copied from GUIService.setup_button_full: hover grows (0.075 s), press shrinks, release springs back to 1 with an overshoot.
-- p: { big, small, damping } -- the game's list buttons use 1.02 / 0.95 / 0.8, normal buttons 1.05 / 0.85 / 0.45 (leave) and 0.3 (click).
local function bounce(btn, p)
    p = p or {}
    local us = btn:FindFirstChildOfClass("UIScale") or new("UIScale", { Scale = 1 }, btn)
    local function to(s) TS:Create(us, TweenInfo.new(0.075, Enum.EasingStyle.Quad), { Scale = s }):Play() end
    local function back(d, f)
        if Spring then pcall(Spring.target, us, d, f, { Scale = 1 }) else to(1) end
    end
    local function stop() if Spring then pcall(Spring.stop, us, "Scale") end end
    btn.MouseEnter:Connect(function() stop() to(p.big or 1.05) end)
    btn.MouseButton1Down:Connect(function() stop() us.Scale = 1 to(p.small or 0.85) end)
    btn.MouseLeave:Connect(function() back(p.damping or 0.45, 3.8) end)
    btn.MouseButton1Up:Connect(function() back(p.damping or 0.3, 5) end)
end
local LIST = { big = 1.02, small = 0.95, damping = 0.8 }

-- ---- the window --------------------------------------------------------------------------------------------------------------------------------
-- DisplayOrder 105: above AA's Minimap (99), GUIFX (100), MessageGui (101) so warnings/skulls don't draw over Zeno Hub, below NotificationWindows (1000).
local gui = new("ScreenGui", { Name = "ZenoWindow", DisplayOrder = 105, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, Enabled = false }, PG)
Library.ScreenGui = gui

local SIZE = Vector2.new(880, 580)
local shell = SN.Outer:Clone()
shell.Name = "Shell"
strip(shell, { "UISizeConstraint", "UIAspectRatioConstraint" })
shell.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
shell.AnchorPoint, shell.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
shell.Title.Title.Text = "Zeno Hub"
shell.Inner:ClearAllChildren()
shell.Parent = gui
local inner = shell.Inner
corner(inner, 10)
inner.ClipsDescendants = false -- the game's Inner clips: a dropdown popup reaching below the window was cut off (user, 2026-12-04)
local close = shell.Title.Close
bounce(close)

-- Look (2026-12-04, user: "our current UI is boring ... take pieces from all the UI frames, mix it up, change colors, add glow"): the gold banner of the
-- game's Collection / Store windows in Zeno purple over the Settings body, a purple glow and border, outlined text. Any failure leaves the plain window.
local glowTpl = shell:FindFirstChild("EvolvedGlow")
local glowHolder
pcall(function()
    -- glow: stacked rounded frames, each a little bigger and fainter (the game's halo image drew a hard line off the edge here)
    local g = shell:FindFirstChild("EvolvedGlow")
    if g then g.Visible = false end
    -- a child draws above its parent, so the layers live in a holder beside the shell (fitWindow keeps its size in step)
    glowHolder = new("Frame", { Name = "GlowHolder", BackgroundTransparency = 1, AnchorPoint = shell.AnchorPoint, Position = shell.Position, Size = shell.Size, ZIndex = 0 }, gui)
    for i, l in { { 34, 0.94 }, { 24, 0.88 }, { 15, 0.78 }, { 7, 0.62 } } do
        local f = new("Frame", { Name = "Glow" .. i, BackgroundColor3 = C.p1, BackgroundTransparency = l[2], BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, l[1] * 2, 1, l[1] * 2) }, glowHolder)
        corner(f, 12 + l[1])
    end
    local st = shell:FindFirstChildWhichIsA("UIStroke")
    if st then
        st.Color, st.StrokeSizingMode, st.Thickness = C.pLine, Enum.StrokeSizingMode.FixedSize, 2
        gradient(st, C.pLine, C.p2, 90)
    end
    local grid = PG:WaitForChild("collection", 5):WaitForChild("grid", 5)
    local banner = grid.Banner:Clone()
    for _, d in banner:GetDescendants() do if d:IsA("LuaSourceContainer") then d:Destroy() end end
    strip(banner, { "SearchItem", "MoreFilters", "SortDropdown" })
    banner.Name, banner.ZIndex = "ZenoBanner", 0
    banner.AnchorPoint, banner.Position, banner.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.02), UDim2.fromScale(1.02, 0.175)
    local ttl = banner.Title
    ttl.Visible, ttl.Text, ttl.AnchorPoint, ttl.Position, ttl.Size = true, "Zeno Hub", Vector2.new(0, 0.5), UDim2.fromScale(0.055, 0.5), UDim2.fromScale(0.35, 0.6)
    ttl.TextXAlignment = Enum.TextXAlignment.Left
    local ts = ttl:FindFirstChildWhichIsA("UIStroke")
    if ts then ts.Color = C.titleStroke end
    if banner:FindFirstChild("TitleImage") then banner.TitleImage.Visible = false end
    -- gold -> theme color: the banner's own gradient, its glow strip and the halftone overlay
    banner.ImageColor3 = Color3.new(1, 1, 1) -- the image is tinted yellow in the game and would turn purple to brown
    local bg = banner:FindFirstChildWhichIsA("UIGradient")
    if bg then bg.Color = ColorSequence.new(C.p1, C.p2) end
    local deco = banner:FindFirstChild("BannerDecoGlow")
    if deco then
        deco.ImageColor3 = C.pLine
        local dg = deco:FindFirstChildWhichIsA("UIGradient")
        if dg then dg.Color = ColorSequence.new(C.pLine, C.p1) end
    end
    local ht = banner:FindFirstChild("BannerDecoHT")
    local hg = ht and ht:FindFirstChildWhichIsA("UIGradient")
    if hg then hg.Color = ColorSequence.new(Color3.new(1, 1, 1)) end
    -- Docked live status pill in the banner's right half (clean, never collides with title)
    local statPill = new("Frame", { Name = "StatusPill", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -68, 0.52, 0), Size = UDim2.fromOffset(300, 30),
        BackgroundColor3 = Color3.fromRGB(10, 8, 16), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 4 }, banner)
    corner(statPill, 10) stroke(statPill, Color3.new(0, 0, 0), 2)
    local dot = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = C.on, BorderSizePixel = 0, ZIndex = 5 }, statPill)
    corner(dot, 9) stroke(dot, Color3.new(0, 0, 0), 1.5)
    local statLbl = outline(label(statPill, { Name = "Text", Position = UDim2.fromOffset(25, 0), Size = UDim2.new(1, -32, 1, 0), Text = "Zeno Hub • " .. (Hub.mode == "lobby" and "Lobby" or "Match"),
        TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5 }), 1.2)
    task.spawn(function()
        while alive() and not Library.Unloaded do
            pcall(function()
                if Hub.mode == "lobby" then
                    local a = Hub.Game and Hub.Game.loader and Hub.Game.loader().IsArenaLobby
                    statLbl.Text = (a and "Stadium Lobby" or "Main Lobby") .. "  •  Ready"
                else
                    local w = workspace:FindFirstChild("_wave_num")
                    local wn = w and w.Value or 0
                    local a = workspace:FindFirstChild("_arena")
                    if a then
                        local mv = tonumber(LP:GetAttribute("_arena_moves")) or 0
                        statLbl.Text = ("Stadium  •  Wave %d  •  %d Moves"):format(wn, mv)
                    else
                        statLbl.Text = ("In Match  •  Wave %d"):format(wn)
                    end
                end
            end)
            task.wait(2)
        end
    end)
    banner.Parent = shell
    shell.Title.Title.Visible = false
    shell.Title.BackgroundTransparency = 1
    -- the red X sits on the banner's right end; the body starts below the banner
    shell.Title.Close.Position = UDim2.new(1.0, 6, 0.5, -4)
    inner.Position, inner.Size = UDim2.fromScale(0.5, 0.565), UDim2.fromScale(0.95, 0.85)
    -- themed body gradient instead of flat black
    inner.BackgroundColor3 = Color3.new(1, 1, 1)
    gradient(inner, C.bodyTop, C.bodyBot, 90)
end)

-- The game's own button animation (GUIService.setup_button_full): UIScale 1.05 on hover, 0.85 on press, spring back. Its logic lives in client
-- modules that only act on the original buttons, so the clones repeat it. Returns the button's UIScale and the helpers the launcher reuses.
local spring
pcall(function() spring = require(game:GetService("ReplicatedStorage").imported.SpringModule) end)
local function springTo(sc, damp, speed, v)
    if spring then pcall(spring.target, sc, damp, speed, { Scale = v })
    else TS:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = v }):Play() end
end
local function stopSpring(sc) if spring then pcall(spring.stop, sc, "Scale") end end
local function tweenTo(sc, v) stopSpring(sc); TS:Create(sc, TweenInfo.new(0.075, Enum.EasingStyle.Quad), { Scale = v }):Play() end
local function animateButton(b)
    local bs = b:FindFirstChildWhichIsA("UIScale") or new("UIScale", { Scale = 1 }, b)
    b.MouseEnter:Connect(function() tweenTo(bs, 1.05) end)
    b.MouseButton1Down:Connect(function() stopSpring(bs); bs.Scale = 1; tweenTo(bs, 0.85) end)
    b.MouseLeave:Connect(function() springTo(bs, 0.45, 3.8, 1) end)
    b.MouseButton1Click:Connect(function() springTo(bs, 0.3, 5, 1) end)
    return bs
end
animateButton(close)

-- Everything inside the window is drawn in "content" units (880x580 at scale 1); content is scaled with the screen height, so the text is as
-- big as the game's own on a large monitor. Popups and the tooltip live in content too (they may reach outside the window).
local content = new("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, inner)
local scale = new("UIScale", { Scale = 1 }, content)
local function fitWindow()
    local v = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local s = math.clamp(v.Y / 800, 0.8, 2)
    scale.Scale = s
    content.Size = UDim2.fromScale(1, 1) -- inner is a fraction of the shell: the shell itself is sized in screen pixels
    local w, h = math.min(SIZE.X * s, v.X - 40), math.min(SIZE.Y * s, v.Y - 60)
    shell.Size = UDim2.fromOffset(w, h)
    if glowHolder then glowHolder.Size = shell.Size end
    content.Size = UDim2.fromOffset(w * inner.Size.X.Scale / s, h * inner.Size.Y.Scale / s)
end
fitWindow()
if workspace.CurrentCamera then workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitWindow) end
-- screen pixels -> content units (for popups and the tooltip)
local function toContent(p) return (p - content.AbsolutePosition) / scale.Scale end

-- The window is not draggable (like the game's own windows); fitWindow keeps it centered.

local sidebar = new("ScrollingFrame", { Name = "Tabs", BackgroundColor3 = C.sidebar, BorderSizePixel = 0, Size = UDim2.new(0, 160, 1, -10), Position = UDim2.fromOffset(5, 5),
    ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, content)
corner(sidebar, 10) stroke(sidebar, Color3.new(0, 0, 0), 2)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, sidebar)
new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, sidebar)
for _, grp in { { 10, "PLAY" }, { 20, "EVENTS" }, { 30, "HUB" } } do
    local hdr = label(sidebar, { LayoutOrder = grp[1], Size = UDim2.new(1, 0, 0, 16), Text = grp[2], TextSize = 11, TextColor3 = C.pLine, TextXAlignment = Enum.TextXAlignment.Left })
    new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, grp[1] > 10 and 3 or 0) }, hdr)
end
local body = new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.new(1, -175, 1, -10), Position = UDim2.fromOffset(170, 5) }, content)

-- ---- tooltip (one shared label that follows the pointer) --------------------------------------------------------------------------------------------
local tip = new("TextLabel", { Visible = false, ZIndex = 200, BackgroundColor3 = C.bg, TextColor3 = C.text, FontFace = FONT_MED, TextSize = 13, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.XY,
    Size = UDim2.fromOffset(0, 0), TextXAlignment = Enum.TextXAlignment.Left, BorderSizePixel = 0 }, content)
corner(tip, 6) stroke(tip, C.grey)
new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, tip)
new("UISizeConstraint", { MaxSize = Vector2.new(320, 400) }, tip)
local tipFor
local function hint(o, text)
    if not text or text == "" then return end
    o.MouseEnter:Connect(function() tipFor = o tip.Text = text tip.Visible = true end)
    o.MouseLeave:Connect(function() if tipFor == o then tip.Visible = false end end)
end
UIS.InputChanged:Connect(function(i)
    if tip.Visible and i.UserInputType == Enum.UserInputType.MouseMovement then
        local p = toContent(Vector2.new(i.Position.X, i.Position.Y))
        tip.Position = UDim2.fromOffset(p.X + 14, p.Y + 6)
    end
end)

-- ---- widget base: a row cloned from the game's templates --------------------------------------------------------------------------------------------
local ROW_H = 34
local function baseRow(tpl, box, text)
    local r = tpl:Clone()
    strip(r, { "UIAspectRatioConstraint", "Desc" })
    r.AnchorPoint, r.Position, r.Size = Vector2.zero, UDim2.new(), UDim2.new(1, 0, 0, ROW_H)
    r.BackgroundColor3 = C.row
    r.BackgroundTransparency = 0
    for _, st in r:GetChildren() do if st:IsA("UIStroke") then st:Destroy() end end
    corner(r, 8) stroke(r, Color3.fromRGB(8, 6, 12), 1.5)
    r.LayoutOrder = box:_order()
    local t = r.Title
    t.AnchorPoint, t.Position, t.Size = Vector2.new(0, 0.5), UDim2.new(0, 10, 0.5, 0), UDim2.new(0.55, -10, 1, -6)
    t.Text, t.TextScaled, t.TextWrapped, t.TextXAlignment = text or "", true, true, Enum.TextXAlignment.Left
    outline(t, 1.2)
    new("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 8 }, t)
    r.Parent = box.Body
    return r
end

local function attach(box, obj, id)
    if id then
        if obj.Type == "Toggle" then Library.Toggles[id] = obj end
        Library.Options[id] = obj
    end
    obj.Box = box
    return obj
end

-- Every widget object: :SetVisible, :SetText, :SetValue, :OnChanged, .Value
local function common(o, row)
    o.Row = row
    function o:SetVisible(v) row.Visible = v and true or false if o.Box then o.Box:_fit() end end
    function o:OnChanged(fn) o._changed = fn end
    function o:_fire()
        if o._cb then task.spawn(o._cb, o.Value) end
        if o._changed then task.spawn(o._changed, o.Value) end
    end
    return o
end

-- ---- Toggle -------------------------------------------------------------------------------------------------------------------------------------
local function addToggle(box, id, o)
    local row = baseRow(T.toggle, box, o.Text)
    local btn = row.SettingButton
    local knob = btn.ImageButtonCircle
    btn.AnchorPoint, btn.Position, btn.Size = Vector2.new(1, 0.5), UDim2.new(1, -10, 0.5, 0), UDim2.fromOffset(42, 22)
    stroke(btn, Color3.new(0, 0, 0), 2)
    knob.AnchorPoint, knob.Size = Vector2.new(0.5, 0.5), UDim2.fromOffset(16, 16)
    stroke(knob, Color3.new(0, 0, 0), 1.5)
    local tGlow = new("Frame", { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 6, 1, 6),
        BackgroundColor3 = C.on, BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = 0, Visible = false }, btn)
    corner(tGlow, 12)
    local obj = common({ Type = "Toggle", Value = false, Text = o.Text, _cb = o.Callback }, row)
    local function draw(instant)
        local on = obj.Value
        local pos = on and UDim2.new(1, -11, 0.5, 0) or UDim2.new(0, 11, 0.5, 0)
        if o.Risky and on then btn.BackgroundColor3 = C.risky else btn.BackgroundColor3 = on and C.on or C.off end
        tGlow.Visible = on
        tGlow.BackgroundColor3 = (o.Risky and on) and C.risky or C.on
        knob.BackgroundColor3 = on and C.text or Color3.fromHex("a0a0a0")
        if instant then knob.Position = pos else TS:Create(knob, TweenInfo.new(0.12), { Position = pos }):Play() end
    end
    function obj:SetValue(v, quiet)
        v = v and true or false
        if obj.Value == v then return end
        obj.Value = v
        draw()
        if not quiet then obj:_fire() end
    end
    function obj:SetText(t) obj.Text = t row.Title.Text = t end
    obj.Value = o.Default and true or false
    draw(true)
    -- The knob is an ImageButton on top of the pill (the game wires its clicks to the knob), so a click that lands on it never reaches the pill.
    -- The knob moves under the cursor on every toggle, which is why spam clicks sometimes did nothing.
    local function click() obj:SetValue(not obj.Value) end
    btn.MouseButton1Click:Connect(click)
    if knob:IsA("GuiButton") then knob.MouseButton1Click:Connect(click) end
    hint(row, o.Tooltip)
    if o.Disabled then btn.Active = false end
    return attach(box, obj, id)
end

-- ---- Slider -------------------------------------------------------------------------------------------------------------------------------------
local function addSlider(box, id, o)
    local row = baseRow(T.slider, box, o.Text)
    local sb = row.SliderBar
    sb.AnchorPoint, sb.Position, sb.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.new(0.45, 0, 1, -4)
    local bar = sb.Bar
    strip(bar, { "UIAspectRatioConstraint" })
    bar.AnchorPoint, bar.Position, bar.Size = Vector2.new(0, 0.5), UDim2.new(0, 4, 0.5, 0), UDim2.new(1, -62, 0, 8)
    local knob, fill = bar.UICircle, bar.BarColor
    strip(knob, { "UIAspectRatioConstraint" })
    knob.Size, knob.AnchorPoint = UDim2.fromOffset(14, 14), Vector2.new(0.5, 0.5)
    -- the value is a box: click it and type the number you want (user, 2026-12-04); the slider still drags
    local val = new("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -2, 0.5, 0), Size = UDim2.new(0, 56, 1, -6), BackgroundTransparency = 1, TextColor3 = C.text, FontFace = FONT,
        TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3, ClearTextOnFocus = false, BorderSizePixel = 0, Text = "" }, sb)
    local min, max, dec = o.Min or 0, o.Max or 100, o.Rounding or 0
    local obj = common({ Type = "Slider", Value = o.Default or min, Min = min, Max = max, Text = o.Text, _cb = o.Callback }, row)
    local function fmt(v)
        local s = dec > 0 and string.format("%." .. dec .. "f", v) or tostring(math.floor(v + 0.5))
        local sfx = o.Suffix or ""
        if o.Compact then return s end
        return s .. sfx
    end
    local function draw()
        local f = max > min and math.clamp((obj.Value - min) / (max - min), 0, 1) or 0
        fill.Size = UDim2.new(f, 0, 1, 0)
        knob.Position = UDim2.new(f, 0, 0.5, 0)
        val.Text = fmt(obj.Value)
    end
    local function clampRound(v)
        v = math.clamp(v, obj.Min, obj.Max)
        local p = 10 ^ dec
        return math.floor(v * p + 0.5) / p
    end
    function obj:SetValue(v, quiet)
        v = clampRound(tonumber(v) or obj.Min)
        if v == obj.Value then draw() return end
        obj.Value = v
        draw()
        if not quiet then obj:_fire() end
    end
    function obj:SetMax(m) obj.Max = m max = m obj.Value = clampRound(obj.Value) draw() end
    function obj:SetMin(m) obj.Min = m min = m obj.Value = clampRound(obj.Value) draw() end
    function obj:SetText(t) obj.Text = t row.Title.Text = t end
    obj.Value = clampRound(obj.Value)
    draw()
    local dragging
    local function setFromX(x)
        local w = bar.AbsoluteSize.X
        if w <= 0 then return end
        obj:SetValue(obj.Min + (obj.Max - obj.Min) * math.clamp((x - bar.AbsolutePosition.X) / w, 0, 1))
    end
    sb.InputBegan:Connect(function(i)
        if i.Position.X >= val.AbsolutePosition.X then return end -- a click on the value box is for typing
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true setFromX(i.Position.X) end
    end)
    val.Focused:Connect(function() val.Text = tostring(obj.Value) end)
    val.FocusLost:Connect(function()
        local n = tonumber((val.Text:gsub("[^%d%.%-]", "")))
        if n then obj:SetValue(n) end
        draw() -- back to the formatted value (also when the text was not a number)
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setFromX(i.Position.X) end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
    hint(row, o.Tooltip)
    return attach(box, obj, id)
end

-- ---- Dropdown (single, Multi, Searchable) ---------------------------------------------------------------------------------------------------------------
local popup -- the open popup, closed by a click anywhere else
local function closePopup() if popup then popup.Destroy() popup = nil end end
local blocker = new("TextButton", { Name = "Blocker", Visible = false, Text = "", BackgroundTransparency = 1, Size = UDim2.fromOffset(8000, 8000), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), ZIndex = 90, AutoButtonColor = false }, content)
blocker.MouseButton1Click:Connect(closePopup)
blocker.MouseButton2Click:Connect(closePopup)

local function addDropdown(box, id, o)
    local row = baseRow(T.extra, box, o.Text)
    local btn = row.SettingButton
    btn.AnchorPoint, btn.Position, btn.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.new(0.45, 0, 1, -8)
    strip(btn, { "Click" })
    btn.BackgroundColor3 = Color3.new(1, 1, 1)
    corner(btn, 7) stroke(btn, Color3.new(0, 0, 0), 2) gradient(btn, C.drop1, C.drop2, 90)
    new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.85, BorderSizePixel = 0, Size = UDim2.new(1, -4, 0, 2), Position = UDim2.fromOffset(2, 1), ZIndex = 2 }, btn)
    local txt = outline(label(btn, { Size = UDim2.new(1, -22, 1, 0), Position = UDim2.fromOffset(8, 0), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3 }), 1.1)
    label(btn, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(12, 12), Text = "v", TextSize = 11, TextColor3 = C.pLine, ZIndex = 3 })
    local obj = common({ Type = "Dropdown", Values = o.Values or {}, Multi = o.Multi and true or false, Text = o.Text, _cb = o.Callback, AllowNull = o.AllowNull }, row)
    obj.Value = obj.Multi and {} or nil

    local function has(list, v) for _, x in list do if x == v then return true end end return false end
    local function summary()
        if obj.Multi then
            local names = {}
            for _, v in obj.Values do if obj.Value[v] then table.insert(names, tostring(v)) end end
            return #names == 0 and "None" or table.concat(names, ", ")
        end
        return obj.Value ~= nil and tostring(obj.Value) or "None"
    end
    local function draw() txt.Text = summary() end
    local function norm(v)
        if obj.Multi then
            local t = {}
            if type(v) == "table" then
                for k, x in v do
                    if type(k) == "number" then t[x] = true elseif x then t[k] = true end
                end
            end
            return t
        end
        if type(v) == "number" and obj.Values[v] ~= nil and not has(obj.Values, v) then return obj.Values[v] end
        if v ~= nil and not has(obj.Values, v) then return nil end
        return v
    end
    function obj:SetValue(v, quiet)
        obj.Value = norm(v)
        if not obj.Multi and obj.Value == nil and not obj.AllowNull and #obj.Values > 0 then obj.Value = obj.Values[1] end
        draw()
        if not quiet then obj:_fire() end
    end
    function obj:SetValues(list)
        obj.Values = list or {}
        -- keep what is still in the list
        if obj.Multi then
            local keep = {}
            for k, on in obj.Value do if on and has(obj.Values, k) then keep[k] = true end end
            obj.Value = keep
        elseif obj.Value ~= nil and not has(obj.Values, obj.Value) then
            obj.Value = (not obj.AllowNull and #obj.Values > 0) and obj.Values[1] or nil
        end
        draw()
    end
    function obj:SetText(t) obj.Text = t row.Title.Text = t end

    -- initial value: Default is a name, an index, or (Multi) a list / set
    local d = o.Default
    if obj.Multi then obj.Value = norm(d)
    else
        if type(d) == "number" and obj.Values[d] ~= nil then d = obj.Values[d] end
        obj.Value = has(obj.Values, d) and d or ((not obj.AllowNull and obj.Values[1]) or nil)
    end
    draw()

    local function open()
        closePopup()
        tip.Visible = false -- the tooltip of the row would sit on top of the list
        local rows = {}
        local h = math.min(#obj.Values * 28 + (o.Searchable and 34 or 0) + 8, 260)
        local sc = scale.Scale
        local pos = toContent(btn.AbsolutePosition)
        local bw, bh = btn.AbsoluteSize.X / sc, btn.AbsoluteSize.Y / sc
        local w = math.max(bw, 200)
        local y = pos.Y + bh + 4
        local top, bottom = toContent(gui.AbsolutePosition), toContent(gui.AbsolutePosition + gui.AbsoluteSize)
        -- the side with more room wins and the list shrinks to fit it (the last rows ran off the screen); 24 at the bottom, not 8: the top bar inset makes the gui edge unreliable
        local below, above = bottom.Y - 24 - y, pos.Y - 4 - (top.Y + 8)
        if h > below then
            if above > below then h = math.min(h, above) y = pos.Y - h - 4 else h = math.max(60, below) end
        end
        local x = math.min(pos.X + bw - w, bottom.X - w - 8)
        local pop = new("Frame", { ZIndex = 100, BackgroundColor3 = C.bg, Position = UDim2.fromOffset(math.max(x, top.X + 8), y), Size = UDim2.fromOffset(w, h) }, content)
        corner(pop, 8) stroke(pop, C.grey)
        blocker.Visible = true
        popup = { Destroy = function() pop:Destroy() blocker.Visible = false end }
        local top = 4
        local search
        if o.Searchable then
            search = new("TextBox", { ZIndex = 101, Position = UDim2.fromOffset(6, 5), Size = UDim2.new(1, -12, 0, 26), BackgroundColor3 = C.row, TextColor3 = C.text, FontFace = FONT_MED, TextSize = 14,
                PlaceholderText = "Search...", PlaceholderColor3 = C.dim, Text = "", ClearTextOnFocus = false, BorderSizePixel = 0, TextXAlignment = Enum.TextXAlignment.Left }, pop)
            corner(search, 6)
            new("UIPadding", { PaddingLeft = UDim.new(0, 8) }, search)
            top = 38
        end
        local list = new("ScrollingFrame", { ZIndex = 101, Position = UDim2.fromOffset(4, top), Size = UDim2.new(1, -8, 1, -top - 4), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new() }, pop)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        local function mark(b, v)
            local on = obj.Multi and obj.Value[v] or (not obj.Multi and obj.Value == v)
            b.BackgroundColor3 = on and C.grey or C.row
            b.Check.Visible = on and true or false
        end
        for i, v in obj.Values do
            local b = new("TextButton", { ZIndex = 102, LayoutOrder = i, Size = UDim2.new(1, -4, 0, 26), AutoButtonColor = false, Text = "", BackgroundColor3 = C.row, BorderSizePixel = 0 }, list)
            corner(b, 6)
            label(b, { ZIndex = 103, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -30, 1, 0), Text = tostring(v), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
            label(b, { Name = "Check", ZIndex = 103, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(14, 14), Text = "*", TextColor3 = C.on, TextSize = 16 })
            mark(b, v)
            rows[i] = { b = b, v = v }
            b.MouseButton1Click:Connect(function()
                if obj.Multi then
                    obj.Value[v] = (not obj.Value[v]) or nil
                    mark(b, v)
                    draw()
                    obj:_fire()
                else
                    if obj.Value == v and obj.AllowNull then obj.Value = nil else obj.Value = v end
                    draw()
                    obj:_fire()
                    closePopup()
                end
            end)
        end
        if search then
            search:GetPropertyChangedSignal("Text"):Connect(function()
                local q = search.Text:lower()
                for _, r in rows do r.b.Visible = q == "" or tostring(r.v):lower():find(q, 1, true) ~= nil end
            end)
        end
    end
    btn.MouseButton1Click:Connect(open)
    hint(row, o.Tooltip)
    return attach(box, obj, id)
end

-- ---- Input --------------------------------------------------------------------------------------------------------------------------------------
local function addInput(box, id, o)
    local row = baseRow(T.extra, box, o.Text)
    strip(row, { "SettingButton" })
    local tb = new("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0.45, 0, 1, -8), BackgroundColor3 = C.bg, TextColor3 = C.text, FontFace = FONT_MED,
        TextSize = 13, PlaceholderText = o.Placeholder or "", PlaceholderColor3 = C.dim, Text = tostring(o.Default or ""), ClearTextOnFocus = o.ClearTextOnFocus ~= false and false or false,
        BorderSizePixel = 0, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, row)
    corner(tb, 6)
    new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tb)
    local obj = common({ Type = "Input", Value = tb.Text, Text = o.Text, _cb = o.Callback }, row)
    local function accept(t)
        if o.Numeric then t = t:gsub("[^%d%.%-]", "") end
        if o.MaxLength then t = t:sub(1, o.MaxLength) end
        return t
    end
    function obj:SetValue(v, quiet)
        v = accept(tostring(v or ""))
        tb.Text, obj.Value = v, v
        if not quiet then obj:_fire() end
    end
    function obj:SetText(t) obj.Text = t row.Title.Text = t end
    if o.Finished then
        tb.FocusLost:Connect(function() obj.Value = accept(tb.Text) tb.Text = obj.Value obj:_fire() end)
    else
        tb:GetPropertyChangedSignal("Text"):Connect(function() local v = accept(tb.Text) if v ~= tb.Text then tb.Text = v return end obj.Value = v obj:_fire() end)
    end
    hint(row, o.Tooltip)
    return attach(box, obj, id)
end

-- ---- Button -------------------------------------------------------------------------------------------------------------------------------------
local function addButton(box, a, b)
    local o = type(a) == "table" and a or { Text = a, Func = b }
    local row = T.extra:Clone()
    strip(row, { "UIAspectRatioConstraint", "Desc", "SettingButton", "Title" })
    row.BackgroundTransparency = 1
    for _, st in row:GetChildren() do if st:IsA("UIStroke") then st:Destroy() end end
    row.AnchorPoint, row.Position, row.Size, row.LayoutOrder, row.Parent = Vector2.zero, UDim2.new(), UDim2.new(1, 0, 0, ROW_H), box:_order(), box.Body
    local row2
    local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, row)
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, holder)
    new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, holder)
    local obj = { Type = "Button", Text = o.Text, Row = row, Box = box }
    local count = 0
    local function make(spec)
        count += 1
        local bt = new("TextButton", { LayoutOrder = count, AutoButtonColor = false, Text = "", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, 0) }, holder)
        local fill = new("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, bt)
        corner(fill, 7) stroke(fill, Color3.new(0, 0, 0), 2)
        gradient(fill, spec.Risky and C.risky1 or C.btn1, spec.Risky and C.risky2 or C.btn2, 90)
        -- AA glossy top specular highlight
        new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.72, BorderSizePixel = 0, Size = UDim2.new(1, -6, 0, 2), Position = UDim2.fromOffset(3, 1), ZIndex = 2 }, fill)
        local lbl = outline(label(bt, { Name = "Label", Size = UDim2.new(1, -8, 1, -2), Position = UDim2.fromOffset(4, 1), Text = spec.Text, TextSize = 14, TextScaled = true, ZIndex = 3 }), 1.3)
        new("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 8 }, lbl)
        bounce(bt, LIST)
        hint(bt, spec.Tooltip)
        local armed
        bt.MouseButton1Click:Connect(function()
            if spec.DoubleClick then
                if not armed then
                    armed = true
                    local was = lbl.Text
                    lbl.Text = "Click Again"
                    task.delay(2, function() if armed then armed = nil lbl.Text = was end end)
                    return
                end
                armed = nil
                lbl.Text = spec.Text
            end
            local fn = spec.Func or spec.Callback
            if fn then task.spawn(fn) end
        end)
        return bt, lbl
    end
    local bt0, lbl0 = make(o)
    obj.Button = bt0
    function obj:SetText(t) lbl0.Text = t end
    function obj:SetVisible(v) row.Visible = v and true or false box:_fit() end
    function obj:AddButton(a2, b2)
        local s2 = type(a2) == "table" and a2 or { Text = a2, Func = b2 }
        make(s2)
        -- equal widths for the buttons in one row
        for _, c in holder:GetChildren() do if c:IsA("TextButton") then c.Size = UDim2.new(1 / count, -6 * (count - 1) / count, 1, 0) end end
        return obj
    end
    return obj
end

-- ---- Label (+ :AddKeyPicker) ----------------------------------------------------------------------------------------------------------------------------
local function addLabel(box, text, wrap)
    local o = type(text) == "table" and text or { Text = text, DoesWrap = wrap }
    local l = label(box.Body, { LayoutOrder = box:_order(), Text = o.Text or "", TextSize = 14, FontFace = FONT_MED, TextColor3 = C.dim, TextWrapped = true, RichText = true,
        TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
    new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, l)
    local obj = { Type = "Label", Text = o.Text, Row = l, Box = box }
    function obj:SetText(t) obj.Text = t l.Text = t end
    function obj:SetVisible(v) l.Visible = v and true or false box:_fit() end
    -- Label:AddKeyPicker: a small button that waits for a key
    function obj:AddKeyPicker(id, ko)
        local kb = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(86, 24), BackgroundColor3 = C.grey, Text = "", BorderSizePixel = 0 }, l)
        corner(kb, 6)
        local kt = label(kb, { Size = UDim2.fromScale(1, 1), TextSize = 13 })
        local picker = { Type = "KeyPicker", Mode = ko.Mode, Text = ko.Text }
        local key
        local function show() kt.Text = key and key.Name or "None" end
        local function setKey(k, quiet)
            if type(k) == "string" then local ok, e = pcall(function() return Enum.KeyCode[k] end) key = ok and e or nil elseif typeof(k) == "EnumItem" then key = k else key = nil end
            picker.Value = key and key.Name or "None"
            picker.Key = key
            show()
            if not quiet and ko.ChangedCallback then task.spawn(ko.ChangedCallback, key) end
        end
        function picker:SetValue(v, quiet)
            local k = type(v) == "table" and v[1] or v
            setKey(k, quiet)
        end
        function picker:GetState() return false end
        setKey(ko.Default, true)
        local waiting
        kb.MouseButton1Click:Connect(function() waiting = true kt.Text = "..." end)
        UIS.InputBegan:Connect(function(i, gp)
            if waiting and i.UserInputType == Enum.UserInputType.Keyboard then
                waiting = false
                if i.KeyCode == Enum.KeyCode.Escape then show() return end
                setKey(i.KeyCode)
            end
        end)
        Library.Options[id] = picker
        return picker
    end
    return obj
end

local function addDivider(box)
    local d = new("Frame", { LayoutOrder = box:_order(), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = C.grey, BorderSizePixel = 0 }, box.Body)
    return { Row = d }
end

-- a ready-made Instance placed in the box (the modules draw their own grids)
local function addPassthrough(box, id, o)
    local holder = new("Frame", { LayoutOrder = box:_order(), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, o.Height or 100), ClipsDescendants = false }, box.Body)
    o.Instance.Parent = holder
    local obj = { Row = holder, Box = box, Instance = o.Instance }
    function obj:SetHeight(h) holder.Size = UDim2.new(1, 0, 0, h) box:_fit() end
    function obj:SetVisible(v) holder.Visible = v and true or false box:_fit() end
    Library.Options[id] = obj
    return obj
end

-- ---- Groupbox / Tabbox --------------------------------------------------------------------------------------------------------------------------
local function groupMethods(box)
    function box:_order() self._n = (self._n or 0) + 1 return self._n end
    function box:AddToggle(id, o) return addToggle(self, id, o or {}) end
    function box:AddSlider(id, o) return addSlider(self, id, o or {}) end
    function box:AddDropdown(id, o) return addDropdown(self, id, o or {}) end
    function box:AddInput(id, o) return addInput(self, id, o or {}) end
    function box:AddButton(a, b) return addButton(self, a, b) end
    function box:AddLabel(a, b) return addLabel(self, a, b) end
    function box:AddDivider() return addDivider(self) end
    function box:AddUIPassthrough(id, o) return addPassthrough(self, id, o) end
end

local function newGroupbox(side, name, tab)
    local holder = new("Frame", { Name = name, BackgroundColor3 = C.panel, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 0 }, side)
    corner(holder, 10) stroke(holder, Color3.new(0, 0, 0), 2)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, holder)
    new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, holder)
    local head = new("TextButton", { LayoutOrder = 1, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30) }, holder)
    -- themed AA banner header strip with crisp black border and subtle top sheen
    local strip_ = new("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(1, -8, 1, -4), Position = UDim2.fromOffset(4, 2), ZIndex = 1 }, head)
    corner(strip_, 8) stroke(strip_, Color3.new(0, 0, 0), 1.5) gradient(strip_, C.p1, C.p2, 90)
    new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.78, BorderSizePixel = 0, Size = UDim2.new(1, -6, 0, 2), Position = UDim2.fromOffset(3, 1), ZIndex = 2 }, strip_)
    outline(label(head, { Size = UDim2.fromScale(1, 1), Text = name, TextSize = 16, ZIndex = 2 }), 1.5)
    local arrow = outline(label(head, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(14, 14), Text = "v", TextSize = 12, TextColor3 = C.text, ZIndex = 2 }), 1.2)
    local scroll = new("ScrollingFrame", { LayoutOrder = 2, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), ScrollBarThickness = 3, CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y }, holder)
    local list = new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
    new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, scroll)
    local box = { Name = name, BoxHolder = holder, Body = scroll, MaxHeight = nil, Tab = tab, Collapsed = false }
    groupMethods(box)
    function box:_fit()
        if self.Collapsed then scroll.Visible = false return end
        scroll.Visible = true
        local h = list.AbsoluteContentSize.Y + 4
        if self.MaxHeight then h = math.min(h, self.MaxHeight) end
        scroll.Size = UDim2.new(1, 0, 0, h)
        scroll.ScrollingEnabled = self.MaxHeight ~= nil and list.AbsoluteContentSize.Y + 4 > h
    end
    function box:Resize() self:_fit() end
    function box:SetCollapsed(v) self.Collapsed = v and true or false arrow.Text = self.Collapsed and ">" or "v" self:_fit() end
    function box:SetVisible(v) holder.Visible = v and true or false end
    list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() box:_fit() end)
    head.MouseButton1Click:Connect(function() box:SetCollapsed(not box.Collapsed) end)
    return box
end

local function newTabbox(side, tab)
    local holder = new("Frame", { Name = "Tabbox", BackgroundColor3 = C.panel, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 0 }, side)
    corner(holder, 10) stroke(holder, C.line)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, holder)
    new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, holder)
    local bar = new("Frame", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30) }, holder)
    new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, bar)
    local tb = { BoxHolder = holder, Tabs = {}, Tab = tab }
    local current
    local function select(t)
        current = t
        for _, x in tb.Tabs do
            local on = x == t
            x.Body.Visible = on
            x.Button.TextColor3 = on and C.pLine or C.dim
        end
        t.Box:_fit()
    end
    function tb:AddTab(name)
        local scroll = new("ScrollingFrame", { LayoutOrder = 2, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), ScrollBarThickness = 3, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, holder)
        local list = new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
        new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, scroll)
        local box = { Name = name, BoxHolder = holder, Body = scroll, Tab = tab }
        groupMethods(box)
        function box:_fit()
            local h = list.AbsoluteContentSize.Y + 4
            if self.MaxHeight then h = math.min(h, self.MaxHeight) end
            scroll.Size = UDim2.new(1, 0, 0, h)
        end
        function box:Resize() self:_fit() end
        function box:SetCollapsed() end
        function box:SetVisible(v) holder.Visible = v and true or false end
        list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() if box.Body.Visible then box:_fit() end end)
        local btn = new("TextButton", { LayoutOrder = #tb.Tabs + 1, Text = name, AutoButtonColor = false, BackgroundTransparency = 1, FontFace = FONT, TextSize = 16, TextColor3 = C.dim,
            Size = UDim2.new(0, 10, 1, 0), AutomaticSize = Enum.AutomaticSize.X }, bar)
        new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, btn)
        local t = { Box = box, Body = scroll, Button = btn }
        box.Button = btn
        table.insert(tb.Tabs, t)
        btn.MouseButton1Click:Connect(function() select(t) end)
        if not current then select(t) end
        return box
    end
    return tb
end

-- ---- Window / tabs ------------------------------------------------------------------------------------------------------------------------------
local Window = { MainFrame = shell, Tabs = {} }
local activeTab
-- one glow that follows the selected tab (the game's own halo image, cloned from the window's)
local tabGlow
if glowTpl then
    tabGlow = glowTpl:Clone()
    tabGlow.Visible = true -- the window's own copy is hidden
    tabGlow.Name, tabGlow.ImageColor3, tabGlow.ImageTransparency, tabGlow.Size = "TabGlow", C.p1, 0.2, UDim2.new(1, 16, 1, 16)
    tabGlow.AnchorPoint, tabGlow.Position, tabGlow.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), -1
end
local function showTab(t)
    if activeTab == t then return end
    activeTab = t
    for _, x in Window.Tabs do
        local on = x == t
        x.Frame.Visible = on
        x._grad.Color = on and ColorSequence.new(C.p1, C.p2) or ColorSequence.new(C.row, C.sidebar)
        x._stroke.Color = on and C.pLine or Color3.new(0, 0, 0)
        x._stroke.Thickness = on and 2 or 1.5
        if on and tabGlow then tabGlow.Parent = x.Button end
    end
    closePopup()
end

function Window:AddTab(name, icon)
    -- a gradient would tint the button's own text, so the fill is a frame behind a label + native AA icon
    local btn = new("TextButton", { LayoutOrder = TAB_ORDER[name] or (50 + #Window.Tabs), Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), BorderSizePixel = 0 }, sidebar)
    bounce(btn, LIST)
    local fill = new("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, btn)
    corner(fill, 8)
    local st = stroke(fill, C.line)
    local grad = gradient(fill, C.row, C.sidebar, 90)
    local img = TAB_ICONS[name]
    if img then
        new("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0), Size = UDim2.fromOffset(18, 18),
            Image = img, ScaleType = Enum.ScaleType.Fit, ZIndex = 2 }, btn)
    end
    outline(label(btn, { Name = "Text", Text = name, TextSize = 14, Position = UDim2.fromOffset(img and 30 or 8, 0), Size = UDim2.new(1, img and -34 or -12, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2 }), 1.3)
    local frame = new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
    local function side(x)
        local s = new("ScrollingFrame", { Name = x, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.new(x == "Left" and 0 or 0.5, x == "Left" and 0 or 3, 0, 0), Size = UDim2.new(0.5, -3, 1, 0),
            ScrollBarThickness = 3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y }, frame)
        new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, s)
        return s
    end
    local tab = { Name = name, Button = btn, Frame = frame, Sides = { side("Left"), side("Right") }, Groupboxes = {}, Tabboxes = {}, _stroke = st, _grad = grad }
    function tab:AddLeftGroupbox(n) local g = newGroupbox(self.Sides[1], n, self) self.Groupboxes[n] = g return g end
    function tab:AddRightGroupbox(n) local g = newGroupbox(self.Sides[2], n, self) self.Groupboxes[n] = g return g end
    function tab:AddLeftTabbox() local t = newTabbox(self.Sides[1], self) table.insert(self.Tabboxes, t) return t end
    function tab:AddRightTabbox() local t = newTabbox(self.Sides[2], self) table.insert(self.Tabboxes, t) return t end
    function tab:Show() showTab(self) end
    btn.MouseButton1Click:Connect(function() showTab(tab) end)
    table.insert(Window.Tabs, tab)
    if not activeTab then showTab(tab) end
    return tab
end

-- ---- show / hide, keybind, notifications ----------------------------------------------------------------------------------------------------------------
-- Open / close like the game's own windows (GUIService.toggle_window_ui, read from the code): the window springs up from below the screen
-- (damping 0.54, frequency 3: a small overshoot) and drops back down on close (damping 1), with the game's open / close sounds.
-- The game's SpringModule does it; without it a TweenService slide stands in.
local OPEN, CLOSED = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 1.5)
local okU, UISFX = pcall(function() return Hub.Game.loader().get_assets_path().ui_sfx end)
local want = false -- where the window is heading; a late "finished closing" from an earlier close must not hide a window opened again
local function slide(to, damping)
    for _, o in { shell, glowHolder } do
        if Spring then
            pcall(Spring.target, o, damping, 3, { Position = to })
        else
            TS:Create(o, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = to }):Play()
        end
    end
end
local function setShown(v)
    v = v and true or false
    if v == want then return end
    want = v
    if okU and UISFX then pcall(function() UISFX[v and "BUTTON_OPEN" or "BUTTON_CLOSE"]:Play() end) end
    if v then
        shell.Position = CLOSED
        if glowHolder then glowHolder.Position = CLOSED end
        gui.Enabled = true
        slide(OPEN, 0.54)
    else
        closePopup() tip.Visible = false
        slide(CLOSED, 1)
        task.delay(1.2, function() if not want then gui.Enabled = false end end) -- the spring has settled by then
    end
end
function Library:Toggle() setShown(not want) end
function Library:Show() setShown(true) end
function Library:Hide() setShown(false) end
close.MouseButton1Click:Connect(function() setShown(false) end)
Library.ToggleKeybind = nil -- misc.lua sets this to its KeyPicker; the default key is RightControl until then
local keyConn = UIS.InputBegan:Connect(function(i, gp)
    if gp or i.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local kp = Library.ToggleKeybind
    local want = (type(kp) == "table" and kp.Key) or Enum.KeyCode.RightControl
    if i.KeyCode == want or i.KeyCode == Enum.KeyCode.H then Library:Toggle() end -- H = the badge on the HUD button (free in the game's own binds)
end)

-- Toasts: stacked at the top centre, FredokaOne like the game's own banners.
local toasts = new("Frame", { Name = "Toasts", BackgroundTransparency = 1, Size = UDim2.new(0, 360, 1, 0), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), ZIndex = 300 }, gui)
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, toasts)
function Library:Notify(a, b)
    local text, secs
    if type(a) == "table" then text, secs = (a.Title and (a.Title .. ": ") or "") .. (a.Description or ""), a.Time or 5
    else text, secs = tostring(a), type(b) == "number" and b or 5 end
    -- shown even while the window is closed: the notice lives in its own always-enabled gui
    local f = new("TextLabel", { Text = text, TextWrapped = true, BackgroundColor3 = C.bg, TextColor3 = C.text, FontFace = FONT, TextSize = 15, AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.new(1, 0, 0, 0), BorderSizePixel = 0, ZIndex = 301 }, Library._toastParent or toasts)
    corner(f, 8) stroke(f, C.grey)
    new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, f)
    task.delay(secs, function() f:Destroy() end)
end
-- a separate always-on gui for toasts so they show with the window closed
do
    local tg = new("ScreenGui", { Name = "ZenoToasts", DisplayOrder = 106, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, PG)
    toasts.Parent = tg
    Library._toastGui = tg
end

-- Icons are Obsidian's Lucide set: not available here, callers handle a missing icon.
function Library:GetIcon() return nil end
function Library:CreateIcon() return new("ImageLabel", { BackgroundTransparency = 1 }) end
function Library:ApplyIcon() end

-- Misc > "Display Toggle UI Button": a draggable button on screen.
function Library:AddDraggableButton(text, fn)
    local b = new("TextButton", { Text = text, FontFace = FONT, TextSize = 14, TextColor3 = C.text, BackgroundColor3 = C.bg, Size = UDim2.fromOffset(70, 30), Position = UDim2.new(0, 10, 0.5, 0), BorderSizePixel = 0 }, Library._toastGui)
    corner(b, 8) stroke(b, C.grey)
    local drag, start, origin, moved
    b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag, moved, start, origin = true, false, i.Position, b.Position end
    end)
    UIS.InputChanged:Connect(function(i)
        if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - start
            if d.Magnitude > 4 then moved = true end
            b.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if drag and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            drag = false
            if not moved then task.spawn(fn) end
        end
    end)
    return { Button = b }
end

function Library:Unload()
    if Library.Unloaded then return end
    Library.Unloaded = true
    for _, fn in unloadFns do pcall(fn) end
    keyConn:Disconnect()
    if Library._launcher then pcall(function() Library._launcher:Destroy() end) end
    if Library._launcherGui then pcall(function() Library._launcherGui:Destroy() end) end
    pcall(function() gui:Destroy() end)
    pcall(function() Library._toastGui:Destroy() end)
end
table.insert(Hub.connections, { Disconnect = function() Library:Unload() end })

-- ---- HUD launcher: a clone of the game's own left-column button, in the column the game lays out itself ---------------------------------------------------
-- The column ("LeftUI_test.Buttons") is a UIGridLayout sorted by LayoutOrder; a clone with LayoutOrder 100 lands after Servers. Rebuilt by a 1 s
-- watcher because the game rebuilds its HUD on a place or mode change.
-- animations: the game's setup_button_full on the button, plus connect_uiscale_hover_events (icon 1.1 on hover); click opens / closes the window
local function finishLauncher(b, main)
    animateButton(b)
    local icon = main and main:FindFirstChild("Icon")
    local isc = icon and (icon:FindFirstChildWhichIsA("UIScale") or new("UIScale", { Scale = 1 }, icon))
    if isc then
        b.MouseEnter:Connect(function() stopSpring(isc); if spring then springTo(isc, 0.5, 4, 1.1) else tweenTo(isc, 1.1) end end)
        b.MouseLeave:Connect(function() stopSpring(isc); springTo(isc, 1, 4, 1) end)
    end
    b.MouseButton1Click:Connect(function() Library:Toggle() end)
    Library._launcher = b
end

local function buildLauncher()
    local lu = PG:FindFirstChild("LeftUI_test")
    local col = lu and lu:FindFirstChild("Buttons")
    local tpl = col and (col:FindFirstChild("EventTeleport") or col:FindFirstChild("Servers") or col:FindFirstChildWhichIsA("ImageButton"))
    if not tpl then return end
    local b = tpl:Clone()
    b.Name = "ZenoHubButton"
    for _, d in b:GetDescendants() do if d:IsA("LuaSourceContainer") then d:Destroy() end end
    b.LayoutOrder = 100
    local title = b:FindFirstChild("Title", true)
    if title and title:IsA("TextLabel") then title.Text = "Zeno" end
    -- purple: the Play button is blue (Main fill + gradients + gold stroke); recolor all of it
    local P1, P2 = Color3.fromRGB(176, 96, 255), Color3.fromRGB(108, 36, 210)
    local seq = ColorSequence.new(P1, P2)
    local main = b:FindFirstChild("Main")
    if main then main.BackgroundColor3 = P2 end
    for _, d in b:GetDescendants() do
        if d:IsA("UIGradient") and d.Parent ~= title then d.Color = seq end
    end
    local st = b:FindFirstChildWhichIsA("UIStroke")
    if st then st.Color = Color3.fromRGB(214, 170, 255) end
    local ts = title and title:FindFirstChildWhichIsA("UIStroke")
    if ts then ts.Color = Color3.fromRGB(40, 0, 80) end
    local glow = b:FindFirstChild("EvolvedGlow")
    if glow then glow.ImageColor3 = P1 end
    local note = b:FindFirstChild("_NOTIFICATION", true)
    if note then note.Visible = false end
    -- keybind badge: the game's own (Store's "F" badge), text H; the button has none of its own
    local kb = b:FindFirstChild("Keybind", true)
    if not kb then
        local src = col:FindFirstChild("Store") and col.Store:FindFirstChild("Keybind")
        if src then kb = src:Clone(); kb.Parent = b end
    end
    if kb then
        kb.Visible = true
        local lbl = kb:FindFirstChild("Desktop", true)
        if lbl and lbl:IsA("TextLabel") then lbl.Text = "H" end
    end
    b.Parent = col
    finishLauncher(b, main)
    Library._launcherSolo = false
    return true
end

-- Where the game has no left column (a match has none): the same button drawn by hand in a gui of its own, on the same side at the same height.
local function buildStandalone()
    local g = new("ScreenGui", { Name = "ZenoLauncher", DisplayOrder = 8, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false }, PG)
    local P1, P2 = Color3.fromRGB(176, 96, 255), Color3.fromRGB(108, 36, 210)
    local cam = workspace.CurrentCamera
    local sc = new("UIScale", { Scale = 1 }, g)
    local function fit() if cam then sc.Scale = math.clamp(cam.ViewportSize.Y / 951, 0.6, 2) end end
    fit()
    if cam then cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit) end
    local b = new("ImageButton", { Name = "ZenoHubButton", Size = UDim2.fromOffset(80, 80), Position = UDim2.new(0, 36, 0.3, 4), BackgroundTransparency = 1, AutoButtonColor = false }, g)
    new("UICorner", { CornerRadius = UDim.new(0.07, 0) }, b)
    new("UIStroke", { Color = Color3.fromRGB(214, 170, 255), Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
    local main = new("Frame", { Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.925, 0.925), BackgroundColor3 = P2 }, b)
    new("UICorner", { CornerRadius = UDim.new(0.065, 0) }, main)
    new("UIGradient", { Color = ColorSequence.new(P1, P2), Rotation = 90 }, main)
    new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.7, 0.7), BackgroundTransparency = 1,
        Image = "rbxassetid://82634775887645", ScaleType = Enum.ScaleType.Fit, ZIndex = 2 }, main)
    local title = new("TextLabel", { Name = "Title", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.95), Size = UDim2.fromScale(0.9, 0.3), BackgroundTransparency = 1,
        Text = "Zeno", FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json"), TextSize = 17, TextColor3 = Color3.new(1, 1, 1), ZIndex = 3 }, b)
    new("UIStroke", { Color = Color3.fromRGB(40, 0, 80), Thickness = 2.5 }, title)
    local kb = new("TextLabel", { Name = "Keybind", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.925, 0.075), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1,
        Text = "H", FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json"), TextSize = 22, TextColor3 = Color3.fromRGB(22, 22, 22), ZIndex = 5 }, b)
    new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }, kb)
    finishLauncher(b, main)
    Library._launcherSolo = true
    Library._launcherGui = g
    return true
end

task.spawn(function()
    task.wait(1)
    while alive() and not Library.Unloaded do
        local ok, err = pcall(function()
            local lu = PG:FindFirstChild("LeftUI_test")
            local hasCol = lu and lu:FindFirstChild("Buttons") and true or false
            -- the hand-drawn button gives way to the clone as soon as the game's column exists
            if Library._launcherSolo and hasCol then
                pcall(function() Library._launcherGui:Destroy() end)
                Library._launcher, Library._launcherSolo = nil, false
            end
            if not (Library._launcher and Library._launcher.Parent) then
                if not (hasCol and buildLauncher()) then buildStandalone() end
            end
        end)
        if not ok then Core.log("native_ui: launcher", tostring(err)) end
        task.wait(1)
    end
end)

setShown(true)
return { Library = Library, Window = Window, Native = true }
