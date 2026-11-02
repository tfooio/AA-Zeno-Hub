# Remotes and client data (verified 2026-10-23, Potassium, lobby)

Lobby PlaceId `8304191830`. Game version string `_LATEST_UPDATE = "april 20.4.1"`.
2026-11-01 (Summer update): 218 client→server remotes, everything below still present; new ones listed in features/summer-update.md. `vote_lose_game` (no args) ends the match as a loss, handy for tests.
All client→server calls are RemoteFunctions in `ReplicatedStorage.endpoints.client_to_server` (180 of them before the update), called with `:InvokeServer(...)`. Server→client events are in `endpoints.server_to_client`. Arguments below are read from the game's own decompiled client code (`EndpointsClient.invoke_server(name, ...)`).

## Joining (lobby) - TESTED LIVE
| Call | Args | Result |
|---|---|---|
| `request_join_lobby` | `padName` [, `{selected_key = itemId}` for key lobbies] | `true`; you become Owner, pad `Active=true`, `Locked=true`, `Timer` starts at 70 and counts down |
| `request_lock_level` | `padName, levelId, friendsOnly, difficulty` | `true`; sets `Level`, `FriendsOnly`, `Locked=false` |
| `request_lock_level` (Maps/portal items) | `padName, levelId, friendsOnly, difficulty, true, mapItemUuid` | from code, not tested |
| `request_start_game` | `padName` | TESTED: returns nothing, teleports into the match (match PlaceId `14229839966`) |
| `request_leave_lobby` | `padName` | `true`; pad reset to Owner=nil, Timer=-1 |
| `request_start_infinite_tower` | `floor, difficulty` | TESTED: teleports into Infinity Mansion (no pad) |
| `get_normal_challenge` / `get_daily_challenge` | none | TESTED: current challenge, level, rewards |
| `use_portal` | `itemUuid, {friends_only = true}` | TESTED 2026-11-02: opens a portal pad for us (`_PORTALS.Lobbies`), then `request_start_game(pad)` teleports. Returns nil |
| `request_matchmaking` | `levelId` (or `"__DAILY_CHALLENGE"`) | from code, not tested |
| `leave_matchmaking` | ? | UNVERIFIED |

Difficulty is `"Normal"` or `"Hard"` (legend stages and raids default to Hard). Joining does not need the character at the pad. What happens when `Timer` hits 0 without start: UNVERIFIED (likely auto-start or kick; test in a later chat).

### Pads (workspace)
Each pad is a Model with ValueBase children: `Owner, Level, World, Difficulty, FriendsOnly, Locked, Active, Timer, Teleporting, requires_owner, Challenge, Reward, MapItem, lobby_difficulty_scale` (+ portals: `PortalReady, portal_depth, portal_override_map, portal_cf`).
| Folder | Pads | Notes |
|---|---|---|
| `_LOBBIES.Story` | `_lobbytemplategreen1..10` | story / legend (owner picks level) |
| `_RAID.Raid` | `_lobbytemplate211..215` | raids |
| `_CHALLENGES.Challenges` | `_lobbytemplate316..319` | Level/Challenge preset by server (`requires_owner=false`) |
| `_CHALLENGES.DailyChallenge` | `_lobbytemplate320` | Level=`__DAILY_CHALLENGE` |
| `_EVENT_CHALLENGES.Lobbies` | `_lobbytemplate_event3` | current event (`april2_event`) |
| `_DUNGEONS.Lobbies` | `_lobbytemplate_event222` | Level=`jjk_finger` (Cursed Womb, key lobby) |
| `_PORTALS.Lobbies` | `_lobbytemplateportal23..32` | portals (ProximityPrompt, not door touch) |
| `_MAPS.Maps` | (map item lobbies) | not listed yet |

Key lobbies are tagged `key_lobbies` (CollectionService). Level ids look like `namek_level_1` (295 levels in `Levels`). World ids (e.g. `namek`, `aot`, `jjk`, `7ds_legend`) and their `legend_stage` / `raid_world` flags are in the `Worlds` data module.

## In match (tested live 2026-10-23, Namek Act 1 Normal, unless marked)
| Call | Args | Result |
|---|---|---|
| `spawn_unit` | `unitUuid, CFrame` (game uses `CFrame.lookAt(pos, pos+look)`) | `true` on success; bad spot fires `show_message "Cannot place unit here!"`. Ground found by raycast down onto `workspace._terrain` |
| `upgrade_unit_ingame` | `unitModel` | `true`; `_stats.upgrade` +1 |
| `sell_unit_ingame` | `unitModel` | `true`; model moves to `workspace._DEAD_UNITS`; refund ~25% of total spent (775 → +193.75, income may be mixed in). Unsellable unit (Bulby): `show_message "This unit cannot be sold!"` |
| `use_active_attack` | `unitModel` | `true`; on cooldown returns `false`. Second arg not needed for Erwin |
| `change_priority` | `unitModel, "strongest"` (etc.) | works; `_stats.priority` changes. Valid names from `UnitServiceCore.get_valid_priorities` |
| `vote_wave_skip` | none | `true` |
| `vote_start` | none | returned nothing when the match had already started (story auto-starts; `_DATA.VoteStart.VotingFinished=true`) |
| `set_game_finished_vote` | `"replay"` | `true`; `vote_replay_changed`, `set_teleport_location {levelData}`, `replay_started`, then teleport to a new match |
| `teleport_back_to_lobby` | none | returns nothing, teleports to lobby |
| `set_game_finished_vote` | `"next_story"` / `"replay", {item_uuid=portalUuid}` / `"eventcontract", {...}` | from code, not tested |
| `use_custom_unit_control` | `unitModel, controlName` | from code, not tested |
| `select_roguelike_option` / `load_team_loadout` | option / loadout key | from code, not tested |
| `dungeon_start`, `dungeon_enter_room`, `dungeon_buy_shop`, `dungeon_continue_shop`, `dungeon_open_chest`, `dungeon_shrine_accept`, `dungeon_continue_death`, `dungeon_quit` | see [features/dungeon.md](features/dungeon.md) | from code (2026-10-25), not tested. Events `dungeon_changed`, `dungeon_selected_changed`; state `profile_data.dungeon_data` |

### Match state
- Money: `LocalPlayer._stats.resource` (start 600 on Namek Act 1), `_stats.resource_rate`.
- Base HP: `workspace._BASES.player.base.fake_unit.Humanoid.Health` / `MaxHealth` (90 on Act 1).
- Wave: `workspace._wave_num`, `workspace._wave_time`, `workspace._is_last_wave`, `workspace._waves_started`.
- `workspace._DATA`: `GameStarted`, `GameFinished`, `VoteStart{VotingFinished,Votes,StartTime}`, `Difficulty{...Votes}`, `LevelModifiers{player_damage_scale, player_cost_scale, player_range_scale}`, `Roguelike{WaitingForRoguelikeChoice,1,2,3}`.
- Level: `Loader.LevelData` = `{id, world, map, name, _gamemode, _difficulty, _is_actual_storymode, waves, boss, ...}`.
- Units: `workspace._UNITS` holds enemies and our units. Ours: `_stats.player.Value == LocalPlayer` (ObjectValue). Model name is the skin (`bulma_christmas`); the real id is `_stats.id`. `_stats` also has `uuid, upgrade, max_upgrade, total_spent, priority, range, damage, farm_amount, buff_multiplier, last_active_cast, spawned_units` and about 100 more. Erwin's ability spawns an `aot_generic` unit that we own.
- Buffs: each unit has `_buffs` with one NumberValue per buff kind (`damage_buff__physical`, `damage_buff__magic`, `range_buff`, ...). The value is non-zero while active (1 while Erwin's buff was on).
- `_stats.last_active_cast` is about 5h ahead of `workspace:GetServerTimeNow()` (probably a different clock): use deltas or the `unit_used_active_attack` event time, not an absolute compare. UNVERIFIED.

### Events (payloads seen)
- `buff_on(target, buffValue, false, {buff_uuid, attacker_unit, damage_types={physical={rate=0.25}}, buff_time=30, damage=0, buff_type="buff_player_unit_damage"}, false)`: Erwin gives rate 0.25 for 30s, which matches game-rules.
- `unit_used_active_attack(unit, "erwin:buff_units")`.
- `unit_spawned(model)`, `start_vote_wave_skip()`, `player_voted_wave_skip(n, total)`, `show_message(text, kind, code)` ("Wave Completed!" with code `WAVE_COMPLETED`).
- `game_finished({stats={waves_completed, kills, num_waves, time_taken, damage_dealt, victory}, victory, gem_reward, gold_reward, xp_reward, xp_updates{uuid={old_xp,new_xp}}, new_units, new_items, resource_reward, title, first_completion})`. Use this for webhooks and run logs.
- `buff_off`, `unit_cooldown`: not seen in this run (UNVERIFIED payload).
- Wave skip voted itself every wave in this run (likely the in-game auto-skip setting; the Nousigi autoexec excludes this account).

## Client data access
```lua
local L = require(game.ReplicatedStorage.src.Loader)
local Units = L.load_data(script, "Units")        -- 1156 unit defs, keyed by unit_id
local Levels = L.load_data(script, "Levels")      -- also Worlds, Maps, Items, Traits, Buffs, ...
local session = L.load_client_service(script, "LobbyServiceClient").session
local pd = session.profile_data                   -- full profile (gems, gold, inventory, ...)
```
- Units owned: `pd.collection.owned_units[uuid] = {unit_id, xp, shiny, traits, trait_stats{speed_stat,potency_stat,range_stat}, _locked, ...}`.
- Hotbar: `pd.collection.equipped_units[slot 1..6] = uuid`. Loadouts: `pd.loadouts_v2[n] = {name, saved_equipped{slot=uuid}}`; `pd.collection.selected_loadout`.
- Unit def fields: `cost, upgrade[i]{cost, damage, attack_cooldown, ...}, range, spawn_cap, global_spawn_cap, _base_damage_type ("physical"/"magic"), active_attack, active_attack_stats{attack_cooldown}, _show_as_buff_unit, hybrid_placement`.
- Currency: `pd.gem_amount`, `pd.gold_amount`, `pd.trophies`; items in `pd.inventory` (`unique_items` list + normal items).
- Client services are nil-parented ModuleScripts with random numeric names (`0.47...`); find them by `getloadedmodules()` + `decompile`, not by path.

## Tooling notes
- Potassium MCP `read_console` returns nothing (print/warn not captured). Write results to `workspace\ZenoProbe\*.txt` with `writefile` and read them from disk.
- Decompiled sources from this session: `workspace\ZenoProbe\src\` (not committed).
