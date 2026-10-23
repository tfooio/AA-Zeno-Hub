-- Webhook tab: Discord embed per match from run_finished. URL lives in Core.config.webhook (hub.json, per account).
local Hub = ...
local Core = Hub.Core
local HttpService = game:GetService("HttpService")

local cfg = Core.config.webhook or {}
Core.config.webhook = cfg
if cfg.enabled == nil then cfg.enabled = false end
cfg.url = cfg.url or ""

local request = request or http_request or (syn and syn.request) or (http and http.request)
local Webhook = {}

local function valid(url) return type(url) == "string" and url:match("^https://[%w%.]*discord[%w]*%.com/api/webhooks/") ~= nil end

-- Returns ok, status. Never logs the URL.
function Webhook.send(payload)
    if not request then return false, "no request function" end
    if not valid(cfg.url) then return false, "no valid webhook URL" end
    local ok, res = pcall(request, {
        Url = cfg.url,
        Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(payload),
    })
    if not ok then return false, tostring(res) end
    local code = res and res.StatusCode
    return code == 200 or code == 204, code
end

local function num(v)
    if type(v) ~= "number" then return tostring(v or "-") end
    local r = math.round(v)
    return (math.abs(v - r) < 0.05 or v >= 1000) and tostring(r) or ("%.1f"):format(v)
end

local function duration(s)
    if type(s) ~= "number" then return "-" end
    return ("%d:%02d"):format(s // 60, s % 60)
end

-- Drop entries: items are {item_id, amount}; unit shape is unverified, so fall back to JSON.
local function drop_lines(list, out)
    if type(list) ~= "table" then return end
    for _, d in list do
        if type(d) == "table" then
            local id = d.item_id or d.unit_id or d.id or d.name
            table.insert(out, id and ("%s x%s"):format(id, num(d.amount or 1)) or HttpService:JSONEncode(d))
        else
            table.insert(out, tostring(d))
        end
    end
end

function Webhook.embed(rec)
    local rewards = { ("Gems: %s"):format(num(rec.gems)), ("Gold: %s"):format(num(rec.gold)), ("XP: %s"):format(num(rec.xp)) }
    if type(rec.resources) == "table" then
        for k, v in rec.resources do
            if type(v) ~= "number" or v ~= 0 then table.insert(rewards, ("%s: %s"):format(k, num(v))) end
        end
    end
    local drops = {}
    drop_lines(rec.new_units, drops)
    drop_lines(rec.new_items, drops)
    local fields = {
        { name = "Mode", value = ("%s / %s"):format(tostring(rec.mode or "-"), tostring(rec.difficulty or "-")), inline = true },
        { name = "Waves", value = ("%s / %s"):format(num(rec.waves), num(rec.num_waves)), inline = true },
        { name = "Time", value = duration(rec.time), inline = true },
        { name = "Kills", value = num(rec.kills), inline = true },
        { name = "Damage", value = num(rec.damage), inline = true },
        { name = "First clear", value = rec.first_completion and "yes" or "no", inline = true },
        { name = "Rewards", value = table.concat(rewards, "\n"), inline = false },
        { name = "Drops", value = #drops > 0 and table.concat(drops, "\n"):sub(1, 1000) or "none", inline = false },
    }
    return {
        username = "Zeno Hub",
        embeds = { {
            title = ("%s - %s (%s)"):format(rec.victory and "Victory" or "Defeat", tostring(rec.name or rec.level or "?"), tostring(rec.map or "?")),
            color = rec.victory and 0x2ECC71 or 0xE74C3C,
            fields = fields,
            footer = { text = tostring(rec.user or "") },
            timestamp = rec.date,
        } },
    }
end

local Tabs = Hub.UI and Hub.UI.Tabs
local Library = Hub.UI and Hub.UI.Library
local function notify(msg) Core.log("webhook:", msg) if Library then Library:Notify(msg, 4) end end

if Tabs then
    local box = Tabs.Webhook:AddLeftGroupbox("Setting", "webhook")
    box:AddInput("WebhookUrl", {
        Text = "Webhook URL",
        Default = cfg.url,
        Placeholder = "https://discord.com/api/webhooks/...",
        Finished = true,
        Callback = function(v)
            v = (v or ""):gsub("%s", "")
            if v ~= "" and not valid(v) then return notify("not a Discord webhook URL") end
            cfg.url = v
            Core.save_config()
        end,
    })
    box:AddButton("Test Webhook", function()
        task.spawn(function()
            local ok, code = Webhook.send({ username = "Zeno Hub", embeds = { { title = "Test", description = "Webhook works.", color = 0x5865F2, footer = { text = game:GetService("Players").LocalPlayer.Name } } } })
            notify(ok and "test sent" or ("test failed: " .. tostring(code)))
        end)
    end)
    local note = Tabs.Webhook:AddRightGroupbox("Notification", "bell")
    note:AddToggle("WebhookEnabled", { Text = "Game Finished", Default = cfg.enabled, Callback = function(v) cfg.enabled = v Core.save_config() end })
end

-- Spawned so the HTTP call does not delay match.lua's next/replay on the same game_finished.
local unsub = Core.on("run_finished", function(rec)
    if not cfg.enabled then return end
    task.spawn(function()
        local ok, code = Webhook.send(Webhook.embed(rec))
        Core.log("webhook:", ok and "sent" or "failed", tostring(code))
    end)
end)
table.insert(Hub.connections, { Disconnect = unsub })

return Webhook
