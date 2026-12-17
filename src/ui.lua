-- UI shell: native game-style window (src/native_ui.lua). Obsidian fallback removed (user, 2026-12-16);
-- if native_ui fails (or ZenoNoUI is set), loader.lua runs the hub in no-UI safe mode.
local Hub = ...
local Core = Hub.Core

Core.config.ui = Core.config.ui or {}

local TAB_LIST = {
    { "Lobby", "house" }, { "Joiner", "door-open" }, { "Macro", "play" }, { "Webhook", "webhook" },
    { "Summer", "sun" }, { "Misty", "moon" }, { "Stadium", "castle" }, { "Halloween", "ghost" }, { "Dungeon", "skull" },
    { "Game", "swords" }, { "Units", "sparkles" }, { "Auto Play", "bot", "AutoPlay" },
    { "Misc", "ellipsis" }, { "Info", "info" }, { "Settings", "settings" },
}

local res = Hub.require("native_ui")
assert(type(res) == "table" and res.Library and res.Window, "ui: native_ui did not return Library/Window")
res.Library:OnUnload(function() Core.log("ui unloaded") end)

local Tabs = {}
for _, t in TAB_LIST do
    Tabs[t[3] or t[1]] = res.Window:AddTab(t[1], t[2])
end

Core.log("ui: game-style window")
return { Library = res.Library, Window = res.Window, Tabs = Tabs, Native = true }
