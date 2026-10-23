-- Game: read access to verified game data and remotes (docs/remotes.md). No actions are taken here.
local Hub = ...
local RS = game:GetService("ReplicatedStorage")
local LP = game:GetService("Players").LocalPlayer

local Game = {}

local Loader
function Game.loader()
    Loader = Loader or require(RS:WaitForChild("src"):WaitForChild("Loader"))
    return Loader
end

-- Units, Levels, Worlds, Maps, Items, Traits, Buffs, ...
function Game.data(name)
    return Game.loader().load_data(script, name)
end

function Game.profile()
    local ok, svc = pcall(Game.loader().load_client_service, script, "LobbyServiceClient")
    return ok and svc and svc.session and svc.session.profile_data or nil
end

function Game.remote(name)
    -- Endpoints replicate a moment after the match place loads.
    return RS:WaitForChild("endpoints"):WaitForChild("client_to_server"):WaitForChild(name, 30)
end

function Game.invoke(name, ...)
    return Game.remote(name):InvokeServer(...)
end

local function value(parent, name)
    local v = parent and parent:FindFirstChild(name)
    return v and v.Value
end

-- Match-only values are nil in the lobby.
function Game.state()
    local base = workspace:FindFirstChild("_BASES")
    local hum = base and base:FindFirstChild("player") and base.player:FindFirstChild("base")
        and base.player.base:FindFirstChild("fake_unit") and base.player.base.fake_unit:FindFirstChild("Humanoid")
    local level = Hub.mode == "match" and Game.loader().LevelData
    return {
        money = value(LP:FindFirstChild("_stats"), "resource"),
        wave = value(workspace, "_wave_num"),
        wave_time = value(workspace, "_wave_time"),
        last_wave = value(workspace, "_is_last_wave"),
        hp = hum and hum.Health,
        max_hp = hum and hum.MaxHealth,
        level = level and level.id,
    }
end

return Game
