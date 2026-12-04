-- Session tracker (CartiHub parity, 2026-12-01): matches, wins, time and rewards per hour since the session began, in the Info tab and as a timed
-- Discord report. State is a file (the hub reloads on every teleport); a gap of more than an hour between matches starts a new session.
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local HttpService = game:GetService("HttpService")
local user = game:GetService("Players").LocalPlayer.Name
local env = getgenv()

local cfg = Core.config.session or {}
Core.config.session = cfg
if cfg.report_min == nil then cfg.report_min = 0 end -- Discord report every N minutes, 0 = off

local Session = {}
local file = Core.paths.data .. "/session_" .. user .. ".json"
local IDLE = 3600
local st

local function fresh() return { start = os.time(), last = os.time(), reported = os.time(), matches = 0, wins = 0, secs = 0, modes = {}, gains = {}, units = {} } end
local function save() pcall(writefile, file, HttpService:JSONEncode(st)) end
do
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(file)) end)
    st = ok and type(d) == "table" and d.start and d or fresh()
    for _, k in { "modes", "gains", "units" } do if type(st[k]) ~= "table" then st[k] = {} end end
    if os.time() - (st.last or 0) > IDLE then st = fresh() end
end

local function readable(id)
    id = tostring(id):gsub("^_+", ""):gsub("__.*$", ""):gsub("_", " ")
    return (id:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end
local function itemName(id)
    local ok, d = pcall(Game.data, "Items")
    local it = ok and type(d) == "table" and d[id]
    return (it and it.name) or readable(id)
end
local NAMED = { gems = "Gems", gold = "Gold", xp = "XP" }
local function label(id) return NAMED[id] or itemName(id) end

local function add(id, n)
    n = tonumber(n)
    if n and n > 0 then st.gains[id] = (st.gains[id] or 0) + n end
end

local unsub = Core.on("run_finished", function(rec)
    if os.time() - (st.last or 0) > IDLE then st = fresh() end
    st.last = os.time()
    st.matches += 1
    if rec.victory then st.wins += 1 end
    st.secs += tonumber(rec.time) or 0
    local key = tostring(rec.stage or rec.mode or "?")
    local m = st.modes[key] or { n = 0, w = 0 }
    m.n += 1
    if rec.victory then m.w += 1 end
    st.modes[key] = m
    add("gems", rec.gems) add("gold", rec.gold) add("xp", rec.xp)
    for k, v in type(rec.resources) == "table" and rec.resources or {} do add(k, v) end
    -- item_reward holds the whole match's items; new_items is the fallback for what it does not list
    local items = {}
    for _, d in type(rec.new_items) == "table" and rec.new_items or {} do
        if type(d) == "table" and d.item_id then items[d.item_id] = (items[d.item_id] or 0) + (tonumber(d.amount) or 1) end
    end
    for k, v in type(rec.item_reward) == "table" and rec.item_reward or {} do items[k] = tonumber(v) or items[k] end
    for k, v in items do add(k, v) end
    for i, id in type(rec.new_unit_ids) == "table" and rec.new_unit_ids or {} do
        if id then
            local ok, d = pcall(Game.data, "Units")
            table.insert(st.units, ok and d[id] and d[id].name or readable(id))
        end
    end
    save()
end)
table.insert(Hub.connections, { Disconnect = unsub })

local function clock(secs)
    secs = math.max(math.floor(secs), 0)
    return ("%dh %02dm"):format(secs // 3600, (secs % 3600) // 60)
end
local function short(n)
    if n >= 1e6 then return ("%.1fM"):format(n / 1e6) elseif n >= 1e4 then return ("%.1fK"):format(n / 1e3) end
    return tostring(math.floor(n + 0.5))
end

-- Gains sorted biggest first, as "Name total (per hour)".
local function gainLines(limit)
    local hours = math.max(os.time() - st.start, 60) / 3600
    local ids = {}
    for id in st.gains do table.insert(ids, id) end
    table.sort(ids, function(a, b)
        local ra, rb = (NAMED[a] and 0 or 1), (NAMED[b] and 0 or 1) -- gems, gold, xp first
        if ra ~= rb then return ra < rb end
        return st.gains[a] > st.gains[b]
    end)
    local out = {}
    for i, id in ids do
        if i > limit then break end
        table.insert(out, ("%s **%s** (%s/h)"):format(label(id), short(st.gains[id]), short(st.gains[id] / hours)))
    end
    return out
end

function Session.summary()
    local lost = st.matches - st.wins
    local out = { ("Running %s  |  %d matches (%d won, %d lost)"):format(clock(os.time() - st.start), st.matches, st.wins, lost) }
    if st.matches > 0 then table.insert(out, ("Win rate %d%%  |  %s per match"):format(math.floor(st.wins / st.matches * 100 + 0.5), (clock(st.secs / st.matches):gsub("^0h ", "")))) end
    for _, l in gainLines(8) do table.insert(out, (l:gsub("%*%*", ""))) end
    return table.concat(out, "\n")
end

function Session.embed()
    local fields = {}
    local g = gainLines(12)
    if #g > 0 then table.insert(fields, { name = "Rewards (per hour)", value = table.concat(g, "\n"):sub(1, 1000), inline = false }) end
    local modes = {}
    for k, m in st.modes do table.insert(modes, { k, m }) end
    table.sort(modes, function(a, b) return a[2].n > b[2].n end)
    local lines = {}
    for i, e in modes do if i <= 8 then table.insert(lines, ("%s: %d (%d won)"):format(e[1], e[2].n, e[2].w)) end end
    if #lines > 0 then table.insert(fields, { name = "Modes", value = table.concat(lines, "\n"), inline = true } ) end
    if #st.units > 0 then table.insert(fields, { name = "New Units", value = table.concat(st.units, ", "):sub(1, 1000), inline = true }) end
    local build = Hub.version and Hub.version ~= "" and ("  ·  build " .. Hub.version) or ""
    return { username = "Zeno Hub", embeds = { {
        title = "Session report",
        description = ("Running **%s**  ·  **%d** matches (**%d** won)%s"):format(clock(os.time() - st.start), st.matches, st.wins,
            st.matches > 0 and ("  ·  win rate **%d%%**"):format(math.floor(st.wins / st.matches * 100 + 0.5)) or ""),
        color = 0x5865F2, fields = fields, footer = { text = user .. build }, timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
    } } }
end

function Session.report()
    if not Hub.Webhook then return false, "no webhook" end
    local ok, code = Hub.Webhook.send(Session.embed())
    Core.log("session: report", ok and "sent" or "failed", tostring(code))
    return ok, code
end

function Session.reset() st = fresh() save() end

local UI = Hub.UI
if UI and UI.Tabs.Info then
    local box = UI.Tabs.Info:AddRightGroupbox("Session", "timer")
    local text = box:AddLabel(Session.summary(), true)
    box:AddButton("Reset Session", function() Session.reset() text:SetText(Session.summary()) end)
    box:AddButton("Send Report Now", function()
        task.spawn(function()
            local ok, code = Session.report()
            if UI.Library then UI.Library:Notify(ok and "session report sent" or ("report failed: " .. tostring(code)), 4) end
        end)
    end)
    box:AddSlider("SessionReportMin", { Text = "Report Every (min)", Tooltip = "Posts the session report to the webhook on this schedule. 0 = off.", Default = cfg.report_min, Min = 0, Max = 240, Rounding = 0,
        Callback = function(v) cfg.report_min = v Core.save_config() end })
    task.spawn(function()
        while env.ZenoHub == Hub do
            pcall(function() text:SetText(Session.summary()) end)
            task.wait(5)
        end
    end)
end

-- Timed report. `reported` lives in the state file, so a teleport does not post it again.
task.spawn(function()
    while env.ZenoHub == Hub do
        task.wait(30)
        if cfg.report_min > 0 and os.time() - (st.reported or 0) >= cfg.report_min * 60 then
            st.reported = os.time()
            save()
            pcall(Session.report)
        end
    end
end)

return Session
