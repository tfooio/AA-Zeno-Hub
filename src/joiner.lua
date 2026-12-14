-- Joiners (Joiner tab): World, Legend, Raid, Challenge, Daily Challenge from lobby pads (docs/features/joiners.md).
-- Options live in Core.config.joiner (hub.json) so they apply after every teleport back to the lobby.
-- Pads (solo, friendsOnly) by default; each mode with a "Use Matchmaking" toggle goes through Joiner.matchmake instead (fills the game's captcha).
local Hub = ...
local Core, Game = Hub.Core, Hub.Game
local env = getgenv()

local cfg = Core.config.joiner or {}
Core.config.joiner = cfg
local defaults = {
    cooldown = 5,
    order = { "Challenge", "Daily Challenge", "Raid", "Legend", "Infinity Mansion", "World" },
    world = { enable = false, world = nil, act = "Act 1", hard = false, highest = false },
    legend = { enable = false, world = nil, stage = "Stage 1" },
    raid = { enable = false, world = nil, level = "Level 1" },
    artifact = { enable = false },
    challenge = { enable = false, rewards = {}, done = nil },
    daily = { enable = false, done = nil },
    mansion = { enable = false, hard = false },
    portal = { enable = false, portals = {} },
    relics = { enable = false },
    takedown = { enable = false }, -- src/takedown.lua owns the rest of this table
    misty = { enable = false, stage = "Night First", fallback = true, leave = true },
    tower = { enable = false, floor = 0 },
    team = {},-- mode key -> team slot "1".."6" loaded before that joiner starts (Team Equipper)
}
for k, v in defaults do if cfg[k] == nil then cfg[k] = v end end
-- Portal tiers (user, 2026-11-04): tiered portals (Sky Portal: portal_depth 3 to 8) are opened lowest or highest tier first, within Lowest / Highest Tier;
-- lanes: on a map with more than one lane Auto Play places where the lanes have met (src/summer.lua; every stage since 2026-11-09, toggle in the Auto Play tab).
-- Portals without a tier ignore the tier options.
if cfg.misty.leave == nil then cfg.misty.leave = true end
if cfg.misty.idol == nil then cfg.misty.idol = true end
cfg.misty.idolSlot = cfg.misty.idolSlot or 6
cfg.misty.skip = cfg.misty.skip or { high_cost = true } -- ignored modifiers (family ids): High Cost by default
cfg.portal.order = cfg.portal.order or "Lowest Tier First"
cfg.portal.min = cfg.portal.min or 1
cfg.portal.max = cfg.portal.max or 5
cfg.portal.highFrom = cfg.portal.highFrom or 6 -- tiers from here load the team of Portal Team (High Tier), when one is set
if cfg.portal.lanes == nil then cfg.portal.lanes = true end
cfg.portal.skip = cfg.portal.skip or {} -- modifier family -> true: portals carrying it are never opened (user, 2026-11-20: no High Cost portals)

local Joiner = {}
local function alive() return env.ZenoHub == Hub end

local Worlds, Levels = Game.data("Worlds"), Game.data("Levels")
local function prog() return Game.loader().load_core_service(script, "ProgressionServiceCore") end
-- Summer update (2026-11-02): both take (session, Levels[id], ...). The old calls passed profile.level_data and an id
-- string (a string has no .id), so every level read as locked and the World / Legend joiners never joined.
local function session()
    local ok, svc = pcall(Game.loader().load_client_service, script, "LobbyServiceClient")
    if ok and svc and svc.session then return svc.session end
    -- in a match the unit service holds the session (the Misty match check asks whether Night is unlocked)
    local ok2, svc2 = pcall(Game.loader().load_client_service, script, "UnitServiceClient")
    return ok2 and svc2 and svc2.session or nil
end
local function unlocked(levelId)
    local ok, res = pcall(prog().check_if_unlocked_level, session(), Levels[levelId])
    return ok and res == true
end
local function hardUnlocked(levelId)
    local ok, res = pcall(prog().check_if_unlocked_difficulty, session(), Levels[levelId], "Hard")
    return ok and res == true
end

-- Display name -> world id per kind, and the names in in-game order (Game.worlds).
local kinds, ordered = {}, {}
for _, kind in { "story", "legend", "raid" } do
    kinds[kind], ordered[kind] = {}, {}
    for _, id in Game.worlds(kind) do
        local n = Worlds[id].name
        if not kinds[kind][n] then kinds[kind][n] = id table.insert(ordered[kind], n) end
    end
end
local function names(kind) return table.clone(ordered[kind]) end
-- Worlds[id].levels is keyed "1", "2" ... with { id = levelId } values.
local function levelOf(worldId, label)
    local l = Worlds[worldId].levels[tostring(tonumber(label:match("%d+")))]
    return l and l.id
end

-- Highest unlocked story level by the game's own ranks.
local function highest()
    local best, bw, bl
    for id, l in Levels do
        local w, r = tonumber(l.story_world_rank), tonumber(l.story_level_rank)
        if w and r and kinds.story[Worlds[l.world] and Worlds[l.world].name or ""] and unlocked(id)
            and (not bw or w > bw or (w == bw and r > bl)) then
            best, bw, bl = id, w, r
        end
    end
    return best
end

local function freePad(folder)
    for _, p in folder:GetChildren() do
        if p:FindFirstChild("Owner") and p.Owner.Value == nil and not (p:FindFirstChild("Teleporting") and p.Teleporting.Value) then return p end
    end
end

local function rewardItems(c)
    local out = {}
    for _, r in (c and c.current_reward and c.current_reward._show_rewards) or {} do
        if r.type == "item" and r.params then out[r.params.item_id] = true end
    end
    return out
end

-- Matchmaking (user, 2026-11-03): the game draws a random 5-7 character code (digits or letters, new each time) on the client and checks it in
-- its own popup (NotificationWindowsUI._show_matchmaking_captcha), so we go through that popup: read the code it shows, type it into its box and
-- press Yes; the popup then sends request_matchmaking(id). A code accepted within 300 s skips the window; a second try within 30 s is refused by the game.
function Joiner.matchmake(id)
    -- The game's popup UI does not exist for the first seconds after a lobby load (log 2026-11-23 00:11: "attempt to index nil with 'show_matchmaking_popup'"): wait for it.
    local ui
    for _ = 1, 60 do
        local ok, gui = pcall(Game.loader().load_client_service, script, "GUIService")
        ui = ok and gui and gui.notification_windows_ui
        if ui and ui.show_matchmaking_popup then break end
        task.wait(0.5)
    end
    if not (ui and ui.show_matchmaking_popup) then return false end
    local sent
    -- Marks the next match as matchmade (read by Auto Play's Follow Teammates' Placement); saved because OnTeleport does not fire.
    cfg.mmAt = os.time()
    Core.save_config()
    ui:show_matchmaking_popup({ _SkipFirst = true, OnFinish = function() end, OnMatchmaking = function() sent = true Game.invoke("request_matchmaking", id) end })
    for _ = 1, 40 do
        local w = ui.Popups:FindFirstChild("CaptchaWindow")
        if w and w.Captcha.Text ~= "" and w.TypeBox.Text == "" then
            w.TypeBox.Text = w.Captcha.Text
            -- Fire inside task.spawn: the game's handler yields.
            for _, c in getconnections(w.ButtonHolder.Yes.Activated) do task.spawn(c.Fire, c) end
        end
        if sent then return true end
        task.wait(0.25)
    end
    return false
end

-- Each returns { pad folder, level id (nil = pad preset by the server), difficulty, tag, mm = matchmaking id } or nil + reason.
local modes = {}
function modes.challenge()
    local c = Game.invoke("get_normal_challenge")
    if not c then return nil, "no challenge" end
    -- shortcut: a challenge is tried once per uuid (win or loss); a retry option can come later.
    if cfg.challenge.done == c.current_uuid then return nil, "done" end
    local items, want = rewardItems(c), cfg.challenge.rewards
    if next(want) then
        local hit = false
        for id in want do if items[id] then hit = true end end
        if not hit then return nil, "reward not wanted" end
    end
    return { folder = workspace._CHALLENGES.Challenges, tag = c.current_uuid, mm = "__NORMAL_CHALLENGE" }
end
function modes.daily()
    local c = Game.invoke("get_daily_challenge")
    local tag = c and c.current_level and c.current_level._override_random_seed
    if not tag then return nil, "no daily" end
    if cfg.daily.done == tag then return nil, "done" end
    return { folder = workspace._CHALLENGES.DailyChallenge, tag = tag, mm = "__DAILY_CHALLENGE" }
end
-- Nine raids allow 3 clears a day (`_raid_daily_tries`); the clears used are in profile raid_tries.levels[id] (what the game's own "Raids Available" reads).
-- An unreadable profile counts as tries left.
local noTries
local function triesLeft(lv)
    local cap = Levels[lv]._raid_daily_tries
    if not cap then return true end
    local pd = Game.profile()
    local used = pd and pd.raid_tries and pd.raid_tries.levels and pd.raid_tries.levels[lv] or 0
    return used < cap
end
function modes.raid()
    local wid = kinds.raid[cfg.raid.world or ""]
    if not wid then return nil, "no world" end
    local lv = levelOf(wid, cfg.raid.level)
    if not lv or not unlocked(lv) then return nil, "locked" end
    if not triesLeft(lv) then
        if noTries ~= lv then noTries = lv Core.log("joiner: no raid tries left today, skipping", lv) end
        return nil, "no tries left"
    end
    noTries = nil
    return { folder = workspace._RAID.Raid, level = lv, diff = "Hard", mm = Levels[lv]._MATCHMAKING and lv or nil }
end
-- Weekly Artifact stage (two a week). Joined as a portal (open_portal_level_new, then request_start_game), not a raid pad. Matchmaking: Hard max 6.
function modes.artifact()
    local lv, any, want = nil, nil, cfg.artifact.stage
    for _, wid in Game.artifact_worlds() do -- bonus stage first, then this week's other one
        local l = levelOf(wid, "1")
        if l and unlocked(l) then
            any = any or l
            if Worlds[wid].name == want then lv = l break end
        end
    end
    lv = lv or any -- Auto (no pick), or the picked stage rotated out: the first unlocked one
    if not lv then return nil, "no unlocked artifact stage this week" end
    -- The game's stage picker opens the stage as a portal (LevelSelect _open_stage_portal, read from the live client 2026-12-06), like the Misty Tower.
    return { openLevel = lv, name = Levels[lv].name, mm = Levels[lv]._MATCHMAKING and lv or nil }
end
function modes.legend()
    local wid = kinds.legend[cfg.legend.world or ""]
    if not wid then return nil, "no world" end
    local lv = levelOf(wid, cfg.legend.stage)
    if not lv or not unlocked(lv) then return nil, "locked" end
    return { folder = workspace._LOBBIES.Story, level = lv, diff = "Hard", mm = Levels[lv]._MATCHMAKING and lv or nil }
end
function modes.world()
    local w = cfg.world
    local lv
    if w.highest then
        lv = highest()
    else
        local wid = kinds.story[w.world or ""]
        if not wid then return nil, "no world" end
        if w.act == "Infinite" then
            lv = Worlds[wid].infinite and Worlds[wid].infinite.id
        else
            lv = levelOf(wid, w.act)
        end
    end
    if not lv or not unlocked(lv) then return nil, "locked" end
    local diff = "Normal"
    -- Infinite is Hard only (the game's picker hides Normal for it; Normal is refused).
    if (Levels[lv] and Levels[lv].infinite) or lv:find("_infinite$") then diff = "Hard"
    elseif w.hard and hardUnlocked(lv) then
        diff = "Hard"
    end
    return { folder = workspace._LOBBIES.Story, level = lv, diff = diff, mm = Levels[lv]._MATCHMAKING and lv or nil }
end

-- No pad: the game's own start button calls request_start_infinite_tower(floor, difficulty) (decompiled).
function modes.mansion()
    local pd = Game.profile()
    local t = pd and pd.level_data and pd.level_data.infinite_tower
    local floor, diff = t and t.floor_reached or 1, cfg.mansion.hard and "Hard" or "Normal"
    -- Mansion rooms 1 to 100 are multiplayer (update notes); higher rooms stay solo.
    local mm = floor <= 100 and Game.loader().load_core_service(script, "InfiniteTowerServiceCore").make_room_id(floor, diff) or nil
    return { direct = { "request_start_infinite_tower", floor, diff }, mm = mm }
end

-- Portal: use_portal(itemUuid, {friends_only=true}) puts a ready pad (_PORTALS.Lobbies) under our name, request_start_game(pad)
-- teleports (verified live 2026-11-02, Divine Treasure Portal). Opening a portal costs one try of the item.
local LocalPlayer = game:GetService("Players").LocalPlayer
local function ownPortalPad()
    for _, p in workspace._PORTALS.Lobbies:GetChildren() do
        if p:FindFirstChild("Owner") and p.Owner.Value == LocalPlayer and p.PortalReady.Value then return p end
    end
end
-- The profile is not readable in a match (Game.profile), but the GUI services hold the session.
-- shortcut: borrows hover_info_ui's session; switch to another ui if the game renames it.
local function matchSession()
    local ok, s = pcall(function() return Game.loader().load_client_service(script, "GUIService").hover_info_ui.session end)
    return ok and s or nil
end
-- First selected portal in the inventory with tries left. In a match it must also pass the game's own replay check
-- (same portal_group as the running one, tries left), so only that group's portals are offered.
-- A portal's modifiers: unique_portal_data._ctl._levelmodifiers = { {id = "high_cost_3"}, ... } (read live 2026-11-20). The tier suffix is
-- dropped so "High Cost" covers I to V.
local function family(id) return (id:gsub("_%d+$", "")) end
local function hasSkipped(p)
    local ctl = p and p._ctl
    for _, m in ctl and ctl._levelmodifiers or {} do
        if cfg.portal.skip[family(m.id)] then return true end
    end
end
local function pickPortal(inMatch)
    local want = cfg.portal.portals
    if not next(want) then return nil, "no portal selected" end
    local s = inMatch and matchSession()
    local pd, Items = s and s.profile_data or Game.profile(), Game.data("Items")
    local LSC = inMatch and Game.loader().load_core_service(script, "LevelServiceCore")
    local best
    for _, it in (pd and pd.inventory.unique_items) or {} do
        local d, u = Items[it.item_id], it._unique_item_data
        if d and want[d.name] and (not u or (u._portal_tries or 0) < (u._portal_max_tries or 1))
            and not hasSkipped(u and u._unique_portal_data)
            and (not inMatch or LSC.is_valid_replay_portal_item(s, it.uuid)) then
            local depth = u and u._unique_portal_data and u._unique_portal_data.portal_depth or 0
            if depth == 0 or (depth >= cfg.portal.min and depth <= cfg.portal.max) then
                -- no tier (secret portals, the plain ones) first, then the tiers in the chosen order; ties keep the inventory order
                local rank = depth == 0 and -1 or (cfg.portal.order == "Highest Tier First" and 100 - depth or depth)
                if not best or rank < best.rank then best = { portal = it.uuid, name = d.name, depth = depth, rank = rank } end
            end
        end
    end
    if best then return best end
    return nil, "no portal in inventory"
end
function modes.portal() return pickPortal(false) end
-- Summer Hunt (src/summer.lua) waits while this is true: the Portal joiner is on and has a portal it would open (portals first, user 2026-11-20).
function Joiner.portal_left()
    if not cfg.portal.enable then return false end
    local ok, plan = pcall(pickPortal, false)
    return ok and plan ~= nil
end
-- Match end (src/match.lua): uuid of the next portal for set_game_finished_vote("replay", {item_uuid = uuid}), or nil.
function Joiner.next_portal()
    local ld = Game.loader().LevelData
    if not ld._is_map_or_portal_level or ld._owner_player_userid ~= LocalPlayer.UserId then return nil end
    local plan, why = pickPortal(true)
    if not plan then Core.log("portal replay:", why) return nil end
    Core.log("portal replay:", plan.name)
    return plan.portal
end

-- What the result webhook / run log says about the portal that was just played (nil outside a portal level). All of it is read live 2026-11-20 (Sky Portal tier 9):
-- LevelData._portal_depth / _portal_lanes / _levelmodifiers, the portal item's _portal_tries / _portal_max_tries in the session inventory. "left" = portals of
-- the same kind in the inventory that still have a try (this one included while it has one). Stage element buffs: no LevelData field found, not included.
function Joiner.portal_info()
    local ld = Game.loader().LevelData
    if not (ld._is_map_or_portal_level and ld._portal_map_item_uuid) then return nil end
    local mods, LM = {}, Game.data("LevelModifiers")
    for _, m in ld._levelmodifiers or {} do table.insert(mods, LM[m.id] and LM[m.id].name or m.id) end
    local info = { tier = ld._portal_depth, lanes = ld._portal_lanes, modifiers = mods }
    local s = matchSession()
    local want = tostring(ld._portal_map_item_uuid):gsub("[{}]", "")
    local this, left = nil, 0
    for _, it in (s and s.profile_data and s.profile_data.inventory.unique_items) or {} do
        if tostring(it.uuid):gsub("[{}]", "") == want then this = it end
    end
    if this then
        local u = this._unique_item_data or {}
        info.name = Game.data("Items")[this.item_id] and Game.data("Items")[this.item_id].name
        info.tries, info.max_tries = u._portal_tries, u._portal_max_tries
        for _, it in s.profile_data.inventory.unique_items do
            local x = it._unique_item_data
            if it.item_id == this.item_id and x and (x._portal_tries or 0) < (x._portal_max_tries or 1) then left += 1 end
        end
        info.left = left
    end
    return info
end

-- Dungeon Run (src/dungeon.lua): resolves shop / shrine / chest / death, then the room to enter.
function modes.dungeon()
    if not Hub.Dungeon then return nil, "no dungeon module" end
    local room, why = Hub.Dungeon.next_room()
    if not room then return nil, why end
    return { direct = { "dungeon_enter_room", room } }
end

-- Relic Farm (src/relics.lua): crafts what is complete, then returns the stage that drops the missing ingredient.
-- Takedown Farm (src/takedown.lua): equips the farm team and returns the infinite stage.
function modes.takedown()
    if not Hub.Takedown then return nil, "no takedown module" end
    return Hub.Takedown.plan()
end
function modes.relics()
    if not Hub.Relics then return nil, "no relics module" end
    return Hub.Relics.plan()
end

-- Misty Village (update 21.5, 2026-11-22): the three stages are raid levels on the raid pads (verified live on rubithhh: request_lock_level accepted
-- swordsmith_day, a Hard match started and Auto Play placed). They open by the village clock: Day always, Night at night, Blood Moon on a blood moon night;
-- Night and Blood Moon need one Day clear. UNVERIFIED: that the Night stage is also open on a Blood Moon night (a refused lock backs off 60 s like any pad).
local MISTY = { Day = "swordsmith_day", Night = "swordsmith_night", ["Blood Moon"] = "swordsmith_blood_moon" }
local function mistyOpen(id)
    if id == "swordsmith_day" then return true end
    local ok, C = pcall(Game.loader().load_core_service, script, "SwordsmithServiceCore")
    if not ok or not C then return false end
    local ok2, res = pcall(id == "swordsmith_night" and C.is_night or C.is_blood_moon, workspace:GetServerTimeNow())
    return ok2 and res == true
end
-- The stage the joiner wants right now: "Night First" (default) is Night while it is open and unlocked, else Day; the other choices are that stage, then Day
-- when Play Day When Closed is on. Also asked by the match side (src/misty.lua) to leave a Day match when night falls.
-- Ignore Modifiers (user, 2026-11-23: High Cost is unplayable without Idol and an alt struggled): the Night stages rotate two modifiers every hour (apply_rotation), and a
-- stage carrying one the player ignores is not joined; the joiner falls back to the next stage (Day). High Cost is bypassed when the account owns Idol and Bring Idol is on,
-- because she is brought instead.
local function stageMods(levelId)
    local ok, C = pcall(Game.loader().load_core_service, script, "SwordsmithServiceCore")
    local c = Levels[levelId] and table.clone(Levels[levelId])
    local out = {}
    if ok and C and c and pcall(C.apply_rotation, c, workspace:GetServerTimeNow()) then
        for _, m in c._levelmodifiers or {} do table.insert(out, family(m.id)) end
    end
    return out
end
local function ownsIdol()
    local s = session()
    local owned = s and s.profile_data and s.profile_data.collection and s.profile_data.collection.owned_units
    for _, u in owned or {} do if tostring(u.unit_id):find("^hoshino") then return true end end
    return false
end
local lastSkipLog
local function ignoredMod(levelId) -- the first modifier of this stage that the player ignores, nil when none
    for _, fam in stageMods(levelId) do
        if cfg.misty.skip[fam] and not (fam == "high_cost" and cfg.misty.idol and ownsIdol()) then
            local key = levelId .. fam .. math.floor(workspace:GetServerTimeNow() / 3600)
            if lastSkipLog ~= key then lastSkipLog = key Core.log("joiner: not joining", levelId, "this hour: it carries the ignored modifier", fam) end
            return fam
        end
    end
end
local function mistyWant()
    local want
    if cfg.misty.stage == "Blood Moon First" then want = { MISTY["Blood Moon"], MISTY.Night, MISTY.Day }
    elseif cfg.misty.stage == "Night First" then want = { MISTY.Night, MISTY.Day }
    else
        want = { MISTY[cfg.misty.stage] or MISTY.Day }
        if cfg.misty.fallback and want[1] ~= MISTY.Day then table.insert(want, MISTY.Day) end
    end
    for _, lv in want do
        if unlocked(lv) and mistyOpen(lv) and not ignoredMod(lv) then return lv end
    end
end
function modes.misty()
    local lv = mistyWant()
    if not lv then return nil, "no open stage" end
    return { folder = workspace._RAID.Raid, level = lv, diff = "Hard", mm = Levels[lv]._MATCHMAKING and lv or nil }
end

-- Misty Tower (event tower, update 21.5): the floor to play is the next uncleared one (EventTowerServiceCore.get_floor_reached, read live: 1 on a fresh account,
-- slot "main" = event_tower_swordsmith). The game opens a floor as a portal: open_portal_level_new(levelId, { difficulty = "Hard", friends_only = true }),
-- then request_start_game(pad). UNVERIFIED: the open and start (read from the tower UI code, not run).
function modes.tower()
    local ok, E = pcall(Game.loader().load_core_service, script, "EventTowerServiceCore")
    if not ok or not E then return nil, "no tower service" end
    local w = E.get_current(workspace:GetServerTimeNow(), E.DEFAULT_SLOT)
    local s = session()
    if not w or not s then return nil, "no tower" end
    local floor = cfg.tower.floor and cfg.tower.floor > 0 and cfg.tower.floor or E.get_floor_reached(s, w)
    local lv = E.get_floor_level_id(w, floor)
    if not lv or not E.is_floor_unlocked(s, w, floor) then return nil, "floor locked" end
    return { openLevel = lv, name = "Misty Tower floor " .. floor, mm = Levels[lv]._MATCHMAKING and lv or nil }
end

-- UI name -> mode key; cfg.order is the user's priority (first = tried first).
local MODES = { World = "world", Legend = "legend", Raid = "raid", ["Infinity Mansion"] = "mansion", Artifact = "artifact", Challenge = "challenge", ["Daily Challenge"] = "daily", Portal = "portal", ["Dungeon Run"] = "dungeon", ["Relic Farm"] = "relics", ["Takedown Farm"] = "takedown", ["Misty Village"] = "misty", ["Misty Tower"] = "tower", ["Summer Hunt"] = "summer", ["Heaven's Stadium"] = "stadium" }
local MODE_NAMES = { "World", "Legend", "Raid", "Artifact", "Infinity Mansion", "Challenge", "Daily Challenge", "Portal", "Dungeon Run", "Relic Farm", "Misty Village", "Misty Tower", "Takedown Farm", "Summer Hunt", "Heaven's Stadium" }
-- A mode missing from the saved order (new mode, or a cleared slot) goes to the end, so it still runs.
-- Summer Hunt (user, 2026-12-07) goes in front of Dungeon Run when it is new: Raid, then the Starfall Hunt, then Dungeon Run.
for _, n in MODE_NAMES do
    if not table.find(cfg.order, n) then
        local gap = table.find(cfg.order, false)
        local dungeon = n == "Summer Hunt" and table.find(cfg.order, "Dungeon Run")
        if dungeon then table.insert(cfg.order, dungeon, n)
        elseif gap then cfg.order[gap] = n
        else table.insert(cfg.order, n) end
    end
end
local function order()
    local out, seen = {}, {}
    for _, n in cfg.order do
        if MODES[n] and not seen[n] then seen[n] = true table.insert(out, MODES[n]) end
    end
    return out
end
local backoff = {} -- mode -> os.clock() before which it is not retried

-- Team Equipper: load the mode's team slot (load_team_loadout "<slot>", the Teams screen's Load button) unless the hotbar
-- already holds exactly that team. The server drops a call sent right after another, so check the profile and retry once.
local function teamMatches(slot)
    local pd = Game.profile()
    local l = pd and pd.loadouts_v2 and pd.loadouts_v2[slot]
    if not (l and l.saved_equipped and next(l.saved_equipped)) then return nil end -- nothing saved in that slot
    local have, nHave, nWant = {}, 0, 0
    for _, uuid in pd.collection.equipped_units do have[uuid] = true nHave += 1 end
    for _, uuid in l.saved_equipped do
        -- A saved slot can point at a unit that is gone (sold / fused); the server skips it, so do we.
        if pd.collection.owned_units[uuid] then
            nWant += 1
            if not have[uuid] then return false end
        end
    end
    if nWant == 0 then return nil end
    return nWant == nHave
end
local function equipTeam0(mode, override)
    local slot = override or cfg.team[mode]
    if not slot then return end
    local m = teamMatches(slot)
    if m == nil then return Core.log("joiner: team slot", slot, "is empty, keeping the hotbar", mode) end
    if m then return end
    for _ = 1, 2 do
        Core.log("joiner: equip team", slot, "for", mode)
        pcall(Game.invoke, "load_team_loadout", slot)
        for _ = 1, 12 do
            task.wait(0.5)
            if teamMatches(slot) ~= false then return end
        end
    end
    Core.log("joiner: team", slot, "not fully equipped, joining anyway", mode)
end

-- High Cost and Idol (user, 2026-11-22): the Misty Night stages carry two modifiers that rotate every hour (read live: Infested + High Cost, High Cost II + Elemental,
-- Short Range + Burst ... ; High Cost is every 50% more up to 250% more on all costs) and Idol (hoshino, Idol (Star) = hoshino_evolved) negates every High Cost effect.
-- With "Bring Idol on High Cost" on, an owned Idol that is not on the hotbar goes into the chosen slot when the stage about to be joined has High Cost, and the unit it
-- replaced comes back when a stage without High Cost is joined. Nobody who does not own her loses anything: nothing happens. UNVERIFIED live: no test account owns Idol.
local function highCost(levelId)
    local ok, C = pcall(Game.loader().load_core_service, script, "SwordsmithServiceCore")
    local c = Levels[levelId] and table.clone(Levels[levelId])
    if not (ok and C and c and pcall(C.apply_rotation, c, workspace:GetServerTimeNow())) then return false end
    for _, m in c._levelmodifiers or {} do
        if family(m.id) == "high_cost" then return true end
    end
    return false
end
local function equippedAt(pd, slot) return pd.collection.equipped_units[tostring(slot)] or pd.collection.equipped_units[tonumber(slot)] end
local function equippedSlot(pd, uuid)
    for slot, id in pd.collection.equipped_units do if id == uuid then return tostring(slot) end end
end
local function setSlot(pd, slot, uuid) -- same pause-and-check as the Summer equip: the server drops a call sent right after another
    for _ = 1, 3 do
        if equippedAt(pd, slot) == uuid then return true end
        local cur = equippedAt(pd, slot)
        if cur then Game.invoke("unequip_unit", cur) task.wait(1.2) end
        if equippedSlot(pd, uuid) then Game.invoke("unequip_unit", uuid) task.wait(1.2) end
        Game.invoke("equip_unit", uuid, tostring(slot))
        task.wait(1.2)
    end
    return equippedAt(pd, slot) == uuid
end
local function idolSwap(levelId)
    if not cfg.misty.idol then return end
    local pd = Game.profile()
    if not pd then return end
    local idol, score
    for uuid, u in pd.collection.owned_units do
        if u.unit_id:find("^hoshino") then
            local s = (u.unit_id:find("evolved") and 1e9 or 0) + (u.xp or 0)
            if not score or s > score then idol, score = uuid, s end
        end
    end
    local sw = cfg.misty.swapped -- { slot, uuid }: what Idol replaced
    if idol and highCost(levelId) then
        if equippedSlot(pd, idol) then return end -- already on the team
        local slot = tostring(cfg.misty.idolSlot or 6)
        cfg.misty.swapped = { slot = slot, uuid = equippedAt(pd, slot) }
        Core.save_config()
        Core.log("joiner: High Cost stage, Idol into slot", slot)
        setSlot(pd, slot, idol)
    elseif sw then
        -- back to the normal team, only if Idol still sits where she was put (a team load in between already replaced her)
        if idol and equippedAt(pd, sw.slot) == idol and sw.uuid and pd.collection.owned_units[sw.uuid] then
            Core.log("joiner: no High Cost, unit back into slot", sw.slot)
            setSlot(pd, sw.slot, sw.uuid)
        end
        cfg.misty.swapped = nil
        Core.save_config()
    end
end
local planLevel -- the level the joiner is about to join (set in try)
local function equipTeam(mode, override)
    equipTeam0(mode, override)
    if mode == "misty" and planLevel then
        local ok, err = pcall(idolSwap, planLevel)
        if not ok then Core.log("ERROR joiner idol", err) end
    end
end

local function try(mode)
    -- Summer Hunt joins itself (team for the weather, matchmaking or pad): src/summer.lua. false = nothing to join now (toggle off, waiting for Starfall), so the next mode runs.
    if mode == "summer" then return Hub.Summer ~= nil and Hub.Summer.join() end
    -- Heaven's Stadium enters itself too (src/stadium.lua: Fight / Climb / Survival, main lobby -> Stadium lobby); its team loads first.
    if mode == "stadium" then
        if not (Hub.Stadium and Hub.Stadium.join and Core.config.stadium and Core.config.stadium.on) then return false end
        -- Two slots (user, 2026-12-14): Survival (Host / Join) has its own team, Fight and Climb share the other.
        local surv = tostring(Core.config.stadium.mode):find("Survival") ~= nil
        equipTeam("stadium", surv and cfg.team.stadium_survival or nil)
        return Hub.Stadium.join()
    end
    local ok, plan, why = pcall(modes[mode])
    if not ok then Core.log("ERROR joiner", mode, plan) return false end
    if not plan then return false, why end
    planLevel = plan.level
    if Hub.Cycle then pcall(Hub.Cycle.mark, mode) end -- Cycle Farmer: this match counts toward the step
    if plan.mm and cfg[mode].mm then
        equipTeam(mode)
        Core.log("joiner", mode, "matchmaking", plan.mm)
        if plan.tag then cfg[mode].done = plan.tag end
        Core.save_config()
        backoff[mode] = os.clock() + 35 -- the game refuses a second matchmaking try within 30 s
        if not Joiner.matchmake(plan.mm) then
            Core.log("joiner: matchmaking not entered", mode)
            if plan.tag then cfg[mode].done = nil end
            return false
        end
        task.wait(120) -- UNVERIFIED: how long a queue can take; leave it and let the next try start fresh
        if alive() then
            Core.log("joiner: no match found, leaving matchmaking", mode)
            pcall(Game.invoke, "leave_matchmaking")
            if plan.tag then cfg[mode].done = nil end
        end
        return true
    end
    cfg.mmAt = nil -- a pad, portal or direct join is not a matchmade match
    if plan.direct then
        equipTeam(mode)
        Core.log("joiner", mode, table.unpack(plan.direct, 2))
        Core.save_config()
        local ok2, err = pcall(Game.invoke, table.unpack(plan.direct))
        if not ok2 then Core.log("ERROR joiner", mode, err) end
        task.wait(20)
        if alive() then Core.log("joiner: no teleport after start", mode) end
        return true
    end
    if plan.portal or plan.openLevel then
        -- A pad already ours (earlier attempt, start refused) is reused, so no second try is spent.
        local pad = ownPortalPad()
        if not pad then
            if not freePad(workspace._PORTALS.Lobbies) then return false, "no free pad" end
            -- user, 2026-11-04: the Summer team does not clear tier 8, so a tiered portal from cfg.portal.highFrom up loads its own team (Portal Team (High Tier)).
            equipTeam(mode, (plan.depth or 0) >= cfg.portal.highFrom and cfg.team.portal_high or nil)
            Core.log("joiner", mode, plan.name, plan.depth and plan.depth > 0 and ("tier " .. plan.depth) or "")
            if Hub.Party then pcall(Hub.Party.prepare) end
            if plan.openLevel then Game.invoke("open_portal_level_new", plan.openLevel, { difficulty = "Hard", friends_only = true })
            else Game.invoke("use_portal", plan.portal, { friends_only = true }) end
            -- 15 s: a pad that shows up late must not lead to a second use_portal (4 "portal not opened" in the logs, each followed by another call 3 s later)
            for _ = 1, 60 do pad = ownPortalPad() if pad then break end task.wait(0.25) end
        end
        if not pad then
            Core.log("joiner: portal not opened", plan.name)
            backoff[mode] = os.clock() + 30
            return false
        end
        Core.save_config() -- before the teleport (OnTeleport does not fire)
        if Hub.Party then pcall(Hub.Party.wait_for_party, pad) end
        Game.invoke("request_start_game", pad.Name)
        task.wait(20)
        -- The pad stays ours: the next pass starts it again. Leaving it and opening the portal again may cost another portal (UNVERIFIED either way).
        if alive() then Core.log("joiner: no teleport after start, keeping the portal pad", mode, pad.Name) end
        return true
    end
    local pad = freePad(plan.folder)
    if not pad then return false, "no free pad" end
    equipTeam(mode)
    Core.log("joiner", mode, plan.level or pad.Level.Value, plan.diff or "", pad.Name)
    if Game.invoke("request_join_lobby", pad.Name) ~= true then Core.log("joiner: join refused", mode, pad.Name) return false end
    if plan.level and Game.invoke("request_lock_level", pad.Name, plan.level, true, plan.diff) ~= true then
        Core.log("joiner: lock refused", mode, plan.level)
        backoff[mode] = os.clock() + 60 -- it was join, refused, leave again every 3 s
        Game.invoke("request_leave_lobby", pad.Name)
        if plan.on_fail then plan.on_fail() end
        return false
    end
    if plan.on_join then plan.on_join() end
    if plan.tag then cfg[mode].done = plan.tag end
    Core.save_config() -- before the teleport (OnTeleport does not fire)
    -- Pads preset by the server (challenge, daily) ignore request_start_game and start when their timer ends.
    if plan.level then
        task.wait(1)
        -- Party farming, Host Mode: wait for the listed players to be on the pad first.
        if Hub.Party then pcall(Hub.Party.wait_for_party, pad) end
        Game.invoke("request_start_game", pad.Name)
    end
    -- Still here after that: the start did not take; free the pad and let the next mode try.
    task.wait(plan.level and 20 or 90)
    if alive() then
        Core.log("joiner: no teleport after start", mode, pad.Name)
        pcall(Game.invoke, "request_leave_lobby", pad.Name)
        if plan.tag then cfg[mode].done = nil end
    end
    return true
end

if Hub.mode == "lobby" then
    cfg.mmAt = nil -- back in the lobby: the last match is over
    task.spawn(function()
        task.wait(cfg.cooldown)
        for _ = 1, 60 do if Hub.Cycle then break end task.wait(0.5) end -- the Cycle Farmer module loads after this one
        while alive() do
            -- Summons, shops, stars and claims finish first (Lobby.hold), so a join does not cut a summon short.
            local hold = (Hub.Lobby and Hub.Lobby.hold and Hub.Lobby.hold()) or (Hub.Takedown and Hub.Takedown.busy)
            -- Cycle Farmer: only the current step's mode is tried, whatever the per-mode switches say.
            local cyc = Hub.Cycle and Hub.Cycle.active()
            for _, mode in (hold and {} or cyc and { cyc } or order()) do
                -- Party farming, Follow Host: this account joins the host's pad instead of making its own.
                if Hub.Party and Hub.Party.following() then break end
                -- Summer Hunt's switch is Auto Summer Hunt in the Summer tab (Core.config.summer), not a Joiner config table.
                -- Heaven's Stadium's switch is Auto Play in the Stadium tab (Core.config.stadium).
                local on = mode == "summer" and Core.config.summer and Core.config.summer.enable or mode == "stadium" and Core.config.stadium and Core.config.stadium.on or cfg[mode] and cfg[mode].enable
                if (cyc or on) and (backoff[mode] or 0) < os.clock() then
                    -- An error in a remote or a pad value used to end this loop for the whole lobby visit, with nothing in the hub log.
                    local ok, started, why = xpcall(try, debug.traceback, mode)
                    if not ok then
                        Core.log("ERROR joiner", mode, started)
                        backoff[mode] = os.clock() + 30
                    elseif started then backoff[mode] = os.clock() + ((mode == "summer" or mode == "stadium") and 0 or 60) break end -- the Hunt holds the lower modes itself while its join is in flight
                    if cyc and ok then pcall(Hub.Cycle.report, started, why) end
                end
            end
            task.wait(3)
        end
    end)
end

-- UI
local Tabs = Hub.UI and Hub.UI.Tabs
if Tabs then
    local function set(t, key) return function(v) t[key] = v Core.save_config() end end
    local function multi(t, key) return function(v) t[key] = v Core.save_config() end end
    local T = Tabs.Joiner

    local setting = T:AddLeftGroupbox("Auto Join Setting", "settings-2")
    setting:AddSlider("JoinCooldown", { Text = "Joiner Cooldown (second)", Tooltip = "Wait in the lobby before joining.", Default = cfg.cooldown, Min = 0, Max = 60, Rounding = 0, Callback = set(cfg, "cooldown") })
    setting:AddLabel("Priority: when several joiners are on, the first available one in this order is joined. Use the arrows to move a mode.", true)
    local MODE_ICONS = { World = "globe", Legend = "crown", Raid = "swords", ["Infinity Mansion"] = "castle", Artifact = "gem", Challenge = "trophy", ["Daily Challenge"] = "calendar-check",
        Portal = "orbit", ["Dungeon Run"] = "skull", ["Relic Farm"] = "gem", ["Takedown Farm"] = "swords", ["Misty Village"] = "moon", ["Misty Tower"] = "tower-control", ["Summer Hunt"] = "sun", ["Heaven's Stadium"] = "castle" }
    local items = {}
    for _, n in MODE_NAMES do items[#items + 1] = { key = n, text = n, icon = MODE_ICONS[n] } end
    Hub.UIKit.rankList(Hub.UI.Library, setting, "JoinPriorityList", {
        items = items,
        get = function() return cfg.order end,
        set = function(keys) for i, k in keys do cfg.order[i] = k end Core.save_config() end,
    })

    -- Team Equipper: one team slot per joiner, named as on the in-game Teams screen.
    local team = T:AddLeftGroupbox("Team Equipper", "users")
    team:AddLabel("Loads the chosen team slot right before that joiner starts, so it changes your equipped units. None keeps your hotbar.", true)
    local pd = Game.profile()
    local teamValues = { "None" }
    for i = 1, Game.data("GameplaySettings").NUM_TEAM_SLOTS or 6 do
        local l = pd and pd.loadouts_v2 and pd.loadouts_v2[tostring(i)]
        table.insert(teamValues, l and l.name and l.name ~= "" and ("%d - %s"):format(i, l.name) or ("Team " .. i))
    end
    for _, n in MODE_NAMES do
        local key = MODES[n]
        local cur = cfg.team[key]
        if key ~= "summer" then -- the Hunt plans its own team for the weather (Summer tab)
            team:AddDropdown("JoinTeam" .. key, { Text = key == "stadium" and "Stadium Fight / Climb Team" or (n .. " Team"), Values = teamValues, Default = cur and teamValues[tonumber(cur) + 1] or "None", Callback = function(v)
                cfg.team[key] = v and v ~= "None" and v:match("%d+") or nil
                Core.save_config()
            end })
        end
    end
    local survCur = cfg.team.stadium_survival
    team:AddDropdown("JoinTeamStadiumSurvival", { Text = "Stadium Survival Team", Tooltip = "Host Survival and Join Survival load this team. None = the Fight / Climb team.", Values = teamValues, Default = survCur and teamValues[tonumber(survCur) + 1] or "None", Callback = function(v)
        cfg.team.stadium_survival = v and v ~= "None" and v:match("%d+") or nil
        Core.save_config()
    end })
    local highCur = cfg.team.portal_high
    team:AddDropdown("JoinTeamPortalHigh", { Text = "Portal Team (High Tier)", Tooltip = "Tiered portals from High Tier Team From up load this team instead of the Portal Team. None = the Portal Team for every tier.", Values = teamValues, Default = highCur and teamValues[tonumber(highCur) + 1] or "None", Callback = function(v)
        cfg.team.portal_high = v and v ~= "None" and v:match("%d+") or nil
        Core.save_config()
    end })

    local MM_TIP = "Queues in Global Matchmaking instead of a solo pad; the hub types the game's captcha for you. Levels without matchmaking still use the pad."
    local world = T:AddLeftGroupbox("World Joiner", "globe")
    world:AddToggle("JoinWorld", { Text = "Auto Join World", Default = cfg.world.enable, Callback = set(cfg.world, "enable") })
    world:AddDropdown("JoinWorldWorld", { Text = "Select World", Values = names("story"), Default = cfg.world.world, AllowNull = true, Callback = set(cfg.world, "world") })
    world:AddDropdown("JoinWorldAct", { Text = "Select Act", Values = { "Act 1", "Act 2", "Act 3", "Act 4", "Act 5", "Act 6", "Infinite" }, Default = cfg.world.act, Callback = set(cfg.world, "act") })
    world:AddToggle("JoinWorldHard", { Text = "Hard Mode", Default = cfg.world.hard, Callback = set(cfg.world, "hard") })
    world:AddToggle("JoinWorldMM", { Text = "Use Matchmaking", Tooltip = MM_TIP .. " Only Infinite acts support it.", Default = cfg.world.mm, Callback = set(cfg.world, "mm") })
    world:AddToggle("JoinWorldHighest", { Text = "Join Highest", Tooltip = "Furthest unlocked story act; ignores Select World / Act.", Default = cfg.world.highest, Callback = set(cfg.world, "highest") })

    local legend = T:AddLeftGroupbox("Legend Joiner", "crown")
    legend:AddToggle("JoinLegend", { Text = "Auto Join Legend", Default = cfg.legend.enable, Callback = set(cfg.legend, "enable") })
    legend:AddDropdown("JoinLegendWorld", { Text = "Select World", Values = names("legend"), Default = cfg.legend.world, AllowNull = true, Callback = set(cfg.legend, "world") })
    legend:AddDropdown("JoinLegendStage", { Text = "Select Stage", Values = { "Stage 1", "Stage 2", "Stage 3", "Stage 4", "Stage 5", "Stage 6" }, Default = cfg.legend.stage, Callback = set(cfg.legend, "stage") })
    legend:AddToggle("JoinLegendMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.legend.mm, Callback = set(cfg.legend, "mm") })

    local raid = T:AddRightGroupbox("Raid Joiner", "swords")
    raid:AddToggle("JoinRaid", { Text = "Auto Join Raid", Default = cfg.raid.enable, Callback = set(cfg.raid, "enable") })
    raid:AddDropdown("JoinRaidWorld", { Text = "Select World", Values = names("raid"), Default = cfg.raid.world, AllowNull = true, Callback = set(cfg.raid, "world") })
    raid:AddDropdown("JoinRaidLevel", { Text = "Select Level", Values = { "Level 1", "Level 2", "Level 3", "Level 4", "Level 5" }, Default = cfg.raid.level, Callback = set(cfg.raid, "level") })
    raid:AddToggle("JoinRaidMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.raid.mm, Callback = set(cfg.raid, "mm") })

    local misty = T:AddRightGroupbox("Misty Village Joiner", "moon")
    misty:AddToggle("JoinMisty", { Text = "Auto Join Misty Village", Tooltip = "Joins a Misty Village stage on a raid pad (Hard).", Default = cfg.misty.enable, Callback = set(cfg.misty, "enable") })
    misty:AddDropdown("JoinMistyStage", { Text = "Select Stage", Tooltip = "Night First plays the Night stage whenever the village is at night, Day otherwise. Night and Blood Moon need one Day clear. Day gives Scarlet Ore, Night pays 5x the Dawn Coins and relic shards, Blood Moon is far harder.", Values = { "Night First", "Blood Moon First", "Day", "Night", "Blood Moon" }, Default = cfg.misty.stage, Callback = set(cfg.misty, "stage") })
    misty:AddToggle("JoinMistyLeave", { Text = "Leave for Night or Blood Moon", Tooltip = "Leaves a Day or Night match as soon as a better stage you selected (Night First, Blood Moon First, Night, Blood Moon) opens, so the joiner takes it.", Default = cfg.misty.leave, Callback = set(cfg.misty, "leave") })
    misty:AddToggle("JoinMistyIdol", { Text = "Bring Idol on High Cost", Tooltip = "The Night stages rotate their modifiers every hour. When the stage you are about to join has High Cost, an Idol you own goes into the slot below (she negates High Cost); the unit she replaced comes back on a stage without it. Does nothing if you do not own her.", Default = cfg.misty.idol, Callback = set(cfg.misty, "idol") })
    misty:AddSlider("JoinMistyIdolSlot", { Text = "Idol Slot", Tooltip = "The hotbar slot Idol takes on High Cost stages.", Default = cfg.misty.idolSlot, Min = 1, Max = 6, Rounding = 0, Callback = set(cfg.misty, "idolSlot") })
    do -- one entry per modifier family (High Cost covers I to V), named as the game names it
        local famLabel, labels, labelFam = {}, {}, {}
        for id, m in Game.data("LevelModifiers") do
            if type(m) == "table" and m.name and family(id) == id then famLabel[id] = m.name labelFam[m.name] = id table.insert(labels, m.name) end
        end
        table.sort(labels)
        local skipDefault = {}
        for f in cfg.misty.skip do if famLabel[f] then table.insert(skipDefault, famLabel[f]) end end
        misty:AddDropdown("JoinMistySkip", { Text = "Ignore Modifiers", Tooltip = "The Night stages rotate two modifiers every hour. A stage that carries one of these is not joined (the joiner plays Day instead). High Cost covers every tier and is skipped only if you do not own Idol or Bring Idol on High Cost is off.", Values = labels, Multi = true, Default = skipDefault, Callback = function(v)
            cfg.misty.skip = {}
            for l, on in v do if on and labelFam[l] then cfg.misty.skip[labelFam[l]] = true end end
            Core.save_config()
        end })
    end
    misty:AddToggle("JoinMistyFallback", { Text = "Play Day When Closed", Tooltip = "Joins the Day stage while the selected stage is closed or locked.", Default = cfg.misty.fallback, Callback = set(cfg.misty, "fallback") })
    misty:AddToggle("JoinMistyMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.misty.mm, Callback = set(cfg.misty, "mm") })

    misty:AddDivider()
    misty:AddToggle("JoinTower", { Text = "Auto Join Misty Tower", Tooltip = "Plays the Misty Tower, solo by default (a duo with Use Matchmaking): the next floor you have not cleared (first clears give Dawn Coins).", Default = cfg.tower.enable, Callback = set(cfg.tower, "enable") })
    misty:AddSlider("JoinTowerFloor", { Text = "Tower Floor", Tooltip = "0 = the next uncleared floor. Another number replays that floor (no first-clear rewards).", Default = cfg.tower.floor, Min = 0, Max = 200, Rounding = 0, Callback = set(cfg.tower, "floor") })
    misty:AddToggle("JoinTowerMM", { Text = "Use Matchmaking (Tower)", Tooltip = MM_TIP .. " The Misty Tower is a duo mode: you are matched with one other player.", Default = cfg.tower.mm, Callback = set(cfg.tower, "mm") })

    local art = T:AddRightGroupbox("Artifact Joiner", "gem")
    art:AddToggle("JoinArtifact", { Text = "Auto Join Artifact Stage", Tooltip = "Joins this week's Artifact stage (Hard) on a raid pad. The stage changes weekly; the hub follows it.", Default = cfg.artifact.enable, Callback = set(cfg.artifact, "enable") })
    do -- this week's two stages (read when the hub loads: a stage that rotated out falls back to Auto)
        local stages = {}
        for _, wid in Game.artifact_worlds() do table.insert(stages, Worlds[wid].name) end
        art:AddDropdown("JoinArtifactStage", { Text = "Select Stage", Tooltip = "Which of this week's two Artifact stages to join. Auto = the bonus stage first.", Values = stages, Default = cfg.artifact.stage, AllowNull = true, Callback = set(cfg.artifact, "stage") })
    end
    art:AddToggle("JoinArtifactMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.artifact.mm, Callback = set(cfg.artifact, "mm") })

    local REWARDS = { "StarFruit", "StarFruitGreen", "StarFruitRed", "StarFruitPink", "StarFruitBlue", "StarFruitEpic", "star_remnant" }
    local chal = T:AddRightGroupbox("Challenge Joiner", "trophy")
    chal:AddToggle("JoinChallenge", { Text = "Auto Join Challenge", Default = cfg.challenge.enable, Callback = set(cfg.challenge, "enable") })
    chal:AddDropdown("JoinChallengeReward", { Text = "Select Reward", Tooltip = "Join only if the current challenge gives one of these. None selected = any. StarFruitEpic = Rainbow.", Values = REWARDS, Multi = true, Default = Core.keys(cfg.challenge.rewards), Callback = multi(cfg.challenge, "rewards") })
    chal:AddToggle("JoinChallengeMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.challenge.mm, Callback = set(cfg.challenge, "mm") })

    local mansion = T:AddRightGroupbox("Infinity Mansion Joiner", "castle")
    mansion:AddToggle("JoinMansion", { Text = "Auto Join Infinity Mansion", Tooltip = "Starts the highest room reached.", Default = cfg.mansion.enable, Callback = set(cfg.mansion, "enable") })
    mansion:AddToggle("JoinMansionHard", { Text = "Hard Mode", Default = cfg.mansion.hard, Callback = set(cfg.mansion, "hard") })
    mansion:AddToggle("JoinMansionMM", { Text = "Use Matchmaking", Tooltip = MM_TIP .. " Rooms 1 to 100 only; higher rooms stay solo.", Default = cfg.mansion.mm, Callback = set(cfg.mansion, "mm") })

    local seen, PORTALS = {}, {}
    for _, d in Game.data("Items") do
        if d.item_group == "Portals" and d.usage and d.usage.type == "open_portal" and not seen[d.name] then
            seen[d.name] = true table.insert(PORTALS, d.name)
        end
    end
    table.sort(PORTALS)
    local portal = T:AddRightGroupbox("Portal Joiner", "orbit")
    portal:AddToggle("JoinPortal", { Text = "Auto Join Portal", Tooltip = "Opens a portal from your inventory (one try each) and starts it solo.", Default = cfg.portal.enable, Callback = set(cfg.portal, "enable") })
    portal:AddDropdown("JoinPortalSelect", { Text = "Select Portal", Tooltip = "Only these portals are opened. Empty = none.", Values = PORTALS, Multi = true, Default = Core.keys(cfg.portal.portals), Callback = multi(cfg.portal, "portals") })
    portal:AddDropdown("JoinPortalOrder", { Text = "Portal Tier Order", Tooltip = "Tiered portals (Sky Portal) are opened lowest or highest tier first. Portals without a tier, like the secret Explosion Mage's Portal, always come first.", Values = { "Lowest Tier First", "Highest Tier First" }, Default = cfg.portal.order, Callback = set(cfg.portal, "order") })
    portal:AddSlider("JoinPortalMin", { Text = "Lowest Tier", Tooltip = "Tiered portals below this tier are skipped.", Default = cfg.portal.min, Min = 1, Max = 12, Rounding = 0, Callback = set(cfg.portal, "min") })
    portal:AddSlider("JoinPortalMax", { Text = "Highest Tier", Tooltip = "Tiered portals above this tier are skipped. Tier 3 / 4 / 5 / 6 / 8 Sky Portals have a difficulty scale of about 6 / 12 / 18 / 48 / 116.", Default = cfg.portal.max, Min = 1, Max = 12, Rounding = 0, Callback = set(cfg.portal, "max") })
    -- One entry per modifier family (High Cost covers I to V), labelled with the tier I name from the game data.
    local famLabel, labels = {}, {}
    for id, m in Game.data("LevelModifiers") do
        if type(m) == "table" and m.name and family(id) == id then famLabel[id] = m.name table.insert(labels, m.name) end
    end
    table.sort(labels)
    local labelFam = {}
    for f, l in famLabel do labelFam[l] = f end
    local skipDefault = {}
    for f in cfg.portal.skip do if famLabel[f] then table.insert(skipDefault, famLabel[f]) end end
    portal:AddDropdown("JoinPortalSkip", { Text = "Ignore Modifiers", Tooltip = "Portals carrying any of these modifiers (any tier, so High Cost skips I to V) are never opened or picked as the next portal.", Values = labels, Multi = true, Default = skipDefault, Callback = function(v)
        cfg.portal.skip = {}
        for l, on in v do if on and labelFam[l] then cfg.portal.skip[labelFam[l]] = true end end
        Core.save_config()
    end })
    portal:AddSlider("JoinPortalHighFrom", { Text = "High Tier Team From", Tooltip = "Tiered portals at or above this tier load Portal Team (High Tier) from the Team Equipper box (the Vegito team, say). Below it the normal Portal Team, or your hotbar, is used.", Default = cfg.portal.highFrom, Min = 1, Max = 12, Rounding = 0, Callback = set(cfg.portal, "highFrom") })

    local daily = T:AddRightGroupbox("Daily Challenge Joiner", "calendar")
    daily:AddToggle("JoinDaily", { Text = "Auto Join Daily Challenge", Tooltip = "Solo, from the daily pad.", Default = cfg.daily.enable, Callback = set(cfg.daily, "enable") })
    daily:AddToggle("JoinDailyMM", { Text = "Use Matchmaking", Tooltip = MM_TIP, Default = cfg.daily.mm, Callback = set(cfg.daily, "mm") })
end

Joiner.modes, Joiner.highest, Joiner.unlocked = modes, highest, unlocked
Joiner.mode_names, Joiner.mode_keys = MODE_NAMES, MODES -- the Cycle Farmer steps use the same mode names
-- False for a Misty Village stage the village clock has closed (the relic planner skips it).
Joiner.mistyWant = mistyWant
Joiner.ignoredMod = ignoredMod -- read from the executor to check the rotation and the Ignore Modifiers setting
Joiner.highCost = highCost -- read from the executor to check the rotation
function Joiner.open(levelId) return not (Levels[levelId] and Levels[levelId]._swordsmith) or mistyOpen(levelId) end
return Joiner
