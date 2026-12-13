-- UI shell (Obsidian). Feature tabs are empty; Settings shows read-only state.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game

-- Pinned to the Obsidian commit the hub was built and tested on (MIT, deividcomsono/Obsidian), so an upstream change cannot break users.
-- Upgrade: change the commit, run the hub in a match, delete workspace\Zeno Hub\Cache.
local REPO = "https://raw.githubusercontent.com/deividcomsono/Obsidian/67c9cde7647456d60eec215257e938fbbe8688be/"
-- Three tries, then the copy saved by the first good fetch (Zeno Hub/Cache): a network blip or a GitHub outage used to mean no UI
-- (3 failed loads in the logs: 2026-10-23, 10-31, 11-01). shortcut: the copy is written once and not refreshed; delete the Cache folder to renew it.
local CACHE = Core.paths.root .. "/Cache"
if not isfolder(CACHE) then makefolder(CACHE) end
local function fetch(file) -- returns the compiled chunk
    local cache = CACHE .. "/obsidian_" .. (file:gsub("/", "_"))
    for try = 1, 3 do
        local ok, src = pcall(game.HttpGet, game, REPO .. file)
        local fn = ok and type(src) == "string" and loadstring(src)
        if fn then
            if not isfile(cache) then pcall(writefile, cache, src) end
            return fn
        end
        if try < 3 then task.wait(try * 2) end
    end
    Core.log("ui: could not fetch", file, isfile(cache) and "(using the saved copy)" or "(no saved copy)")
    return assert(loadstring(readfile(cache)))
end
-- Game-style window (src/native_ui.lua, 2026-12-03): the same widget API drawn from the game's own Settings window. Default off until it has been
-- used for a while; any error in it falls back to Obsidian below (Settings > UI Control > "Game-Style Window", applied on the next reload).
local cfgUI = Core.config.ui or {}
Core.config.ui = cfgUI
-- 2026-12-03 (user: "rejoining, it had the old ui"): on for every account; accounts that saved the old default (off) are switched once. Obsidian stays the fallback.
if cfgUI.native == nil or not cfgUI.nativeOn then cfgUI.native, cfgUI.nativeOn = true, true end
local TAB_LIST = {
    { "Lobby", "house" }, { "Joiner", "door-open" }, { "Macro", "play" }, { "Webhook", "webhook" }, { "Summer", "sun" }, { "Misty", "moon" }, { "Stadium", "castle" }, { "Halloween", "ghost" }, { "Dungeon", "skull" },
    { "Game", "swords" }, { "Units", "sparkles" }, { "Auto Play", "bot", "AutoPlay" }, { "Misc", "ellipsis" }, { "Info", "info" }, { "Dungeon Info", "book-open", "DungeonInfo" },
    { "Settings", "settings" },
}
local function makeTabs(Window)
    local Tabs = {}
    for _, t in TAB_LIST do Tabs[t[3] or t[1]] = Window:AddTab(t[1], t[2]) end
    return Tabs
end
if cfgUI.native then
    local ok, res = xpcall(Hub.require, debug.traceback, "native_ui")
    if ok and type(res) == "table" and res.Library then
        res.Library:OnUnload(function() Core.log("ui unloaded") end)
        local ok2, tabs = xpcall(makeTabs, debug.traceback, res.Window)
        if ok2 then
            Core.log("ui: game-style window")
            return { Library = res.Library, Window = res.Window, Tabs = tabs, Native = true }
        end
        res = tabs
    end
    Core.log("ERROR ui: game-style window failed, using Obsidian:", tostring(res))
    for _, n in { "ZenoWindow", "ZenoToasts" } do
        local g = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(n)
        if g then g:Destroy() end
    end
end
local Library = fetch("Library.lua")()
local SaveManager = fetch("addons/SaveManager.lua")()
local okTM, ThemeManager = pcall(function() return fetch("addons/ThemeManager.lua")() end)

-- Soft dark + pink look. A theme the user saved as default (Settings > Themes) still overrides these.
Library.Scheme.BackgroundColor = Color3.fromRGB(16, 16, 24)
Library.Scheme.MainColor = Color3.fromRGB(26, 26, 38)
Library.Scheme.OutlineColor = Color3.fromRGB(46, 46, 64)
Library.Scheme.AccentColor = Color3.fromRGB(240, 143, 181)

local Window = Library:CreateWindow({
    Title = "Zeno Hub",
    Footer = "Anime Adventures | " .. Hub.mode .. (Hub.dev and " | dev" or ""),
    ToggleKeybind = Enum.KeyCode.RightControl,
    Center = true,
    AutoShow = true,
    Size = UDim2.fromOffset(820, 560),
    CornerRadius = 12,
    Font = Enum.Font.GothamMedium,
    TabButtonsStyle = { Gap = 2, Padding = 6, CornerRadius = 8, Indicator = false, IndicatorWidth = 2, IndicatorHeight = 20 },
    Animations = { ToggleWindow = false, TabSwitch = true, Groupbox = false, Dropdown = true, KeyPicker = false },
})

-- 70% opacity (user, 2026-11-30): only the window's backgrounds are see-through; text, icons and outlines stay sharp. (A CanvasGroup around the
-- window looked blurry: Roblox draws a CanvasGroup into a lower-resolution image.) The original value is kept in an attribute so a frame is
-- never faded twice; frames added later (tab switches, dropdowns inside the window) get the same treatment.
local OPACITY = 0.7
local function fade(o)
    if not o:IsA("GuiObject") or o:GetAttribute("ZenoBg") ~= nil then return end
    local t = o.BackgroundTransparency
    o:SetAttribute("ZenoBg", t)
    if t < 1 then o.BackgroundTransparency = 1 - (1 - t) * OPACITY end
end
pcall(function()
    local main = Window.MainFrame
    fade(main)
    for _, d in main:GetDescendants() do fade(d) end
    main.DescendantAdded:Connect(function(d) task.defer(fade, d) end)
end)

-- The tabs of Nousigi (docs/roadmap.md), ordered by what you do (docs/review/findings.md, UI proposal B):
-- set up (Lobby, Joiner, Macro, Webhook), run unattended (Summer, Dungeon, Game, Auto Play, Misc), inspect (Info, Dungeon Info, Settings).
-- Obsidian has no sidebar headers, so the order is the only grouping. Sections are added by the modules that own them.
local Tabs = makeTabs(Window)

SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetFolder(Core.paths.config)
SaveManager:LoadAutoloadConfig()

Library:OnUnload(function() Core.log("ui unloaded") end)

return { Library = Library, Window = Window, Tabs = Tabs, ThemeManager = okTM and ThemeManager or nil }
