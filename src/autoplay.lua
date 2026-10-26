-- Auto Play (Auto Play tab): places and upgrades the hotbar units with no recorded macro. docs/features/auto-play.md
-- Options live in Core.config.autoplay (hub.json) so they survive teleports.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local LP = game:GetService("Players").LocalPlayer
local env = getgenv()

local function six(f) local t = {} for i = 1, 6 do t[i] = f(i) end return t end
local cfg = Core.config.autoplay or {}
Core.config.autoplay = cfg
local defaults = {
    enable = false, upgrade = false, upgrade_place = false, focus_farm = false,
    order = six(function(i) return i end), wave = six(function() return 0 end), limit = six(function() return 0 end),
    ulimit = six(function() return 0 end), uorder = six(function(i) return i end),
    method = "Hotbar left to right (until Max)",
    distance = 50, hill = 50, margin = 0.3, threshold = 0,
    kind = {}, mid = {}, slotpos = {}, -- per stage key
}
for k, v in defaults do if cfg[k] == nil then cfg[k] = v end end

local AutoPlay = {}
local METHODS = { "Hotbar left to right (until Max)", "Customize order (Upgrade Order)", "Round robin (lowest level first)" }
local KINDS = { "Path (auto)", "Middle Position" }
local function alive() return env.ZenoHub == Hub end

-- LevelData is set a moment after the match loads.
local level
for _ = 1, 30 do
    level = Hub.mode == "match" and Game.loader().LevelData
    if level or Hub.mode ~= "match" then break end
    task.wait(1)
end
local function stageKey()
    if not level then return "-" end
    local mode, map = Game.stage(level)
    return ("%s | %s | %s"):format(tostring(mode), tostring(map), tostring(level._difficulty))
end

local function setPos(tbl, key, slot, v)
    tbl[key] = tbl[key] or {}
    tbl[key][slot] = v
    Core.save_config()
end

-- UI
local Tabs = Hub.UI and Hub.UI.Tabs
local ui = {}
local function standing()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    return hrp and { hrp.Position.X, hrp.Position.Y, hrp.Position.Z }
end
local function posText(p) return p and ("%.0f, %.0f, %.0f"):format(p[1], p[2], p[3]) or "none" end
if Tabs then
    local lib = Hub.UI.Library
    local function set(key) return function(v) cfg[key] = v Core.save_config() end end
    local function perSlot(box, field, title, min, max)
        for i = 1, 6 do
            box:AddSlider(("AP_%s%d"):format(field, i), { Text = ("%s for Slot %d"):format(title, i), Default = cfg[field][i], Min = min, Max = max, Rounding = 0,
                Callback = function(v) cfg[field][i] = v Core.save_config() end })
        end
    end

    local main = Tabs.AutoPlay:AddLeftGroupbox("Auto Play", "bot")
    main:AddToggle("AutoPlayEnable", { Text = "Auto Play", Tooltip = "Places and upgrades the equipped units around detected or saved positions. A stage macro takes priority when Play Macro is on.", Default = cfg.enable, Callback = function(v)
        set("enable")(v)
        if v and AutoPlay.start then AutoPlay.start() end
    end })
    ui.status = main:AddLabel("Status: -", true)

    local pm = Tabs.AutoPlay:AddLeftGroupbox("Placement Manage", "layout-grid")
    pm:AddLabel("Place Order: lower numbers first, equal ones follow hotbar order.", true)
    perSlot(pm, "order", "Place Order", 1, 6)
    pm:AddLabel("Place Wave: wave a slot starts placing, 0 = any wave.", true)
    perSlot(pm, "wave", "Place Wave", 0, 60)
    pm:AddLabel("Place Limit: 1+ copies, 0 = native limit, -1 = skip the slot.", true)
    perSlot(pm, "limit", "Place Limit", -1, 10)

    local pos = Tabs.AutoPlay:AddRightGroupbox("Position Manage", "map-pin")
    ui.stage = pos:AddLabel("Stage: join a match", true)
    pos:AddSlider("AP_Distance", { Text = "Distance Percentage", Tooltip = "How far along the enemy path to center the units: 0 = enemy spawn, 100 = your base.", Default = cfg.distance, Min = 0, Max = 100, Rounding = 0, Suffix = "%", Callback = set("distance") })
    pos:AddSlider("AP_Hill", { Text = "Hill Percentage", Tooltip = "Share of hybrid units placed on hills (hill-only units always use hills, ground units ground). Ground = the rest.", Default = cfg.hill, Min = 0, Max = 100, Rounding = 0, Suffix = "%", Callback = set("hill") })
    ui.kind = pos:AddDropdown("AP_Kind", { Text = "Placement Type for This Stage", Values = KINDS, Default = KINDS[1], Callback = function(v)
        cfg.kind[stageKey()] = v ~= KINDS[1] and v or nil
        Core.save_config()
    end })
    ui.target = pos:AddDropdown("AP_Target", { Text = "Select Position", Values = { "Middle", "Slot 1", "Slot 2", "Slot 3", "Slot 4", "Slot 5", "Slot 6" }, Default = "Middle" })
    local function targetSlot() local v = ui.target.Value return v == "Middle" and "mid" or tonumber(v:match("%d")) end
    local function assign(p)
        local key, t = stageKey(), targetSlot()
        if t == "mid" then cfg.mid[key] = p else setPos(cfg.slotpos, key, tostring(t), p) end
        Core.save_config()
        if AutoPlay.refreshLabels then AutoPlay.refreshLabels() end
    end
    pos:AddButton({ Text = "Set Position (standing)", Tooltip = "Uses your standing position for the selected target. Middle is the shared center; a slot position overrides it for that slot.", Func = function()
        local p = standing()
        if p then assign(p) else lib:Notify("No character") end
    end })
    pos:AddInput("AP_Coords", { Text = "Set Position Coordinates", Placeholder = "X, Y, Z then Enter", Default = "", Finished = true, Callback = function(v)
        local x, y, z = (v or ""):match("(-?[%d%.]+)[,%s]+(-?[%d%.]+)[,%s]+(-?[%d%.]+)")
        if x then assign({ tonumber(x), tonumber(y), tonumber(z) }) else lib:Notify("Use X, Y, Z") end
    end })
    pos:AddButton({ Text = "Reset Selected Position", Func = function() assign(nil) end })
    pos:AddButton({ Text = "Reset Stage Positions", DoubleClick = true, Func = function()
        local key = stageKey()
        cfg.mid[key], cfg.slotpos[key] = nil, nil
        Core.save_config()
        if AutoPlay.refreshLabels then AutoPlay.refreshLabels() end
    end })
    ui.posinfo = pos:AddLabel("Positions: none", true)

    local map = Tabs.AutoPlay:AddRightGroupbox("Map Config", "ruler")
    map:AddSlider("AP_Gap", { Text = "Place Gap", Tooltip = "Extra studs left between two unit hitboxes (the game only needs them not to touch).", Default = cfg.margin, Min = 0, Max = 6, Rounding = 1, Callback = set("margin") })
    map:AddSlider("AP_Threshold", { Text = "Distance Threshold", Tooltip = "Search radius around the center in studs. 0 = automatic (unit range).", Default = cfg.threshold, Min = 0, Max = 60, Rounding = 0, Callback = set("threshold") })

    local up = Tabs.AutoPlay:AddLeftGroupbox("Auto Upgrade", "arrow-up")
    up:AddToggle("AutoPlayUpgrade", { Text = "Auto Upgrade", Tooltip = "Upgrades placed units while Auto Play is enabled.", Default = cfg.upgrade, Callback = set("upgrade") })
    up:AddToggle("AutoPlayUpgradePlace", { Text = "Upgrade and Place", Tooltip = "One upgrade between placements. Off: finish the eligible placements first.", Default = cfg.upgrade_place, Callback = set("upgrade_place") })
    up:AddToggle("AutoPlayFocusFarm", { Text = "Focus on Farm", Tooltip = "Money units are placed and upgraded first.", Default = cfg.focus_farm, Callback = set("focus_farm") })
    up:AddDropdown("AP_Method", { Text = "Upgrade Method", Values = METHODS, Default = cfg.method, Callback = set("method") })
    up:AddLabel("Upgrade Limit: 1+ stop at that level, 0 = maximum, -1 = after the other units, -2 = never.", true)
    perSlot(up, "ulimit", "Upgrade Limit", -2, 12)
    up:AddLabel("Upgrade Order (Customize method): lower numbers finish first.", true)
    perSlot(up, "uorder", "Upgrade Order", 1, 6)
end

function AutoPlay.refreshLabels()
    if not ui.stage then return end
    local key = stageKey()
    ui.stage:SetText("Stage: " .. key)
    local parts = { "Middle " .. posText(cfg.mid[key]) }
    for slot, p in cfg.slotpos[key] or {} do table.insert(parts, ("Slot %s %s"):format(slot, posText(p))) end
    ui.posinfo:SetText("Positions: " .. table.concat(parts, "; "))
    ui.kind:SetValue(cfg.kind[key] or KINDS[1])
end
if Tabs then pcall(AutoPlay.refreshLabels) end

local function status(text)
    if ui.status then ui.status:SetText("Status: " .. text) end
end

if Hub.mode ~= "match" then return AutoPlay end

------------------------------------------------------------------ match side
local defs = Game.data("Units")
local STEP = 2 -- studs between sampled path points and between candidate cells

-- Hotbar: slot -> { uuid, id, def }. The GUIService session appears a few seconds after the match loads.
local function hotbar()
    local gs = Game.loader().load_client_service(script, "GUIService")
    local col = gs.session.collection.collection_profile_data
    local out = {}
    for slot = 1, 6 do
        local uuid = col.equipped_units[slot] or col.equipped_units[tostring(slot)]
        local u = uuid and col.owned_units[uuid]
        local d = u and defs[u.unit_id]
        if d then out[slot] = { uuid = uuid, id = u.unit_id, def = d, traits = u.traits } end
    end
    return out
end

local function costScale()
    local m = workspace:FindFirstChild("_DATA") and workspace._DATA:FindFirstChild("LevelModifiers")
    local v = m and m:FindFirstChild("player_cost_scale")
    return v and v.Value or 1
end

-- Enemy lanes: _BASES.pve.LANES.<n> holds parts spawn, 1..k, final. Resampled every STEP studs.
local function loadLanes()
    local out = {}
    local root = workspace:FindFirstChild("_BASES") and workspace._BASES:FindFirstChild("pve")
    root = root and root:FindFirstChild("LANES")
    for _, lane in root and root:GetChildren() or {} do
        local num, spawn, final = {}, nil, nil
        for _, p in lane:GetChildren() do
            if p:IsA("BasePart") then
                if p.Name == "spawn" then spawn = p elseif p.Name == "final" then final = p elseif tonumber(p.Name) then table.insert(num, p) end
            end
        end
        table.sort(num, function(a, b) return tonumber(a.Name) < tonumber(b.Name) end)
        local pts = {}
        if spawn then table.insert(pts, spawn.Position) end
        for _, p in num do table.insert(pts, p.Position) end
        if final then table.insert(pts, final.Position) end
        if #pts >= 2 then
            local samples, total = {}, 0
            for i = 1, #pts - 1 do
                local a, b = pts[i], pts[i + 1]
                local len = (b - a).Magnitude
                for d = 0, len - 0.01, STEP do table.insert(samples, a:Lerp(b, d / len)) end
                total += len
            end
            table.insert(samples, pts[#pts])
            table.insert(out, { samples = samples, length = total, base = pts[#pts] })
        end
    end
    return out
end

local lanes, laneAll = {}, {}
local function pathPoint(frac) -- point at fraction of the longest lane
    local best
    for _, l in lanes do if not best or l.length > best.length then best = l end end
    if not best then return nil end
    return best.samples[math.clamp(math.floor(frac * (#best.samples - 1)) + 1, 1, #best.samples)]
end

-- Placement ground, same rule as the game's PlacementCore.is_valid_raycast_hit: ground, hill or other terrain.
local T = workspace:WaitForChild("_terrain")
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
local cells = {} -- cache: "ix,iz" -> { pos, cls = "G" | "H" } or false
local function cell(x, z, y0)
    local ix, iz = math.floor(x / STEP + 0.5), math.floor(z / STEP + 0.5)
    local key = ix .. "," .. iz
    local c = cells[key]
    if c == nil then
        local r = workspace:Raycast(Vector3.new(ix * STEP, y0 + 80, iz * STEP), Vector3.new(0, -400, 0), rp)
        c = false
        if r and r.Instance.Name ~= "_donotplace" then
            local hill = T:FindFirstChild("hill")
            if r.Instance:IsDescendantOf(T.ground) then c = { pos = r.Position, cls = "G" }
            elseif hill and r.Instance:IsDescendantOf(hill) then c = { pos = r.Position, cls = "H" } end
        end
        cells[key] = c
    end
    return c
end

local function myUnits()
    local out = {}
    local folder = workspace:FindFirstChild("_UNITS")
    for _, u in folder and folder:GetChildren() or {} do
        local s = u:FindFirstChild("_stats")
        if s and s:FindFirstChild("player") and s.player.Value == LP and s:FindFirstChild("uuid") then table.insert(out, u) end
    end
    return out
end

local function isFarm(def) return (def.farm_amount or 0) > 0 end

local blacklist = {} -- "ix,iz" -> expiry (os.clock)
local recent = {}    -- { pos, t } for units placed a moment ago that are not in _UNITS yet

-- Best spots for a slot, best first. center = shared target (path point or saved position).
local function candidates(h, center, around, units)
    local def = h.def
    local range = def.range or 10
    local radius = cfg.threshold > 0 and cfg.threshold or math.clamp(range + 6, 10, 40)
    local wantHill
    if def.hill_unit then wantHill = true
    elseif def.hybrid_placement then
        local hills, total = 0, 0
        for _, u in units do
            local d = defs[u._stats.id.Value]
            if d and (d.hybrid_placement) then
                total += 1
                if u:GetAttribute("_ap_hill") then hills += 1 end
            end
        end
        wantHill = total == 0 and cfg.hill >= 50 or (total > 0 and hills / total < cfg.hill / 100)
    else wantHill = false end
    local mates = {}
    if def._show_as_buff_unit then
        for _, u in units do if u._stats.id.Value == h.id then table.insert(mates, u:GetPivot().Position) end end
    end
    local farm = isFarm(def)
    local out = {}
    for dx = -radius, radius, STEP do
        for dz = -radius, radius, STEP do
            if dx * dx + dz * dz <= radius * radius then
                local c = cell(center.X + dx, center.Z + dz, center.Y)
                if c and (c.cls == "H" or not def.hill_unit) then
                    local p = c.pos
                    local cover = 0
                    for _, l in laneAll do
                        -- coverage = sampled path points inside the unit's range (XZ)
                        for _, s in l do
                            local ex, ez = s.X - p.X, s.Z - p.Z
                            if ex * ex + ez * ez <= range * range then cover += 1 end
                        end
                    end
                    local dist = math.sqrt(dx * dx + dz * dz)
                    local score
                    if around then score = -dist - 0.1 * cover -- cluster tightly around a saved position
                    elseif farm then score = -dist - cover -- money units stay off the path
                    else score = cover * STEP - 0.5 * dist end
                    for _, m in mates do score -= (m - p).Magnitude * 0.5 end -- buffers stay in range of each other
                    local hillMatch = (c.cls == "H") == wantHill
                    out[#out + 1] = { pos = p, score = score + (hillMatch and 0 or -1000), cls = c.cls, key = math.floor(p.X / STEP + 0.5) .. "," .. math.floor(p.Z / STEP + 0.5) }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.score > b.score end)
    return out
end
AutoPlay.candidates = candidates

-- The game's placement check (client placement code, 2026-10-25): the unit's hitbox cylinder (radius
-- def.override_hitbox_radius, else about 1.87) must not touch another unit's hitbox, a _road part or a ReplicatedStorage._bounds part (trees).
local function hitR(def) return def.override_hitbox_radius or 1.87 end
local blockers
local function loadBlockers()
    blockers = {}
    local road = workspace:FindFirstChild("_road")
    for _, root in { road, game.ReplicatedStorage:FindFirstChild("_bounds") } do
        for _, d in root and root:GetDescendants() or {} do
            -- shortcut: big mesh copies of the terrain also sit in _bounds; a box test on them blocks everything, so only small bounds parts count (the server's refusal covers the rest).
            if d:IsA("BasePart") and (root == road or d.Size.Magnitude <= 12) then table.insert(blockers, { cf = d.CFrame, half = d.Size / 2 }) end
        end
    end
end
local function blocked(p, r)
    local c = p + Vector3.new(0, 1.3, 0)
    for _, b in blockers do
        local l = b.cf:PointToObjectSpace(c)
        local dx, dy, dz = math.max(math.abs(l.X) - b.half.X, 0), math.max(math.abs(l.Y) - b.half.Y - 1.33, 0), math.max(math.abs(l.Z) - b.half.Z, 0)
        if dx * dx + dy * dy + dz * dz < r * r then return true end
    end
    return false
end

local function freeOf(p, r, units)
    for _, u in units do
        local q = u:GetPivot().Position
        local hb = u:FindFirstChild("_hitbox")
        local ur = hb and hb.Size.Y / 2 or 1.87
        if (Vector3.new(q.X, 0, q.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < r + ur + cfg.margin then return false end
    end
    for i = #recent, 1, -1 do
        if os.clock() - recent[i].t > 3 then table.remove(recent, i)
        elseif (Vector3.new(recent[i].pos.X, 0, recent[i].pos.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < r + recent[i].r + cfg.margin then return false end
    end
    return not blocked(p, r)
end

-- One placement attempt for a hotbar slot. Returns true when a unit was placed.
local slotBlock = {} -- slot -> os.clock() until which the slot is not tried again (all spots refused)
local function place(slot, h, units)
    local key = stageKey()
    local sp = cfg.slotpos[key] and cfg.slotpos[key][tostring(slot)]
    local mid = cfg.mid[key]
    local midV = mid and Vector3.new(mid[1], mid[2], mid[3])
    -- around = cluster tightly on a saved position; otherwise score path coverage near the target point
    local center, around
    if sp then center, around = Vector3.new(sp[1], sp[2], sp[3]), true
    elseif midV and cfg.kind[key] == KINDS[2] then center, around = midV, true
    else center = midV or pathPoint(cfg.distance / 100) end
    if not center then
        local c = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        center = c and c.Position
    end
    if not center then return false, "no position" end
    local list = candidates(h, center, around, units)
    local tries = 0
    for _, c in list do
        if tries >= 16 then break end
        if (blacklist[c.key] or 0) < os.clock() and freeOf(c.pos, hitR(h.def), units) then
            tries += 1
            local look = Vector3.new(center.X, c.pos.Y, center.Z)
            local cf = (look - c.pos).Magnitude > 0.1 and CFrame.lookAt(c.pos, look) or CFrame.new(c.pos)
            if Game.invoke("spawn_unit", h.uuid, cf) == true then
                table.insert(recent, { pos = c.pos, r = hitR(h.def), t = os.clock() })
                Core.log(("autoplay place slot %d %s %s at (%.0f, %.0f) score %.0f try %d wave %s money %.0f"):format(slot, h.id, c.cls, c.pos.X, c.pos.Z, c.score, tries, tostring(workspace._wave_num.Value), LP._stats.resource.Value))
                task.delay(1, function()
                    -- tag the model so the Hill Percentage share counts it
                    for _, u in myUnits() do
                        local q = u:GetPivot().Position
                        if u._stats.uuid.Value == h.uuid and (q.X - c.pos.X) ^ 2 + (q.Z - c.pos.Z) ^ 2 < 1 then u:SetAttribute("_ap_hill", c.cls == "H") end
                    end
                end)
                return true
            end
            blacklist[c.key] = os.clock() + 120
            Core.log(("autoplay refused slot %d %s at (%.0f, %.1f, %.0f)"):format(slot, c.cls, c.pos.X, c.pos.Y, c.pos.Z))
            task.wait(0.1)
        end
    end
    return false, ("no spot (%d candidates, %d tries)"):format(#list, tries)
end

local function slotOf(hb, u)
    local uuid = u._stats.uuid.Value
    for slot, h in hb do if h.uuid == uuid then return slot end end
end

-- spawn_cap, or 1 when the owned unit has a singular trait ("unique": the server refuses a second copy, verified 2026-10-25).
local Traits = Game.data("Traits")
local function placementCap(h)
    for _, t in h.traits or {} do
        if Traits[t.trait] and Traits[t.trait].singular then return 1 end
    end
    return h.def.spawn_cap or 1
end

-- Next slot to place: wave reached, below its limit, not blocked; Place Order then hotbar order, farm first when asked.
local function nextPlacement(hb, units)
    local count = {}
    for _, u in units do count[u._stats.uuid.Value] = (count[u._stats.uuid.Value] or 0) + 1 end
    local wave = workspace._wave_num.Value
    local list = {}
    for slot, h in hb do
        local lim = cfg.limit[slot]
        local cap = lim > 0 and math.min(lim, placementCap(h)) or placementCap(h)
        if lim ~= -1 and wave >= cfg.wave[slot] and (count[h.uuid] or 0) < cap and (slotBlock[slot] or 0) < os.clock() then
            table.insert(list, { slot = slot, h = h, farm = cfg.focus_farm and isFarm(h.def) })
        end
    end
    table.sort(list, function(a, b)
        if a.farm ~= b.farm then return a.farm end
        if cfg.order[a.slot] ~= cfg.order[b.slot] then return cfg.order[a.slot] < cfg.order[b.slot] end
        return a.slot < b.slot
    end)
    return list[1]
end

-- Next unit to upgrade by Upgrade Limit / Method; returns { unit, slot, cost } or nil.
local function nextUpgrade(hb, units)
    local list = {}
    for _, u in units do
        local slot = slotOf(hb, u)
        local lim = slot and cfg.ulimit[slot]
        if slot and lim ~= -2 then
            local st = u._stats
            local lvl, max = st.upgrade.Value, st.max_upgrade.Value
            local goal = lim > 0 and math.min(lim, max) or max
            if lvl < goal then
                table.insert(list, { unit = u, slot = slot, lvl = lvl, late = lim == -1, farm = cfg.focus_farm and isFarm(hb[slot].def) })
            end
        end
    end
    local method = cfg.method
    table.sort(list, function(a, b)
        if a.late ~= b.late then return b.late end
        if a.farm ~= b.farm then return a.farm end
        if method == METHODS[3] then
            if a.lvl ~= b.lvl then return a.lvl < b.lvl end
            return a.slot < b.slot
        end
        local oa, ob = method == METHODS[2] and cfg.uorder[a.slot] or a.slot, method == METHODS[2] and cfg.uorder[b.slot] or b.slot
        if oa ~= ob then return oa < ob end
        if a.slot ~= b.slot then return a.slot < b.slot end
        if a.lvl ~= b.lvl then return a.lvl > b.lvl end -- finish one unit before the next
        return tostring(a.unit) < tostring(b.unit)
    end)
    local pick = list[1]
    if not pick then return nil end
    local up = defs[pick.unit._stats.id.Value]
    local step = up and up.upgrade and up.upgrade[pick.lvl + 1]
    pick.cost = step and step.cost and step.cost * costScale() or 0
    return pick
end

-- A stage macro takes priority when Play Macro is on.
local function macroOwns()
    local m = Core.config.macro
    if not (m and m.play and level and Hub.Macro and Hub.Macro.stageOf) then return false end
    local mode, map = Hub.Macro.stageOf(level)
    return mode and m.stage and m.stage[mode] and m.stage[mode][map] ~= nil
end

local runId = 0
function AutoPlay.stop() runId += 1 status("stopped") end

function AutoPlay.start()
    runId += 1
    local myId = runId
    local function live() return alive() and cfg.enable and runId == myId end
    task.spawn(function()
        local hb
        for _ = 1, 40 do
            local ok, r = pcall(hotbar)
            if ok and next(r) then hb = r break end
            if not live() then return end
            status("waiting for hotbar")
            task.wait(1)
        end
        if not hb then Core.log("ERROR autoplay hotbar unreadable") status("hotbar unreadable") return end
        lanes = loadLanes()
        loadBlockers()
        laneAll = {}
        for _, l in lanes do table.insert(laneAll, l.samples) end
        Core.log("autoplay start", stageKey(), #lanes, "lanes")
        local owed = false -- Upgrade and Place: one upgrade is due after a placement
        while live() do
            local ok, err = pcall(function()
                local finished = workspace:FindFirstChild("_DATA") and workspace._DATA:FindFirstChild("GameFinished")
                if finished and finished.Value then status("match finished") task.wait(2) return end
                if macroOwns() then status("a stage macro is playing") task.wait(1) return end
                local units = myUnits()
                local money = LP._stats.resource.Value
                local want = nextPlacement(hb, units)
                local up = cfg.upgrade and nextUpgrade(hb, units)
                if owed then
                    owed = false
                    if up and money >= up.cost then
                        status(("upgrade slot %d"):format(up.slot))
                        Game.invoke("upgrade_unit_ingame", up.unit)
                        return
                    end
                end
                if want then
                    local cost = want.h.def.cost * costScale()
                    if money < cost then
                        status(("slot %d %s: money %.0f / %.0f"):format(want.slot, want.h.def.name or want.h.id, money, cost))
                        task.wait(0.25)
                        return
                    end
                    local placed, why = place(want.slot, want.h, units)
                    if placed then
                        owed = cfg.upgrade_place and cfg.upgrade
                        status(("placed slot %d %s"):format(want.slot, want.h.def.name or want.h.id))
                    else
                        slotBlock[want.slot] = os.clock() + 10
                        Core.log("autoplay slot", want.slot, want.h.id, "blocked 10 s:", why)
                    end
                    return
                end
                if up then
                    if money < up.cost then
                        status(("upgrade slot %d: money %.0f / %.0f"):format(up.slot, money, up.cost))
                    else
                        status(("upgrade slot %d to %d"):format(up.slot, up.lvl + 1))
                        Game.invoke("upgrade_unit_ingame", up.unit)
                    end
                else
                    status("nothing to do")
                end
            end)
            if not ok then Core.log("ERROR autoplay", err) task.wait(2) end
            task.wait(0.3)
        end
    end)
end

if cfg.enable then AutoPlay.start() end
return AutoPlay
