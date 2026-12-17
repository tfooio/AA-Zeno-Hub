-- Abilities (Game tab): Smart Auto Ability acts only on the units selected in "Select Smart Units", each
-- with the rule built for it: the buff chain director for Erwin / Wendy / Elfy (docs/features/auto-erwin.md),
-- the spaced rotation for Shadowgirl, the meter rotation for Snow Reaper (game-tab.md). Normal Auto Ability
-- casts ready abilities of every other hotbar unit. Options in Core.config.ability.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local env = getgenv()

local cfg = Core.config.ability or {}
Core.config.ability = cfg
for k, v in { normal = false, gap = 12 } do if cfg[k] == nil then cfg[k] = v end end -- no default for smart: nil = a new install (see smart_v2 below)
cfg.rules = nil -- the per-unit rule dropdowns are gone: a selected unit uses the rule built for it

local Abilities = {}
local function alive() return env.ZenoHub == Hub end

-- The units a smart rule is built for, in dropdown order, and the rule each uses.
local SMART_ORDER = { "erwin", "wendy", "leafa_evolved", "kisuke_evolved", "homura_evolved", "rukia_bankai_evolved", "megumin_evolved", "femto_egg", "buddha_evolved", "enel_evolved" }
local SMART = { erwin = "Buff chain", wendy = "Buff chain", leafa_evolved = "Buff chain", kisuke_evolved = "Buff cover", homura_evolved = "Rotation (spaced)",
    rukia_bankai_evolved = "Meter rotation", megumin_evolved = "Nuke at spot", femto_egg = "Sacrifice", buddha_evolved = "Weapon form", enel_evolved = "Storm Ark" }
-- Buddha (Enlightened (Nirvana)): from upgrade 3 his active switches his weapon, staff -> scythe -> sword -> staff (live 2026-12-03; stat `primary_attack`
-- buddha:one / two / three). Staff: attack every 3.4 s; Scythe: x1.5 slower; Sword: +50% damage and range, x2 slower.
local FORMS = { "Staff", "Scythe", "Sword" }
-- First load of this option: select all of them, which is what the old single toggle did for these units.
if cfg.smart_units == nil then
    cfg.smart_units = {}
    for _, id in SMART_ORDER do cfg.smart_units[id] = true end
    cfg.smart_units.femto_egg = nil -- the sacrifice destroys units: only on when the player turns it on (or Takedown Farm does)
end
-- Units tab (docs/features/units-tab.md): Smart is one toggle per unit now, the global toggle is gone. A unit was only cast when both were on, so
-- once (cfg.smart_v2) a unit stays on only if the old global toggle was on; cfg.smart is then always on.
if not cfg.smart_v2 then
    if cfg.smart == false then cfg.smart_units = {} end -- only an old config that had the global toggle off; a new install keeps every unit on
    cfg.smart, cfg.smart_v2 = true, true
    Core.save_config()
end
-- Buddha's weapon form rule is on from the start too (it only switches when the chosen form is not the current one).
if not table.find(FORMS, cfg.buddha_form) then cfg.buddha_form = "Staff" end
if not cfg.form_v1 then
    cfg.smart_units.buddha_evolved, cfg.form_v1 = true, true
    Core.save_config()
end
-- Explosion Mage's nuke is on from the start (the toggle on her page turns it off); saved configs predate her.
if not cfg.nuke_v1 then
    cfg.smart_units.megumin_evolved, cfg.nuke_v1 = true, true
    Core.save_config()
end
-- Enel's Storm Ark is on from the start too (the toggle on his page turns it off); saved configs predate it.
if not cfg.ark_v1 then
    cfg.smart_units.enel_evolved, cfg.ark_v1 = true, true
    Core.save_config()
end
-- Summer Hunt started by Auto Summer Hunt: its own settings (src/summer.lua), the saved ones are not read or written.
do
    local ok, ov = pcall(function() return (Hub.Takedown and Hub.Takedown.pilotAbility(SMART_ORDER)) or (Hub.Summer and Hub.Summer.pilotAbility(SMART_ORDER)) end)
    if ok and ov then
        ov.gap = cfg.gap
        cfg = ov
    end
end
local function smartOn(id) return cfg.smart == true and cfg.smart_units[id] == true end

local defs = Game.data("Units")

-- Equipped unit ids: match hotbar (GUIService) or lobby profile. Abilities of units built from a
-- shared_setup_script (Elfy, Shadowgirl) are not in Units data, only on the placed unit's _stats.
local function equipped()
    local col
    pcall(function() col = Game.loader().load_client_service(script, "GUIService").session.collection.collection_profile_data end)
    if not col then local pd = Game.profile() col = pd and pd.collection end
    local out = {}
    for _, uuid in (col and col.equipped_units) or {} do
        local u = col.owned_units[uuid]
        if u and defs[u.unit_id] and not table.find(out, u.unit_id) then table.insert(out, u.unit_id) end
    end
    return out
end

-- In a match the hotbar (GUIService) is ready a few seconds after the hub loads and profile_data is nil
-- there, so a single read at load saw nothing and the unit rows never appeared (user, 2026-10-25): wait.
local function equippedWait()
    local tries = Hub.mode == "match" and 30 or 1
    for i = 1, tries do
        local ok, ids = pcall(equipped)
        if ok and #ids > 0 then return ids end
        if i < tries then task.wait(1) end
    end
    return {}
end
local equippedIds = equippedWait()

-- Smart handles a unit when Smart is on and the unit is selected (the macro skips its ability steps then).
function Abilities.handles(u)
    local st = u and u:FindFirstChild("_stats")
    return st and st:FindFirstChild("id") and smartOn(st.id.Value) or false
end

-- UI
local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs then
    local box = Tabs.Game:AddLeftGroupbox("Abilities", "zap")
    box:AddToggle("AbilityNormal", { Text = "Normal Auto Ability", Tooltip = "Casts ready abilities of the hotbar units Smart Auto Ability (Units tab) does not handle.", Default = cfg.normal, Callback = function(v) cfg.normal = v Core.save_config() end })
    -- Smart is one toggle per unit, on the unit's page in the Units tab (without the tab they stay here, so no option is lost).
    local tip = "Casts this unit by the rule built for it (see the text above)."
    for _, id in SMART_ORDER do
        if defs[id] then
            local page = Hub.Units and Hub.Units.box(id)
            ;(page or box):AddToggle("AbilitySmart_" .. id, { Text = page and "Smart Auto Ability" or ("Smart: " .. defs[id].name), Tooltip = tip, Default = cfg.smart_units[id] == true, Callback = function(v)
                cfg.smart_units[id] = v or nil
                Core.save_config()
            end })
        end
    end
    local boom = Hub.Units and Hub.Units.box("megumin_evolved")
    ;(boom or box):AddToggle("AbilityNukeAim", { Text = "Explosion Aim", Tooltip = "Aims the explosion at the biggest group of enemies in her range when she casts. Off = her own spot.", Default = cfg.nuke_aim ~= false, Callback = function(v) cfg.nuke_aim = v Core.save_config() end })
    local bud = Hub.Units and Hub.Units.box("buddha_evolved")
    ;(bud or box):AddDropdown("AbilityBuddhaForm", { Text = "Buddha Weapon", Tooltip = "The weapon Smart Auto Ability keeps every Buddha in. Staff attacks fastest, Sword hits 50% harder and reaches 50% further but attacks half as often. Works from upgrade 3.", Values = FORMS, Default = cfg.buddha_form, Callback = function(v) cfg.buddha_form = v Core.save_config() end })
    local shadow = Hub.Units and Hub.Units.box("homura_evolved")
    ;(shadow or box):AddSlider("AbilityGap", { Text = "Shadowgirl Min Gap (s)", Tooltip = "The shortest wait between two of her time stops, so the next one does not land on enemies that cannot be stopped again yet. 12 = her 4 s stop + 8 s immunity. Lower it to stop more often.", Default = cfg.gap, Min = 0, Max = 30, Rounding = 1, Callback = function(v) cfg.gap = v Core.save_config() end })
end

if Hub.mode ~= "match" then return Abilities end

-- Runtime ------------------------------------------------------------------------------------------------
-- Only hotbar units: summons (Erwin's aot_generic scouts) also carry an active_attack stat, and casting
-- them failed twice a second (406 failed calls in one match, 2026-10-23).
local hotbarIds = {}
for _, id in equippedIds do hotbarIds[id] = true end
task.spawn(function()
    for _ = 1, 30 do
        local ok, ids = pcall(equipped)
        if ok and #ids > 0 then for _, id in ids do hotbarIds[id] = true end return end
        task.wait(1)
    end
end)

local function mine()
    local out = {}
    local folder = workspace:FindFirstChild("_UNITS")
    for _, u in folder and folder:GetChildren() or {} do
        local st = u:FindFirstChild("_stats")
        local owner = st and st:FindFirstChild("player")
        local aa = st and st:FindFirstChild("active_attack")
        if owner and owner.Value == LP and st:FindFirstChild("id") and hotbarIds[st.id.Value] and aa and aa.Value ~= "" and aa.Value ~= "nil" and not (Core.config.autoplay and Core.config.autoplay.fuse and tostring(aa.Value):find("fusion")) then -- no ability: the game stores the text "nil"; the fusion is Auto Play's (Auto Fuse picks the unit)
            table.insert(out, u)
        end
    end
    return out
end
local function cooldown(u)
    local cd = u._stats:FindFirstChild("active_attack_cooldown")
    return cd and cd.Value or 60
end
-- last_active_cast is on the tick() clock (verified).
local function ready(u)
    local last = u._stats:FindFirstChild("last_active_cast")
    return not last or tick() >= last.Value + cooldown(u)
end
local function enemyNear(u)
    local st = u._stats
    local r = (st:FindFirstChild("range") and st.range.Value or 20) + 2
    local p = u:GetPivot().Position
    for _, e in workspace._UNITS:GetChildren() do
        local es = e:FindFirstChild("_stats")
        local owner = es and es:FindFirstChild("player")
        if owner and owner.Value == nil then
            local h = e:FindFirstChildOfClass("Humanoid")
            if (not h or h.Health > 0) and (e:GetPivot().Position - p).Magnitude <= r then return true end
        end
    end
    return false
end

local lastPress = {} -- model -> os.clock() of our last press (toggle abilities have a short press cooldown)
local failedAt = {} -- model -> os.clock() of the last refused cast; such a unit waits 5 s
local function cast(u, why)
    if os.clock() - (failedAt[u] or -99) < 5 then return false end
    lastPress[u] = os.clock()
    local ok, res = pcall(Game.invoke, "use_active_attack", u)
    if not ok or res ~= true then
        failedAt[u] = os.clock()
        -- what the unit looked like when the server said no (cooldown stat, time since its last cast, active buffs), to find why
        local st, on = u._stats, {}
        for _, b in u:FindFirstChild("_buffs") and u._buffs:GetChildren() or {} do
            if b:IsA("ValueBase") and b.Name ~= "damage_buff__magic" and b.Name ~= "damage_buff__physical" and tonumber(b.Value) and b.Value ~= 0 then table.insert(on, b.Name) end
        end
        local last, q = st:FindFirstChild("last_active_cast"), st:FindFirstChild("active_queued_or_using")
        Core.log("ability", st.id.Value, why, "->", tostring(res), ("cd %.2f since %.1f queued %s buffs %s"):format(cooldown(u), last and tick() - last.Value or -1, tostring(q and q.Value), table.concat(on, ",")))
        return false
    end
    return true
end

-- Buff timing guard. A cast that lands at (or just before) a copy's buff expiry does not renew that copy and
-- it then stays bare for ~30 s: seen live 2026-10-25 (cast at the exact expiry, 3 of 4 buffed for 30 s). With
-- a 60 s cooldown and 30 s buffs there is no slack, so a cast waits while another copy's buff is about to
-- expire, or is past its expected expiry but still on, and goes right after it turns off.
local BUFF_KEY = { erwin = "damage_buff__physical", wendy = "damage_buff__magic", leafa_evolved = "damage_buff__magic" }
local BUFF_LEN = 30 -- Erwin: buff_time = 30 in the buff_on payload; the logged "buff length" lines check it
local onAt, tracked = {}, {} -- model -> os.clock() its buff turned on (seen); models the chain tracks
local function buffOn(u)
    local b = u:FindFirstChild("_buffs")
    b = b and b:FindFirstChild(BUFF_KEY[u._stats.id.Value] or "")
    return b ~= nil and b.Value > 0
end
task.spawn(function()
    while alive() do
        for u in tracked do
            if u.Parent ~= workspace._UNITS then tracked[u], onAt[u] = nil, nil
            elseif buffOn(u) then onAt[u] = onAt[u] or os.clock()
            else
                -- only a length that is off: the normal 30 s one was 19,809 log lines in 3 days
                local len = onAt[u] and os.clock() - onAt[u] or 0
                if len > 1 and math.abs(len - BUFF_LEN) > 1 then Core.log("buff length", ("%.2f"):format(len)) end
                onAt[u] = nil
            end
        end
        task.wait(0.05)
    end
end)
local function holdForExpiry(u, units)
    for _, o in units do
        local at = o ~= u and onAt[o]
        if at then
            local left = at + BUFF_LEN - os.clock()
            if left < 0.6 and left > -1.0 then return true end -- gives up 1 s past the estimate (estimate wrong)
        end
    end
    return false
end

-- Buff chain per unit id: 4 copies, pair casts 2 s apart, second pair 30 s after the first; the next cycle
-- starts one period (max cooldown of the 4, at least 60 s) after the first cast. Waits for readiness.
-- Cast offsets (s after the chain's first cast), chosen for the live cooldown. The fixed 0 / 2 / 30 / 32 only works at
-- a 60 s cooldown. With a +SPA% curse (63.46 s seen live 2026-11-02) the second pair lands after the first pair's buffs
-- expired, so its first caster casts bare every cycle and the chain never climbs past 25% / 56% (reconstructed from the
-- buff_on events: tools/erwin-sim/analyze_run.py). This is the model's choice (tools/erwin-sim/margin.py, choose.py):
-- the best of a candidate grid by average damage-dealer buff, ranked again under the expiry quirk margin (a cast within
-- EPS of a target's expiry does not renew it) and +-0.3 s of timing jitter. Cooldowns up to 60.5 s keep the schedule
-- proven live.
local PROVEN = { 0, 2, 30, 32 }
local BUFF_BASE, JITTER = 0.25, 0.3
local function uptimeOf(offs, cd, eps)
    local periods = 12
    local casts = {}
    for k = 0, periods - 1 do for i = 1, 4 do casts[#casts + 1] = { offs[i] + cd * k, i } end end
    table.sort(casts, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    local tier, exp, dpsExp, segs = {}, {}, nil, {}
    for _, c in casts do
        local t, i = c[1], c[2]
        local mine = (exp[i] and exp[i] > t) and tier[i] or 0
        for j = 1, 4 do
            if j ~= i and not (exp[j] and exp[j] + eps > t) then tier[j], exp[j] = mine + 1, t + BUFF_LEN end
        end
        if not (dpsExp and dpsExp + eps > t) then
            dpsExp = t + BUFF_LEN
            table.insert(segs, { t, t + BUFF_LEN, math.min(1, (1 + BUFF_BASE) ^ (mine + 1) - 1) })
        end
    end
    local a, z, sum = (periods - 4) * cd, (periods - 1) * cd, 0
    for _, s in segs do sum += math.max(0, math.min(z, s[2]) - math.max(a, s[1])) * s[3] end
    return sum / (z - a)
end
local function robustScore(offs, cd)
    local tot, n = 0, 0
    for _, eps in { 0, 0.3, 0.6 } do
        tot += uptimeOf(offs, cd, eps) n += 1
        for k = 2, 4 do
            for _, d in { -JITTER, JITTER } do
                local o = { table.unpack(offs) }
                o[k] += d
                tot += uptimeOf(o, cd, eps) n += 1
            end
        end
    end
    return tot / n
end
local function computePlan(cd)
    local cands, n = {}, 0
    local o4max = math.floor((math.min(cd + 8, 75) - 26) / 0.5)
    for _, o2 in { 1.5, 2, 3, 4, 6 } do
        for k3 = 0, 23 do
            for k4 = 0, o4max do
                local offs = { 0, o2, 29.5 + 0.5 * k3, 26 + 0.5 * k4 }
                table.insert(cands, { uptimeOf(offs, cd, 0.3), offs })
                n += 1
                if n % 400 == 0 then task.wait() end -- ~1 s in total: do not hold a frame
            end
        end
    end
    table.sort(cands, function(a, b)
        if a[1] ~= b[1] then return a[1] > b[1] end
        for k = 2, 4 do if a[2][k] ~= b[2][k] then return a[2][k] > b[2][k] end end
        return false
    end)
    local best, bestScore
    for i = 1, math.min(60, #cands) do
        local sc = robustScore(cands[i][2], cd)
        if not bestScore or sc > bestScore then best, bestScore = cands[i][2], sc end
        task.wait()
    end
    table.sort(best) -- the copies are interchangeable: slots in time order
    return best, bestScore
end
local plans = {} -- cooldown in 0.01 s -> offsets, or false while it is being computed
-- Offsets for a cooldown; nil while the plan is still being computed (the caller waits a pass).
local function planFor(cd)
    if cd <= 60.5 then return PROVEN end
    local key = math.floor(cd * 100 + 0.5)
    local p = plans[key]
    if p == nil then
        plans[key] = false
        task.spawn(function()
            local ok, offs, score = pcall(computePlan, key / 100)
            if ok then
                plans[key] = offs
                Core.log("buff chain plan", ("cooldown %.2f"):format(key / 100), "offsets", table.concat(offs, " / "), ("model %.1f%%"):format(score * 100))
            else
                plans[key] = PROVEN
                Core.log("ERROR buff chain plan", offs)
            end
        end)
    end
    return p or nil
end
local chains = {} -- id -> { units = {4}, key, step, anchor }
local function runChain(id, units)
    -- Hold until 4 copies (Nousigi too): early base casts lock targets on a weak buff for 30 s (user, 2026-10-23).
    if #units < 4 then chains[id] = nil return end
    -- Copies share a model name and _stats.uuid (one owned unit); the per-placement _SPAWN_UNIT_UUID
    -- attribute tells them apart, so a sold + replaced copy rebuilds the chain.
    local function uid(u) return tostring(u:GetAttribute("_SPAWN_UNIT_UUID") or u:GetDebugId()) end
    table.sort(units, function(a, b) return uid(a) < uid(b) end)
    local four = { table.unpack(units, 1, 4) }
    for _, u in four do tracked[u] = true end
    local key = table.concat({ uid(four[1]), uid(four[2]), uid(four[3]), uid(four[4]) }, "|")
    local c = chains[id]
    if not c or c.key ~= key then
        -- New chain: give the slots (0, 2, 30, 32 s) to the copies in the order they become ready and start
        -- at the earliest time every copy is ready for its slot. With period = cooldown, a copy that started
        -- late would otherwise stay late every cycle.
        -- One time per copy, taken once: a comparator that reads the clock is inconsistent for copies that
        -- are all ready now (fresh, never cast) and makes table.sort throw "invalid order function".
        local cdMax = 60
        for _, u in four do cdMax = math.max(cdMax, cooldown(u)) end
        local offs = planFor(cdMax)
        if not offs then return end -- schedule for this cooldown is still being computed: next pass
        local now = os.clock()
        local at = {}
        for _, u in four do
            local last = u._stats:FindFirstChild("last_active_cast")
            at[u] = math.max(now, last and now + (last.Value + cooldown(u) - tick()) or now)
        end
        table.sort(four, function(a, b) return at[a] < at[b] end)
        local anchor = now
        for i, u in four do anchor = math.max(anchor, at[u] - offs[i]) end
        c = { units = four, key = key, step = 1, anchor = anchor, offs = offs, cd = cdMax }
        chains[id] = c
        Core.log("buff chain", id, ("starts in %.1fs"):format(anchor - now), "offsets", table.concat(offs, " / "), ("cooldown %.2f"):format(cdMax))
    end
    local u = c.units[c.step]
    local due = c.anchor and c.anchor + c.offs[c.step] or 0
    local done = false
    if os.clock() >= due and ready(u) and not holdForExpiry(u, c.units) then
        done = cast(u, "chain " .. c.step)
        if not done then -- refused (or still blocked from a refusal): a later copy that is ready takes this slot
            for j = c.step + 1, 4 do
                local o = c.units[j]
                if ready(o) and cast(o, "chain " .. c.step .. " (swap)") then
                    c.units[c.step], c.units[j], done = o, u, true
                    break
                end
            end
        end
    end
    if done then
        if c.step == 1 then c.anchor = os.clock() end -- offsets count from the real first cast
        c.step += 1
        if c.step > 4 then
            local period = 60
            for _, m in c.units do period = math.max(period, cooldown(m)) end
            if math.abs(period - c.cd) > 0.25 then -- cooldown changed (curse, upgrade): re-plan when ready
                local o = planFor(period)
                if o then c.offs, c.cd = o, period end
            end
            c.step, c.anchor = 1, c.anchor + period -- next cycle's first cast is due one period later
        end
    end
end

-- Rotation (spaced): one cast per turn, round-robin over the copies in a stable order; a turn comes every
-- max(cooldown / copies, Min gap) seconds while an enemy is in range. The next copy in order goes first;
-- if it is not ready, any ready copy takes the turn. Cooldowns are read live (they shrink with upgrades).
local rotations = {} -- id -> { last = os.clock() of the last cast, i = next index }
local function runRotation(id, units)
    table.sort(units, function(a, b) return tostring(a:GetAttribute("_SPAWN_UNIT_UUID")) < tostring(b:GetAttribute("_SPAWN_UNIT_UUID")) end)
    local r = rotations[id] or { last = -1e9, i = 1 }
    rotations[id] = r
    local cd = math.huge
    for _, u in units do cd = math.min(cd, cooldown(u)) end
    if os.clock() - r.last < math.max(cd / #units, cfg.gap) then return end
    local wanted = false
    for _, u in units do if enemyNear(u) then wanted = true break end end
    if not wanted then return end
    r.i = (r.i - 1) % #units + 1
    local pick = ready(units[r.i]) and units[r.i]
    if not pick then for _, u in units do if ready(u) then pick = u break end end end
    if pick and cast(pick, "rotation") then
        r.last = os.clock()
        r.i = table.find(units, pick) % #units + 1
    end
end

-- Buff cover (Trickster (Release), kisuke_evolved): one cast buffs every ally for 30 s (+20% range, 10% faster attacks), and a cast while that
-- buff is on is IGNORED: tested live 2026-11-17, a second copy cast 12 s into the buff did not extend it, the buff ended 30.3 s after the first
-- cast and the second copy's cooldown (90 s) was spent for nothing. So a ready copy casts right after the last buff has ended: with 3 copies
-- (3 x 30 s = the 90 s cooldown) the buff is up all but a fraction of a second per 30 s; with fewer copies the cooldown is the limit. The end is
-- estimated from the newest `last_active_cast` of the copies (it also counts casts we did not make); while a copy still shows the buff we wait
-- up to 1 s more. Only while an enemy is alive (the buff is wasted on an empty map).
local COVER_LEN = 30
local function lastCast(u) local l = u._stats:FindFirstChild("last_active_cast") return l and l.Value or -1e9 end
local function anyEnemy()
    for _, e in workspace._UNITS:GetChildren() do
        local es = e:FindFirstChild("_stats")
        local owner = es and es:FindFirstChild("player")
        if owner and owner.Value == nil then
            local h = e:FindFirstChildOfClass("Humanoid")
            if not h or h.Health > 0 then return true end
        end
    end
    return false
end
local function runCover(id, units)
    local newest = -1e9
    for _, u in units do newest = math.max(newest, lastCast(u)) end
    local left = newest + COVER_LEN - tick()
    if left > 0 then return end -- the buff is still on
    if left > -1 then
        for _, u in units do
            local b = u:FindFirstChild("_buffs") and u._buffs:FindFirstChild("range_buff")
            if b and b.Value ~= 0 then return end -- still shown on the copy: the estimate is early
        end
    end
    if not anyEnemy() then return end
    local pick
    for _, u in units do
        if ready(u) and (not pick or lastCast(u) < lastCast(pick)) then pick = u end -- the copy that has waited longest
    end
    if pick then cast(pick, "cover") end
end

-- Meter rotation (toggle abilities with a draining bar, e.g. Snow Reaper): one on at a time while enemies
-- are in range; when its bar is low, turn on the fullest idle one, then the low one off. Tested 2026-10-23.
-- Measured live 2026-11-02 (3 copies, `unit_bar`): drain about 5/s while on, refill about 2.5/s while off, and a refill pause of about 3 s after a bar hits 0.
-- With 12 / 30 (kept: measured 92% on over 200 s with enemies always in range, the gaps being handoffs that wait for a bar of 30). A try at 8 / 4
-- to close those gaps was not validated (its test window was dominated by a round restart), so it is not used. UNVERIFIED: whether lower
-- thresholds reach more than 92%; the rates (drain 5/s, refill 2.5/s) make 100% a zero-slack case for 3 copies.
-- The meter stat is `unit_bar` since the Summer 2026 update (was rukia_bankai_active_bar). With the old name only, every bar read as 100 and the
-- rotation never switched: one copy flickered on and off at an empty bar while two full copies sat idle (seen live 2026-11-02).
local SWITCH_AT, MIN_START, PRESS_CD = 12, 30, 4.2
local function barOf(u)
    local bar = u._stats:FindFirstChild("unit_bar")
    if bar then return bar.Value end
    for _, c in u._stats:GetChildren() do if c.Name:find("_active_bar$") then return c.Value end end
    return 100
end
local function isOn(u) return tostring(u._stats.active_attack.Value):sub(-4) == ":off" end
local function canPress(u) return os.clock() - (lastPress[u] or -99) >= PRESS_CD end
local function runMeter(units)
    local on, idle, wanted = {}, {}, false
    for _, u in units do
        table.insert(isOn(u) and on or idle, u)
        if enemyNear(u) then wanted = true end
    end
    table.sort(idle, function(a, b) return barOf(a) > barOf(b) end)
    if not wanted then
        for _, u in on do if canPress(u) then cast(u, "meter off, no enemies") end end
    elseif #on == 0 then
        local b = idle[1]
        if b and barOf(b) >= MIN_START and canPress(b) then cast(b, "meter start") end
    elseif #on == 1 then
        local b = idle[1]
        if barOf(on[1]) <= SWITCH_AT and b and barOf(b) >= MIN_START and canPress(b) then cast(b, "meter next") end
    else
        table.sort(on, function(a, b) return barOf(a) < barOf(b) end)
        if canPress(on[1]) then cast(on[1], "meter handoff off") end
    end
end

-- Nuke at spot (Explosion Mage (Archdemon), megumin_evolved): her active only picks the spot she attacks (user, 2026-11-20: it is used immediately and the
-- spot stays until it is changed). The game's client clamps the pick to her range around her `formation_goal` (Y = the ground there) and calls
-- `use_active_attack(unit, { aoe_point = Vector3 })` (PlacementServiceClient._on_select_spot, AttacksCustomService _pick_aoe_point). Smart sends that call
-- with the spot at her own feet (distance 0, always in range) the moment she is placed and again every time it is off cooldown; no enemy check.
-- UNVERIFIED live: nobody on the team owns her, and her attack data (`megumin:*`) is not on the client (not in Data.Attacks), so the ability's unlock
-- level and the server's checks are unknown.
local NUKE_ID = "megumin_evolved"
local nukeAt, nukeOk, nukeFails = {}, {}, {} -- model -> os.clock() of the last try / accepted count / refused count (logging is capped)
local UnitCore
-- Explosion Aim (CartiHub parity, 2026-12-03): instead of her own feet the spot goes where the most enemies stand inside her range right now (live: her active
-- is `megumin:explosion_site`, unlocks at upgrade 6, cooldown 60 s; the server accepted a spot and snapped its height). Falls back to her own spot with no enemy
-- in range. shortcut: AIM_R (how far around a candidate an enemy counts) is a guess, her blast radius is not in the client data; measure it, then set it.
local AIM_R = 10
local function nukeSpot(u)
    local arena = workspace:FindFirstChild("_arena")
    local base = arena and arena:GetAttribute("_base_centre")
    if typeof(base) == "Vector3" then
        local floorY = tonumber(arena:GetAttribute("_floor_y")) or base.Y
        return Vector3.new(base.X, floorY, base.Z)
    end
    UnitCore = UnitCore or Game.loader().load_core_service(script, "UnitServiceCore")
    local fg = u._stats:FindFirstChild("formation_goal")
    local goal = fg and fg.Value or u:GetPivot()
    local own = Vector3.new(goal.Position.X, UnitCore.get_ground(u, goal).Y, goal.Position.Z)
    if cfg.nuke_aim == false then return own end
    local range = u._stats:FindFirstChild("range") and u._stats.range.Value or 18
    local foes = {}
    for _, e in workspace._UNITS:GetChildren() do
        local es = e:FindFirstChild("_stats")
        local owner = es and es:FindFirstChild("player")
        if owner and owner.Value == nil then
            local h = e:FindFirstChildOfClass("Humanoid")
            local p = e:GetPivot().Position
            if (not h or h.Health > 0) and (Vector3.new(p.X, 0, p.Z) - Vector3.new(own.X, 0, own.Z)).Magnitude <= range then table.insert(foes, Vector3.new(p.X, own.Y, p.Z)) end
        end
    end
    local best, bestN, bestD = own, 0, math.huge
    for _, c in foes do
        local n = 0
        for _, f in foes do if (Vector3.new(f.X, 0, f.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude <= AIM_R then n += 1 end end
        local d = (Vector3.new(c.X, 0, c.Z) - Vector3.new(own.X, 0, own.Z)).Magnitude
        if n > bestN or (n == bestN and d < bestD) then best, bestN, bestD = c, n, d end
    end
    return best
end
local function runNuke()
    for _, u in workspace._UNITS:GetChildren() do
        local st = u:FindFirstChild("_stats")
        local owner = st and st:FindFirstChild("player")
        if owner and owner.Value == LP and st:FindFirstChild("id") and st.id.Value == NUKE_ID
            and st:FindFirstChild("active_attack") and st.active_attack.Value ~= "nil" and st.active_attack.Value ~= "" -- her active unlocks with an upgrade (live: still "nil" at upgrade 5)
            and os.clock() - (nukeAt[u] or -99) >= 5 and ready(u) then
            nukeAt[u] = os.clock()
            local ok, spot = pcall(nukeSpot, u)
            local res = spot
            if ok then ok, res = pcall(Game.invoke, "use_active_attack", u, { aoe_point = spot }) end
            if ok and res == true then
                nukeOk[u] = (nukeOk[u] or 0) + 1
                if nukeOk[u] <= 3 then
                    Core.log("ability", NUKE_ID, "spot", tostring(spot), "-> true")
                    task.delay(1, function() Core.log("ability", NUKE_ID, "server spot after 1 s:", tostring(u:GetAttribute("_aoe_point"))) end)
                end
            else
                nukeFails[u] = (nukeFails[u] or 0) + 1
                if nukeFails[u] <= 3 then Core.log("ability", NUKE_ID, "spot refused:", tostring(spot), "->", tostring(res)) end
            end
        end
    end
end

-- Griffin (Ascension) "Sacrifice" (user, 2026-11-29): his ability sacrifices every unit in his range, and he turns into his buff form when those
-- units cost 100k yen or more. The sacrifice is the buff unit on the hotbar (Erwin, Wendy, Elfy): the copies standing in his range are upgraded
-- to the cheapest spread that lands just over 100k, then he casts, only when no other hotbar unit is in his range (it would be lost too).
-- Spread at data prices, Erwin x6: 6 6 6 5 5 3 = 100,150; with Idol's -20% upgrade discount: all six at max = 105,450. UNVERIFIED live: the cast
-- (no argument assumed) and whether total_spent holds the discounted price.
local GRIFFIN, SAC_YEN = "femto_egg", 100000
local SAC_IDS = { erwin = true, wendy = true, leafa_evolved = true, leafa = true }
local function spentAt(def, lvl, scale, upMul)
    local c = 0
    for i = 1, lvl do c += def.upgrade[i].cost end
    return (def.cost + c * (upMul or 1)) * scale
end
-- Levels per copy (highest first) with the smallest total >= 100k; nil when out of reach. upMul = upgrade price factor (Idol), placements are not discounted.
function Abilities.spread(def, scale, maxCopies, upMul)
    local best, bestSum
    local function walk(levels, from, sum)
        if sum >= SAC_YEN then
            if not bestSum or sum < bestSum then best, bestSum = table.clone(levels), sum end
            return
        end
        if #levels == maxCopies then return end
        for l = from, 0, -1 do
            table.insert(levels, l)
            walk(levels, l, sum + spentAt(def, l, scale, upMul))
            table.remove(levels)
        end
    end
    walk({}, #def.upgrade, 0)
    return best, bestSum
end
local function allMine()
    local out = {}
    for _, m in workspace._UNITS:GetChildren() do
        local st = m:FindFirstChild("_stats")
        local p = st and st:FindFirstChild("player")
        if p and p.Value == LP and st:FindFirstChild("id") then table.insert(out, m) end
    end
    return out
end
local function upgradeFactor(units) -- Idol's discount at her current level (her aura's upgrade_cost_buff), 1 without her
    local f = 1
    for _, m in units do
        local id = m._stats.id.Value
        if tostring(id):find("^hoshino") and defs[id] then
            local l = m._stats.upgrade.Value
            local aura = l > 0 and defs[id].upgrade[l].aura_buff or defs[id].aura_buff
            for _, b in aura and aura.buffs or {} do if b.name == "upgrade_cost_buff" then f = 1 + (b.params.cost_add or 0) end end
        end
    end
    return f
end
local sacPlan, sacAt, sacHeld = nil, 0, false
-- a seamless replay starts a new round in the same match: Griffin is placed and sacrificed again
task.spawn(function()
    local fin = workspace:WaitForChild("_DATA", 30)
    fin = fin and fin:WaitForChild("GameFinished", 10)
    if fin then table.insert(Hub.connections, fin.Changed:Connect(function(v) if not v then Abilities.sacrificed, sacPlan, sacHeld = nil, nil, false end end)) end
end)
local function runSacrifice()
    if os.clock() - sacAt < 1 then return end
    sacAt = os.clock()
    local units = allMine()
    local g
    for _, m in units do if m._stats.id.Value == GRIFFIN then g = m break end end
    if not g then return end
    local range, gp = g._stats.range.Value, g:GetPivot().Position
    local near, spent, foreign = {}, 0, false
    for _, m in units do
        if m ~= g and (m:GetPivot().Position - gp).Magnitude <= range then
            local id = m._stats.id.Value
            spent += m._stats.total_spent.Value
            -- units the buffers summon (Erwin's aot_generic soldiers) are not on the hotbar and cost nothing: they do not hold the sacrifice
            if SAC_IDS[id] and hotbarIds[id] then table.insert(near, m) elseif hotbarIds[id] then foreign = true end
        end
    end
    if spent >= SAC_YEN then
        if foreign then
            if not sacHeld then Core.log("ability griffin: a unit that is not the buffer is in his range, sacrifice held") sacHeld = true end
            return
        end
        Core.log(("ability griffin: sacrifice, %d yen in range (%d units)"):format(spent, #near))
        pcall(Game.invoke, "use_active_attack", g)
        Abilities.sacrificed = true -- read by Takedown Farm: the Erwins vanish a moment before his new model appears (one was re-placed at his spot, live)
        sacAt = os.clock() + 2
        return
    end
    if #near == 0 then return end
    if not sacPlan then
        local scale = 1
        pcall(function() scale = workspace._DATA.LevelModifiers.player_cost_scale.Value end)
        local total
        sacPlan, total = Abilities.spread(defs[near[1]._stats.id.Value], scale, 6, upgradeFactor(units))
        if sacPlan then Core.log("ability griffin: buffer levels", table.concat(sacPlan, " "), "=", math.floor(total), "yen") end
    end
    -- the copies already highest get the highest planned levels; past the plan (prices off) the lowest copy goes up one
    table.sort(near, function(a, b) return a._stats.upgrade.Value > b._stats.upgrade.Value end)
    local pick
    for i, m in near do
        if sacPlan and sacPlan[i] and m._stats.upgrade.Value < sacPlan[i] then pick = m break end
    end
    if not pick and #near >= 6 then
        for i = #near, 1, -1 do
            if near[i]._stats.upgrade.Value < near[i]._stats.max_upgrade.Value then pick = near[i] break end
        end
    end
    if pick then pcall(Game.invoke, "upgrade_unit_ingame", pick) end -- refused for money costs nothing: tried again next second
end

-- Weapon form (Buddha): each cast moves to the next weapon, so the copies that are not in the chosen form get one cast per pass (1.5 s apart, his
-- active cooldown is 0.9 s) until `primary_attack` says the form is right.
local formAt = {}
local function runForm(units)
    local want = table.find(FORMS, cfg.buddha_form) or 1
    for _, u in units do
        local pa = u._stats:FindFirstChild("primary_attack")
        local cur = pa and ({ ["buddha:one"] = 1, ["buddha:two"] = 2, ["buddha:three"] = 3 })[pa.Value]
        if cur and cur ~= want and os.clock() - (formAt[u] or -99) >= 1.5 and ready(u) then
            formAt[u] = os.clock()
            cast(u, "weapon form")
        end
    end
end

-- Storm Ark (Enel (Rumble), `enel:ship`, 60 s cooldown, castable from upgrade 0; live on rubithhh 2026-12-06): a cast spawns one Storm Ark for the whole player
-- and it stays out for minutes. A cast while one is out still returns true, spawns nothing and uses up the 60 s cooldown, so only cast when none of ours is out.
local function arkOut()
    for _, e in workspace._UNITS:GetChildren() do
        local st = e:FindFirstChild("_stats")
        local id, owner = st and st:FindFirstChild("id"), st and st:FindFirstChild("player")
        if id and id.Value == "enel_ship" and owner and owner.Value == LP then return true end
    end
    return false
end
local arkAt = -99
local function runArk(units)
    if os.clock() - arkAt < 3 or arkOut() then return end
    for _, u in units do
        if ready(u) and cast(u, "storm ark") then arkAt = os.clock() return end
    end
end

-- One pass over our units. The whole pass is protected: an error outside the per-unit pcall used to end
-- this loop for the rest of the match with nothing logged (Elfy never cast, 2026-10-25).
local function pass()
    if smartOn(GRIFFIN) then -- own scan: the sacrifice reads every unit in his range, not only ones with an ability
        local ok, err = pcall(runSacrifice)
        if not ok then Core.log("ERROR ability griffin", err) end
    end
    if smartOn(NUKE_ID) then -- own scan: mine() only lists units whose active_attack stat is set, which is unknown for her
        local ok, err = pcall(runNuke)
        if not ok then Core.log("ERROR ability nuke", err) end
    end
    local byId = {}
    for _, u in mine() do
        local id = u._stats.id.Value
        byId[id] = byId[id] or {}
        table.insert(byId[id], u)
    end
    for id, units in byId do
        local ok, err = pcall(function()
            if id == NUKE_ID then return end -- only the nuke rule casts her: a cast without a spot is refused
            if id == GRIFFIN then return end -- only the Sacrifice rule casts him: a cast throws away whatever stands in his range
            if id == "buddha_evolved" then -- every cast changes his weapon: only the form rule casts him
                if smartOn(id) then runForm(units) end
                return
            end
            if id == "enel_ship" then return end
            if id == "enel_evolved" then -- Normal Auto Ability would burn the cooldown on casts that spawn nothing: both modes use the ship rule
                if smartOn(id) or cfg.normal then runArk(units) end
                return
            end
            if smartOn(id) then
                local rule = SMART[id]
                if rule == "Buff chain" then runChain(id, units)
                elseif rule == "Buff cover" then runCover(id, units)
                elseif rule == "Rotation (spaced)" then runRotation(id, units)
                else runMeter(units) end
            elseif cfg.normal then
                for _, u in units do if ready(u) then cast(u, "normal") end end
            end
        end)
        if not ok then Core.log("ERROR ability", id, err) end
    end
end
local lastErr
task.spawn(function()
    while alive() do
        if cfg.smart or cfg.normal then
            local ok, err = pcall(pass)
            if not ok and tostring(err) ~= lastErr then lastErr = tostring(err) Core.log("ERROR ability loop", lastErr) end
        end
        task.wait(0.25)
    end
end)

return Abilities
