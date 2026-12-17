-- Zeno Hub loader (Anime Adventures). Entry point; also what queue_on_teleport re-runs.
-- Dev mode: modules come from workspace "Zeno Hub/Dev/" (mirrored from the repo by tools/sync.ps1,
-- since the executor cannot read outside workspace).
local LOBBY_PLACE = 8304191830
-- Autoexec and the queue_on_teleport copy both start this file after a teleport; the second start is dropped.
-- shortcut: a manual re-run within 20 s of boot is ignored too; Hub.reload clears the stamp.
local env = getgenv()
-- Boot trace, one line per start (Logs/boot_trace.log). After about 2.5% of teleports the hub log shows no "loaded" line for 2 to 155 min: a start here
-- without a "loaded" there = the loader stopped early; no start here either = the executor or the autoexec never ran it.
pcall(function()
    local path = "Zeno Hub/Logs/boot_trace.log"
    local line = ("%s start place %s loaded %s\n"):format(os.date("%Y-%m-%d %H:%M:%S"), tostring(game.PlaceId), tostring(game:IsLoaded()))
    if isfile(path) then appendfile(path, line) else writefile(path, line) end
end)
if env.ZenoHubBoot and os.time() - env.ZenoHubBoot < 20 then return end
env.ZenoHubBoot = os.time()
-- Failsafe for Roblox's own loading hanging: no module would ever run, so this one lives here (fixed 60 s,
-- no config read yet). The in-game Loading screen has its own, configurable one in match.lua.
task.spawn(function()
    task.wait(60)
    if not game:IsLoaded() then pcall(function() game:GetService("TeleportService"):Teleport(LOBBY_PLACE) end) end
end)
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
while not Players.LocalPlayer do task.wait() end

local DEV_DIR = "Zeno Hub/Dev/"
-- Hosted build for friends: the public repo's main branch, served raw. Machines with Dev files still prefer those.
local BASE_URL = "https://raw.githubusercontent.com/tfooio/AA-Zeno-Hub/main/"
-- Luarmor build (tools/build_bundle.py): BUNDLED becomes the table of every module, BOOT the line that starts the protected loader
-- again (reload and teleport). Both stay nil in the repo copy.
local BUNDLED = nil
local BOOT = nil

if env.ZenoHub and env.ZenoHub.unload then pcall(env.ZenoHub.unload) end

-- getgenv().ZenoForceHosted = true before running makes a machine that has Dev files load the hosted build
-- (how the friend's setup is tested without moving the Dev folder).
local DEV = not BUNDLED and not env.ZenoForceHosted and isfile(DEV_DIR .. "loader.lua")
assert(BUNDLED or DEV or BASE_URL, "Zeno Hub: no dev files and no BASE_URL")

-- The line that runs the Luarmor loader again: the key has to be set first, the teleport and the reload start from a clean global.
local function bundled_boot() return ("script_key=%q; %s"):format(tostring(env.script_key or script_key or ""), BOOT) end

local Hub = {
    dev = DEV,
    mode = game.PlaceId == LOBBY_PLACE and "lobby" or "match",
    connections = {},
    pilots = {}, -- mode-pilot registry: { { name = string, fn = function }, ... } in registration order
}
env.ZenoHub = Hub

-- Mode modules (summer, takedown, stadium, ...) register an autopilot predicate / override here.
-- Re-registering the same name replaces its handler in place.
function Hub.registerPilot(name, fn)
    assert(type(name) == "string" and name ~= "", "Hub.registerPilot: name must be a non-empty string")
    assert(type(fn) == "function", "Hub.registerPilot: fn must be a function")
    for _, entry in Hub.pilots do
        if entry.name == name then
            entry.fn = fn
            return
        end
    end
    table.insert(Hub.pilots, { name = name, fn = fn })
end

-- Returns (name, result) for the first registered pilot whose handler returns truthy, or nil if none.
function Hub.activePilot()
    for _, entry in Hub.pilots do
        local ok, res = pcall(entry.fn)
        if ok and res then
            return entry.name, res
        elseif not ok and Hub.Core then
            Hub.Core.log("ERROR pilot " .. entry.name .. ":", res)
        end
    end
    return nil
end

function Hub.require(name)
    if BUNDLED then return assert(BUNDLED[name], "Zeno Hub: no module " .. name)(Hub) end
    local path = "src/" .. name .. ".lua"
    local src = DEV and readfile(DEV_DIR .. path) or game:HttpGet(BASE_URL .. path)
    local fn = assert(loadstring(src, "=Zeno/" .. path))
    return fn(Hub)
end

function Hub.unload()
    for _, c in Hub.connections do pcall(function() c:Disconnect() end) end
    if Hub.Core then Hub.Core.save_config() end
    if Hub.UI and Hub.UI.Library and not Hub.UI.Library.Unloaded then Hub.UI.Library:Unload() end
    if env.ZenoHub == Hub then env.ZenoHub = nil end
end

-- Queue first so a teleport during module load still re-injects. The executor keeps every queued
-- string (one per reload), so the queued code boots only once per server.
local qot = queue_on_teleport or (syn and syn.queue_on_teleport)
if qot and not env.ZenoHubQueued then
    env.ZenoHubQueued = true
    local boot = BUNDLED and bundled_boot() or DEV and ('loadstring(readfile(%q))()'):format(DEV_DIR .. "loader.lua")
        or ('loadstring(game:HttpGet(%q))()'):format(BASE_URL .. "loader.lua")
    qot("if getgenv().ZenoHubBooted then return end getgenv().ZenoHubBooted = true " .. boot)
end

-- Re-run the loader (after a config import or reset) so every module reads the new hub.json.
function Hub.reload()
    local src = BUNDLED and bundled_boot() or DEV and readfile(DEV_DIR .. "loader.lua") or game:HttpGet(BASE_URL .. "loader.lua")
    Hub.unload()
    env.ZenoHubBoot = nil
    task.defer(function() loadstring(src)() end)
end

Hub.Core = Hub.require("core")
Hub.Game = Hub.require("game")
-- Dev mirror version stamp written by tools/sync.ps1 (commit, uncommitted count, sync time).
local version = ""
if DEV then
    local vok, v = pcall(readfile, DEV_DIR .. "VERSION.txt")
    if vok then version = v:match("%S[^%c]*") or "" end
end
Hub.version = version
Hub.Core.log("loaded", Hub.mode, "place", game.PlaceId, DEV and "dev" or "hosted", version)

local function restoreIdentity()
    if setthreadidentity then pcall(setthreadidentity, 8) end
end

local loaded = {
    { name = "core", mod = Hub.Core },
    { name = "game", mod = Hub.Game },
}

-- Loads a module in xpcall and records it for two-phase boot. Keep literal string calls to Hub.require
-- in each wrapper so tools/build_bundle.py can statically verify every required module is bundled.
local function loadMod(field, name, fn)
    local ok, mod = xpcall(fn, debug.traceback)
    if ok then
        Hub[field] = mod
        table.insert(loaded, { name = name, mod = mod })
    else
        Hub.Core.log("ERROR " .. name .. ":", mod)
    end
    return ok, mod
end

-- No UI = safe mode: every module still starts its loops (each one checks Hub.UI). getgenv().ZenoNoUI = true before running tests that path.
local uiOk, uiErr = pcall(function()
    if env.ZenoNoUI then error("ZenoNoUI is set") end
    Hub.UI = Hub.require("ui")
end)
if uiOk then
    table.insert(loaded, { name = "ui", mod = Hub.UI })
else
    Hub.Core.log("ERROR ui:", uiErr, "| running without a window (safe mode)")
end

loadMod("UIKit", "uikit", function() return Hub.require("uikit") end)

-- Before Abilities, AutoPlay and Phoenix: their unit options live on the unit's page (Hub.Units.box).
loadMod("Units", "units", function() return Hub.require("units") end)
restoreIdentity() -- the game's unit picture code can leave this thread at a lower identity; every module after it would fail

loadMod("RunLog", "runlog", function() return Hub.require("runlog") end)
loadMod("Webhook", "webhook", function() return Hub.require("webhook") end)
loadMod("Match", "match", function() return Hub.require("match") end)
loadMod("Macro", "macro", function() return Hub.require("macro") end)
loadMod("Dungeon", "dungeon", function() return Hub.require("dungeon") end)
loadMod("Joiner", "joiner", function() return Hub.require("joiner") end)

-- Skins before Summer: its Hunt loop calls Hub.Skins on its first pass (a nil there cost 40 s per lobby visit overnight).
loadMod("Skins", "skins", function() return Hub.require("skins") end)

-- Before Abilities and AutoPlay: they ask Hub.Summer for the autopilot settings while they load.
loadMod("Summer", "summer", function() return Hub.require("summer") end)

-- Before Abilities and AutoPlay: they ask Hub.Takedown for its farm settings while they load.
loadMod("Takedown", "takedown", function() return Hub.require("takedown") end)

loadMod("Gameplay", "gameplay", function() return Hub.require("gameplay") end)
loadMod("Abilities", "abilities", function() return Hub.require("abilities") end)
loadMod("AutoPlay", "autoplay", function() return Hub.require("autoplay") end)
loadMod("SmartLog", "smartlog", function() return Hub.require("smartlog") end)
loadMod("Phoenix", "phoenix", function() return Hub.require("phoenix") end)

-- After AutoPlay: it adds a groupbox to the Auto Play tab and writes AutoPlay's learned-spot store.
loadMod("MapPicker", "mappicker", function() return Hub.require("mappicker") end)

loadMod("Lobby", "lobby", function() return Hub.require("lobby") end)
loadMod("Relics", "relics", function() return Hub.require("relics") end)
loadMod("Misty", "misty", function() return Hub.require("misty") end)
loadMod("Stadium", "stadium", function() return Hub.require("stadium") end)
loadMod("Halloween", "halloween", function() return Hub.require("halloween") end)
loadMod("Party", "party", function() return Hub.require("party") end)

-- After Joiner (its mode names) and before the lobby loop's first pass: the joiner waits for it.
loadMod("Cycle", "cycle", function() return Hub.require("cycle") end)

loadMod("Misc", "misc", function() return Hub.require("misc") end)

-- After Misc: its box goes in the Misc tab.
loadMod("Badges", "unitbadges", function() return Hub.require("unitbadges") end)

loadMod("Anon", "anon", function() return Hub.require("anon") end)
loadMod("Info", "info", function() return Hub.require("info") end)

-- After Info (its tab) and Webhook (the report): rewards per hour since the session began.
loadMod("Session", "session", function() return Hub.require("session") end)

-- After Misc: it rejoins through Hub.Misc and shares the Misc tab.
loadMod("Watchdog", "watchdog", function() return Hub.require("watchdog") end)

-- After Macro (its config and dropdowns) and Units (picture code): the second macro window opens from a button in the Macro tab.
loadMod("Studio", "studio", function() return Hub.require("studio") end)

-- Last: puts every module's boxes in their column and order (docs/features/ui-layout.md).
loadMod("Layout", "layout", function() return Hub.require("layout") end)

-- Two-phase boot: modules that opt in by defining mod.init (and optionally mod.start) run after all modules are loaded,
-- so cross-module lookups do not depend on require order. Requiring mod.init to exist avoids invoking imperative
-- action methods like Macro.start() / AutoPlay.start() on legacy modules.
for _, entry in loaded do
    local mod = entry.mod
    if type(mod) == "table" and type(mod.init) == "function" then
        local ok, err = xpcall(function() mod.init(Hub) end, debug.traceback)
        if not ok then Hub.Core.log("ERROR init " .. entry.name .. ":", err) end
        restoreIdentity()
    end
end

for _, entry in loaded do
    local mod = entry.mod
    if type(mod) == "table" and type(mod.init) == "function" and type(mod.start) == "function" then
        local ok, err = xpcall(function() mod.start(Hub) end, debug.traceback)
        if not ok then Hub.Core.log("ERROR start " .. entry.name .. ":", err) end
        restoreIdentity()
    end
end

return Hub
