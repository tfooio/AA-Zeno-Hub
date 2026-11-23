-- Smart Play step 1 (docs/features/smart-play-research.md): an observer that only writes data, it never acts.
-- One JSON line per wave in Data/smartlog/<UserName>.jsonl: what the wave really looked like (enemy hp / speed / flying, base hp, money,
-- own units) next to what the game's static Waves data says, so the forecast model can be fitted from real numbers before any planner exists.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local HttpService = game:GetService("HttpService")
local CS = game:GetService("CollectionService")
local LP = game:GetService("Players").LocalPlayer

local SmartLog = {}
if Hub.mode ~= "match" then return SmartLog end

local dir = Core.paths.data .. "/smartlog"
if not isfolder(dir) then makefolder(dir) end
SmartLog.file = ("%s/%s.jsonl"):format(dir, LP.Name)
local function write(rec)
    rec.user, rec.at = LP.Name, os.time()
    local ok, line = pcall(HttpService.JSONEncode, HttpService, rec)
    if not ok then return end
    line ..= "\n"
    pcall(function() if isfile(SmartLog.file) then appendfile(SmartLog.file, line) else writefile(SmartLog.file, line) end end)
end

-- Static side: the stage's Waves entry (LevelData.waves is a key; infinite stages point at a template).
local function staticWave(ld, n)
    local ok, res = pcall(function()
        local all = Game.data("Waves")
        local entry = type(ld.waves) == "string" and all[ld.waves]
        local tpl = entry and (entry.template and all[entry.template] or entry)
        local w = tpl and tpl.waves and (tpl.waves[n] or tpl.waves[tostring(n)])
        if not w then return nil end
        local out = { diff = w.wave_diff_scale, boss = w.boss_wave, entries = {} }
        for _, e in w.wave or {} do
            local cfg = tpl.initial_unit_configs and tpl.initial_unit_configs[e.unit]
            local ov = cfg and cfg.override_stats -- VERIFIED 2026-11-21: a list holding one table { speed, health, resource_reward }
            local hp = ov and (ov.health or ov[1] and ov[1].health)
            table.insert(out.entries, { u = e.unit, id = cfg and cfg.unit_id, a = e.amount, boss = e.is_boss, hp = hp })
        end
        return out
    end)
    return ok and res or nil
end

local function baseHp()
    local s = Game.state()
    return s.hp, s.max_hp
end

-- An enemy counts only in the wave it first appears in; waves overlap (a boss still alive next wave must not be counted again).
local seenAll = setmetatable({}, { __mode = "k" })
local cur -- the wave being watched: { n, t0, seen = { [enemy] = true }, count, sumHp, maxHp, maxSpeed, flying, reward, minBase, money }
local function begin(n)
    local hp = baseHp()
    cur = { n = n, t0 = os.clock(), seen = seenAll, count = 0, sumHp = 0, maxHp = 0, maxSpeed = 0, flying = 0, reward = 0, startBase = hp, minBase = hp, money = Game.state().money }
end

local function sample()
    local s = Game.state()
    if s.hp and (not cur.minBase or s.hp < cur.minBase) then cur.minBase = s.hp end
    local folder = workspace:FindFirstChild("_UNITS")
    for _, e in folder and folder:GetChildren() or {} do
        local st = e:FindFirstChild("_stats")
        local owner = st and st:FindFirstChild("player")
        if owner and owner.Value == nil and CS:HasTag(e, "pve_units") and not cur.seen[e] then
            cur.seen[e] = true
            local h = e:FindFirstChildOfClass("Humanoid")
            local hp = h and h.MaxHealth or 0
            local sp, rw = st:FindFirstChild("speed"), st:FindFirstChild("resource_reward")
            cur.count += 1
            cur.sumHp += hp
            if hp > cur.maxHp then cur.maxHp = hp end
            if sp and tonumber(sp.Value) and sp.Value > cur.maxSpeed then cur.maxSpeed = sp.Value end
            if rw and tonumber(rw.Value) then cur.reward += rw.Value end
            if CS:HasTag(e, "units_with_passive__Flying") then cur.flying += 1 end
        end
    end
end

-- Own units now: id -> { n, sum of upgrade levels }.
local function ownUnits()
    local out = {}
    local folder = workspace:FindFirstChild("_UNITS")
    for _, u in folder and folder:GetChildren() or {} do
        local st = u:FindFirstChild("_stats")
        local owner, id, up = st and st:FindFirstChild("player"), st and st:FindFirstChild("id"), st and st:FindFirstChild("upgrade")
        if owner and owner.Value == LP and id then
            local o = out[id.Value] or { 0, 0 }
            out[id.Value] = { o[1] + 1, o[2] + (up and tonumber(up.Value) or 0) }
        end
    end
    return out
end

local function finish(extra)
    if not cur or cur.count == 0 and not extra then cur = nil return end
    local ok, ld = pcall(function() return Game.loader().LevelData end)
    ld = ok and ld or {}
    local hp, maxHp = baseHp()
    local rec = {
        type = "wave", level = ld.id, name = ld.name, key = type(ld.waves) == "string" and ld.waves or nil, wave = cur.n,
        secs = math.floor((os.clock() - cur.t0) * 10) / 10,
        enemies = cur.count, sum_hp = cur.sumHp, max_hp = cur.maxHp, max_speed = cur.maxSpeed, flying = cur.flying, reward = cur.reward,
        base_start = cur.startBase, base_min = cur.minBase, base_end = hp, base_max = maxHp, money = cur.money,
        units = ownUnits(), static = staticWave(ld, cur.n),
    }
    for k, v in extra or {} do rec[k] = v end
    write(rec)
    cur = nil
end

local unsub = Core.on("game_finished", function(result)
    pcall(finish, { final = true, victory = type(result) == "table" and result.victory == true })
end)
table.insert(Hub.connections, { Disconnect = unsub })

task.spawn(function()
    local failed
    while getgenv().ZenoHub == Hub do
        local ok, err = pcall(function()
            local n = Game.state().wave
            if type(n) == "number" and n >= 1 then
                if cur and cur.n ~= n then finish() end
                if not cur then begin(n) end
                sample()
            end
        end)
        if not ok and not failed then failed = true Core.log("smartlog:", tostring(err)) end -- once, a bad read must not flood the log
        task.wait(0.5)
    end
end)

return SmartLog
