-- Cycle Farmer (Joiner tab; CartiHub parity 2026-12-01): up to 20 steps, each one joiner mode played until it has its wins, then the next step.
-- While it is on the joiner only tries the current step's mode (the per-mode switches are ignored; their settings, like the world or portal list, still apply).
-- A win counts when the match was joined by this module (cfg.joined, set right before the join) and the match ends in a victory; replay rounds count too.
-- When a step is done the match goes back to the lobby (Match.finish_chain asks want_lobby) and the joiner takes the next step.
local Hub = ...
local Core = Hub.Core
local env = getgenv()

local cfg = Core.config.cycle or {}
Core.config.cycle = cfg
for k, v in { enable = false, loop = true, steps = {}, i = 1, wins = 0 } do if cfg[k] == nil then cfg[k] = v end end
local MAX_STEPS, SKIP_AFTER = 20, 120
for n = 1, MAX_STEPS do if cfg.steps[n] == nil then cfg.steps[n] = false end end -- no holes: the config is saved as a JSON array

local Cycle = {}
local function alive() return env.ZenoHub == Hub end
local function log(...) Core.log("cycle", ...) end

-- Lobby boot: the last match is over.
if Hub.mode == "lobby" then cfg.joined, cfg.leave = nil, nil end

local J = Hub.Joiner
local function keyOf(name) return J and J.mode_keys and J.mode_keys[name] end

-- The steps that are set, in order (a step with no mode is a gap and is skipped).
local function steps()
    local out = {}
    for n = 1, MAX_STEPS do
        local s = cfg.steps[n]
        if type(s) == "table" and keyOf(s.mode) then table.insert(out, s) end
    end
    return out
end
local function current()
    local list = steps()
    if #list == 0 then return nil end
    if cfg.i > #list or cfg.i < 1 then cfg.i, cfg.wins = 1, 0 end
    return list[cfg.i], #list
end

-- The joiner's mode key of the current step, nil when the cycle is off or empty.
function Cycle.active()
    if not cfg.enable then return nil end
    local s = current()
    return s and keyOf(s.mode) or nil
end

-- Done with the step: counted = its wins were played (go back to the lobby), else it could not start and is skipped.
local function advance(counted)
    local _, n = current()
    log(counted and "step done" or "step skipped", cfg.i, "of", n)
    cfg.wins, cfg.i = 0, cfg.i + 1
    if cfg.i > (n or 0) then
        cfg.i = 1
        if not cfg.loop then
            cfg.enable = false log("last step done, cycle off")
            local L = Hub.UI and Hub.UI.Library
            if L and L.Toggles.CycleEnable then pcall(L.Toggles.CycleEnable.SetValue, L.Toggles.CycleEnable, false) end -- the switch in the UI follows
        end
    end
    cfg.leave = counted and Hub.mode == "match" or nil
    Core.save_config()
end

-- Joiner, right before it joins: this match belongs to the cycle.
function Cycle.mark(mode)
    if Cycle.active() == mode then cfg.joined = true Core.save_config() end
end

local stalledSince, lastWhy
-- Joiner, after a try for the current step: started or why it could not (a step that cannot start for SKIP_AFTER seconds is skipped).
function Cycle.report(started, why)
    if not started and why ~= lastWhy then lastWhy = why log("step waits:", tostring(why or "no plan")) end
    if started or why == "no free pad" then stalledSince = nil return end
    stalledSince = stalledSince or os.clock()
    if os.clock() - stalledSince >= SKIP_AFTER then
        stalledSince = nil
        log("cannot start", tostring(why or "join failed"))
        advance(false)
    end
end

-- Match.finish_chain: the step is done, go back to the lobby for the next one.
function Cycle.want_lobby() return cfg.leave == true end -- also after the last step turned the cycle off: that match still goes back to the lobby

local unsub = Core.on("run_finished", function(rec)
    if Hub.mode ~= "match" or not cfg.enable or not cfg.joined or not rec.victory then return end
    local s = current()
    if not s then return end
    cfg.wins += 1
    log("win", cfg.wins, "of", s.wins or 1, "step", cfg.i)
    if cfg.wins >= (s.wins or 1) then advance(true) else Core.save_config() end
end)
table.insert(Hub.connections, { Disconnect = unsub })

function Cycle.status()
    local s, n = current()
    if not s then return "No steps set." end
    return ("Step %d of %d: %s, win %d of %d%s"):format(cfg.i, n, s.mode, cfg.wins, s.wins or 1, cfg.enable and "" or " (off)")
end

local function sequence()
    local out = {}
    for _, s in steps() do table.insert(out, ("%s x%d"):format(s.mode, s.wins or 1)) end
    return #out > 0 and table.concat(out, "  >  ") or "No steps set."
end

local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs and J and J.mode_names then
    local box = Tabs.Joiner:AddRightGroupbox("Cycle Farmer", "repeat")
    local function set(key) return function(v) cfg[key] = v Core.save_config() end end
    box:AddToggle("CycleEnable", { Text = "Cycle Farmer", Tooltip = "Plays the steps below in order: each mode until it has its wins, then the next one. The joiner switches of the modes are ignored while this is on.", Default = cfg.enable, Callback = set("enable") })
    box:AddToggle("CycleLoop", { Text = "Repeat Steps", Tooltip = "Starts again from step 1 after the last step. Off turns the cycle off when it is done.", Default = cfg.loop, Callback = set("loop") })
    local labels = {}
    for n = 1, MAX_STEPS do labels[n] = "Step " .. n end
    local picked = 1
    local loading = false
    local modeDD, winsSl
    local sum, stat
    local function refresh()
        sum:SetText(sequence())
        stat:SetText(Cycle.status())
    end
    local values = { "Off" }
    for _, n in J.mode_names do table.insert(values, n) end
    box:AddDropdown("CycleStep", { Text = "Edit Step", Tooltip = "Pick a step, then set its mode and wins below.", Values = labels, Default = labels[1], Callback = function(v)
        picked = tonumber(tostring(v):match("%d+")) or 1
        local s = cfg.steps[picked]
        loading = true
        modeDD:SetValue(type(s) == "table" and s.mode or "Off")
        winsSl:SetValue(type(s) == "table" and s.wins or 5)
        loading = false
    end })
    modeDD = box:AddDropdown("CycleMode", { Text = "Step Mode", Tooltip = "The joiner mode this step plays. Off leaves the step empty.", Values = values, Default = "Off", Callback = function(v)
        if loading then return end
        if v == "Off" or not keyOf(v) then cfg.steps[picked] = false
        else cfg.steps[picked] = { mode = v, wins = type(cfg.steps[picked]) == "table" and cfg.steps[picked].wins or 5 } end
        Core.save_config()
        refresh()
    end })
    winsSl = box:AddSlider("CycleWins", { Text = "Step Wins", Tooltip = "Wins this step plays before the next one starts.", Default = 5, Min = 1, Max = 100, Rounding = 0, Callback = function(v)
        if loading then return end
        local s = cfg.steps[picked]
        if type(s) == "table" then s.wins = v Core.save_config() refresh() end
    end })
    sum = box:AddLabel(sequence(), true)
    stat = box:AddLabel(Cycle.status(), true)
    box:AddButton("Restart From Step 1", function() cfg.i, cfg.wins, cfg.leave = 1, 0, nil Core.save_config() refresh() end)
    -- the step shown first is step 1: fill the widgets from it
    do
        local s = cfg.steps[1]
        loading = true
        if type(s) == "table" then modeDD:SetValue(s.mode) winsSl:SetValue(s.wins or 5) end
        loading = false
    end
    task.spawn(function()
        while alive() do task.wait(3) pcall(refresh) end
    end)
end

return Cycle
