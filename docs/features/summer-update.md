# Summer 2026 update (Discord log pasted 2026-11-01)

## Status
2026-11-01: impact review done, first live check done (below). The table rows are still UNVERIFIED unless listed under "Verified live".

## Verified live (2026-11-01, Potassium, Namek Act 1 Normal)
- `client_to_server` has 218 remotes (was 180), `server_to_client` 222. Every remote in remotes.md that we call still exists. New: `vote_lose_game` (works, args none, returns true, ends the match as a loss), `party_invite/kick/leave/respond_invite`, `hub_my_server`, `look_server`, `lobby_world_skip`, `get_lobby_more_params`, `get_celestial_compass_units`, `set_celestial_compass_pick`, `get_current_artifacts`, `get_artifact_passives`, `request_unequip_charm`, `claim_summer2_map_board_lines`. Args of the new ones are not read yet.
- Lobby join path unchanged: `request_join_lobby` + `request_lock_level(pad, "namek_level_1", true, "Normal")` + `request_start_game` still teleports into the match (place 14229839966). Hub re-injects through queue_on_teleport and loads clean.
- **Seamless replay**: `set_game_finished_vote "replay"` does not teleport. Same client, same `JobId`, the hub stays loaded (a marker in getgenv survived), `runs` +1, `_DATA.GameFinished` back to false, `GameStarted` false, wave 0, `VoteStart.VotingFinished` false, ~35 s later the story match auto-starts again. `game_finished` fires again next match; Auto Play resumed on its own and placed units in the new round.
- Namek Act 1 starts with money 100 now (docs said 600); income reached 600 by wave 2. Cause UNKNOWN (wave speed-up or a new modifier).

## Sweep of old features (2026-11-01, live unless marked)
| Feature | Result |
|---|---|
| Match flow: Replay | OK. Story and Challenge both replay in place; chain guard logs `match restarted in place` |
| Match flow: Next | Logic unchanged (read from the new end screen: same checks as `can_next`; Next and Replay now show only for the story-owner, so a party member's chain would be refused). The `next_story` call itself NOT run (needs a win) |
| Match flow: Raid replay | Not run (needs a raid try). `REPLAY_GAMEMODES` is now only `story` and `infinite`; raids still depend on `level_can_replay`. `level_can_replay(ld, false)` returns false for a Story loss now (was true), the hub still replays because `REPLAY_GAMEMODES.story` is true |
| Match flow: Back to Lobby | OK: `teleport_back_to_lobby` still teleports, no Private/Public chooser blocks the remote |
| Joiner: Story | OK (pad join, lock level, start) |
| Joiner: Challenge | OK: `request_join_lobby` then `request_start_game` works (Timer is 40 s now, Owner stays nil), match place is `14229762361` (not the story place), vote-start and replay worked |
| Joiner: Infinity Mansion | `request_start_infinite_tower(floor, diff)` still starts a solo run (floor 1: the season reset). New remotes `open_infinite_tower_portal` (portal others can join) and matchmaking via `request_matchmaking(make_room_id)`. In a Mansion the finish chain is empty (by design: it excluded infinite_tower), so nothing continues; the game's own button calls `request_start_infinite_tower_from_game` (Next Room / Retry) or `set_game_finished_vote "replay"` when `InfiniteTowerServiceCore.get_group_replay_room(ld, victory)` is truthy. Not built |
| Joiner: Raid, Legend, Portal, Dungeon | Pads and values unchanged (Raid 5, Challenge 4, Portals 10, Dungeon 1, Story 10). Not run |
| Event pad | `_EVENT_CHALLENGES.Lobbies` pad `_lobbytemplate_event3` now has `Level=summer2_event`, `Reward=eventchallenge`, `Weather=meteor_shower`: the Summer Hunt may use this pad. Pads now carry a `Weather` value. Level ids `summer2_event`, `summer2_portal_final` exist in `Levels` |
| Auto Play | Placement and upgrades worked in Story, Challenge and Mansion rounds, and again after a seamless replay. Flying / Soaring (hill-only targets) not tested: no air enemies met |
| Abilities / Erwin chain | OK after a seamless replay: the Leafa buff chain restarted and held 30 s buff lengths |
| Run log | OK. Mansion rows have `level = nil` (LevelData has `_infinite_tower_floor`, `floor_num`, no `id`): UNFIXED |
| Lobby tab | Read-only remotes answer (`get_hatch_setup_data`, `request_current_dailymissions`, challenges). All remotes the hub calls exist. Quiet-mode events exist with one handler each. NOT run: summons, claims, shop (whether the new reward popups still hide) |
| Hotbar data | `collection.equipped_units` keys are strings "1" to "6"; the hub already handles both |
| Dungeon, Relics, Party | Remotes exist, nothing run. `Party`: pads unchanged, so follow/host should still work; the new `party_*` remotes are not used |
| Hub load | An Obsidian load failure (`CreateWindow` nil) at 21:00 was the executor's internet, not the update |

## Code changes made 2026-11-01 for seamless replay
- `src/match.lua`: finish chain waits 15 x 1 s and stops when `GameFinished` drops (verified: logs `finish: match restarted in place`; before it fell through to the next action, e.g. Lobby, after 15 s). Vote-start loop no longer exits once voting ends (re-arms after a replay; untested on a mode that needs a vote). Wave-skip setting is turned back on when the wave counter resets after the stop wave turned it off (untested).
- `src/macro.lua`: `Macro.start()` again when `GameFinished` drops (untested: no macro was set on this account).
- Still not checked for seamless replay: Abilities/Erwin director (per-match state), Gameplay performance toggles, Dungeon module (dungeon is solo and not in the seamless list), Relic farm (always returns to the lobby), macro status bar.

## Goal
Know which hub features the update can break, in what order to check them, and which new modes are worth building.

## Likely to break (check first, in this order)
| # | Update change | Hub code affected | What to check |
|---|---|---|---|
| 1 | **Seamless Replay (BETA)**: replay restarts the match in place, no teleport (Story, Legend, Raids, Infinite, Portals, Tournaments, Challenges, Artifact stages, Summer Hunt, Mansion) | `src/match.lua` finish chain (15 s fallback to Lobby), per-match state captured once at load (`stageType`, `sentSkip`, vote-start loop), `queue_on_teleport` re-inject, macro/autoplay/abilities/runlog start-of-match setup, the `Loading` failsafe | After `set_game_finished_vote "replay"` does the script keep running with no re-inject? Does `game_finished` fire again next match? If yes the chain currently falls through to `teleport_back_to_lobby` 15 s after a successful seamless replay when Auto Lobby is on, and per-match modules never reset |
| 2 | UI overhaul, minimap, new popups | Anything that reads GUI (end screen decompile used by `can_next`/`can_replay`, `PlayerGui.Loading`, Quick Summon, hatch handlers in `lobby.lua`) | Client service names are random numbers: re-find by `getloadedmodules()`; confirm the `Loading` GUI name |
| 3 | Waves sped up (enemies spawn and move faster) | Auto Play timing, Smart Opening, macro wave/time waits, Erwin chain planner (uses cooldowns, not waves) | Re-run one story infinite and compare `_wave_time` |
| 4 | Flying rework + Soaring enemies | Auto Play hill/ground choice (hitbox/range logic assumes ground-only hits), Boss Target Priority | New `Soaring` target priority in `change_priority`; new fields in `_stats` for hits-flying |
| 5 | Unit slots 5 and 6 unlocked for all; Challenges no longer need story clear; Mansion no longer needs story clear | Joiner gating checks, Auto Equip, Auto Play slot limits | Any "level required" check we copied |
| 6 | Mansion is multiplayer (rooms 1 to 100, portal in lobby or matchmaking, vote for next room) | `request_start_infinite_tower` joiner (no pad) | Is the call signature unchanged? Is a pad/portal now needed? Rooms above 100 stay solo |
| 7 | Parties (up to 6), Private Servers, Back to Lobby choice (Private/Public) | `src/party.lua` (pad follow/host), `teleport_back_to_lobby` | Does Back to Lobby now open a chooser that blocks the call? New remotes for party/server |
| 8 | Challenges: Start button in lobby, matchmaking, Replay while active | Challenge joiner (`_CHALLENGES` pads) | Pad names and ready/start flow |
| 9 | Failed replays/teleports no longer get stuck; Vote to Lose in Settings | Loading failsafe (still useful), possible `vote_lose` remote for a failsafe | New remote name unknown |
| 10 | Remodels, tradable units, new items | Lobby inventory/auto-sell lists, `Units` table (re-read; unit ids may change) | Re-run unit/item lookups |

## New content (not built, candidates)
- **Summer Hunt**: new wave mode (50 waves), card votes every few waves (buff/challenge cards), hourly map + weather, global matchmaking or solo, Summer Pearls, Charms, Sky Portals (tiered, lobby portals), Sunny Stars (capsules), Summer Bingo. Needs a joiner (it replaces the Holiday Hunt/event pad slot, `_EVENT_CHALLENGES`) and a card-vote handler (Smart pick; the game auto-votes the selected card when the timer ends).
- **Artifacts**: weekly raid (Elf Mage NPC), artifact grades C- to SSS.
- **Celestial Compass**: pick the next Special-banner Mythic. Fits Lobby > Auto Summoner Special.
- **Summer Merchant** (Bulby on the ship): gems to Pearls (5,000/day), Star Remnants shop. Fits Lobby > Shop.
- Daily quests now give Star Remnants: Auto Claim Quest should still work, check the reward popups do not block.
- Weekly Tournament with weather, Leaderboard/Tournament/Mansion season reset, new Battle Pass (Auto Claim Battlepass).
- 2026-11-01 follow-up from Supersonic_Studios: a setting to toggle the minimap.

## Rules changed (copy into game-rules.md after verification)
- Replay is seamless in the listed modes; Tournaments, Dungeons and Mansion rooms above 100 are solo only.
- Enemy weakness in Tournaments/portals/Mansion/Daily Challenge multiplies damage on top of all buffs.
- Violentine's resurrected enemies: up to 10x her damage as health. Idol was not nerfed (fixed).

## Summer Hunt facts read from game data (2026-11-01, lobby)
- `Levels.summer2_event`: gamemode `raid`, infinite with 50 bound waves (`_override_infinite_bound_waves=50`, template `summer2_template`), `_MATCHMAKING` max 6 players, `_OVERRIDE_CAN_REPLAY=true`, **`_roguelike_mode`** present. So the Hunt cards use the roguelike remotes our Auto Modifier already hooks (`show_roguelike_options`, `select_roguelike_option`, plus new `focus_roguelike_option`, `show_roguelike_vote_result`). Do not delete the modifier code; only its card list (April cards) changes. Also `Levels.summer2_portal_final`.
- `Weather` data (ids): clear, underwater (Flooded), mana (Magical), downpour (Stormy), meteor_shower (Starfall), windy, sandstorm, rain, fire (Inferno), snow (Blizzard). Effects as in the update log; extra numbers: Magical +150 Physical resistance and +25% Magic damage; Sandstorm +75 Magic resistance, +25% Physical damage, enemies invulnerable for the first 20% of the path; Stormy range -30%, lightning stuns the unit with the most yen spent for 3 s every 10 s (farms safe); Windy lifts 20% of enemies (not bosses); Inferno enemies +50% speed, immune to slow and stun, best path ground burning. Events `change_weather_effects`, `weather_lightning_strike`. The event pad has a `Weather` value (was `meteor_shower`): probably the current weather, UNVERIFIED.
- Loadouts: `save_team_loadout`, `load_team_loadout`, `clear_team_loadout`, `change_team_loadout_name` remotes exist (args UNVERIFIED).
- Fusion: `fusion_units`, `request_fusion_information` remotes exist (Vegito); `Units.vegito` = "Fused Hero", cost 112150, damage 30000, range 33, cooldown 5.5, physical; `goku_ssj3_evolved` = Carrot (Ultra, hill unit, range 22), `vegeta_majin_evolved` = Vego (Mage II, range 19). Mechanism UNVERIFIED.

## Vegito fusion (VERIFIED live 2026-11-01, Infinity Mansion room 1, probe log `Logs/fuse_probe.log`)
- Carrot (`goku_ssj3_evolved`) gets `_stats.active_attack = "vegito_fusion"` at upgrade 7 (of 8); Vego (`vegeta_majin_evolved`) gets `"vegito_fusion_vegeta"` at upgrade 7. Below 7 the stat is the text "nil". Level 8 is not needed.
- Manual fuse: `use_active_attack(carrotModel)` returns **false** while Vego is below 7 and **true** once both are at 7. About 5 s later both are gone and one `vegito` exists (the game's own auto ability did the same at wave 15 in the dungeon runs, see auto-play.md). No wait for a boss wave, no proximity condition seen (both were placed by Auto Play, distance not measured).
- Cost: Carrot to 7 = 42,300 total spent, Vego to 7 = 69,850 total spent (both include placement), sum 112,150 = the `Units.vegito.cost` field. Vegito starts at upgrade 0/6 with `total_spent` carried over (126,150 after two upgrades of 5,000 and 9,000). Upgrade costs 5,000 / 9,000 / 12,500 / 25,000 / 50,000 / 80,000.
- Numbers at that moment (room 1 modifiers, so only the ratio counts): Carrot at 7/8 hit for 1.03M every 7 s (range 39), Vego at 7/8 74k-550k per hit while upgrading; Vegito at 2/6 hit for 3.88M every 3.99 s, range 42.6. So one Vegito at level 2 is roughly 970k dps against roughly 150k from Carrot alone.
- Matches the user's plan: cap Carrot and Vego at 7, cast the fuse the moment both are ready, put all later money into Vegito (slot "7" in Auto Play's `upgradeList`, not on the hotbar). The fused unit is not on the hotbar and Carrot/Vego slots read as empty afterwards (auto-play.md).
- **Built 2026-11-01: Auto Play > Behavior > "Auto Fuse Vegito" (default on)**, `src/autoplay.lua` (`fuseOn`, `fuseScore`, `tryFuse`, `prio` in `upgradeList`). Active only when Carrot and Vego are both on the hotbar. They are capped at upgrade 7 and, with the Fused Hero (`vegito`, slot 7), come right after the farms in the upgrade order for every method; the picker saves up for them (waits when the next one is at most 20 s of income away). `tryFuse` (every loop) casts `use_active_attack` on the unit with the higher `fuseScore` (potency x2 + range + speed + xp/4.4M + 0.3 with a relic) once both show a `fusion` ability, and on the other one if that is refused. Normal/Smart Auto Ability skip fusion abilities while the option is on (`src/abilities.lua`). Test (Mansion room 1, 22:05 to 22:09): Carrot 7 at 22:08:23, Vego 7 at 22:09:15, `fuse cast on goku_ssj3_evolved -> true (score 5.87)` the same second, Vegito upgraded 0 to 1 one second later. Before the priority change the cheapest-first order left both units low and the game fused them on its own at wave 15.
- Side effect seen: after the fusion Auto Play keeps trying to place Carrot and Vego ("Unique units may not be placed...", blocked 120 s). Harmless noise, not fixed.
- UNVERIFIED: the fusion score is a guess at what the game keeps (Vegito's own traits and stat potentials are not compared with the two sources); the yen trade-off in a Hunt (112k yen by wave N), whether the pair must be in range of each other, Vegito's `spawn_cap` 3 (a second pair?), what Stormy's stun does to a unit with 126k spent (it will be the target), whether Vegito keeps its skin/traits, and whether the fusion works while the hub's Smart auto ability also casts.

## Summer tab: Hunt toggle and weather teams (built 2026-11-01, `src/summer.lua`)
- **Facts read live in a Hunt:** the event pad `_lobbytemplate_event3` (Level `summer2_event`) carries the current weather in its `Weather` value (changed from `meteor_shower` to `snow` between 21:30 and 22:12); the map is `get_lobby_more_params()[pad]._level_data.map` (`shibuya` then, "Shibuya District", 2 lanes, Hard). In the match: `LevelData._weather`, `LevelData.map`, `_gamemode = "raid"`, place `14229762361`. The pad has `FriendsOnly=false` and a 40 s timer; `request_join_lobby(pad)` then `request_start_game(pad)` starts it (no level lock needed). Card offers come through the same `show_roguelike_options` as the April event, with the same card names ("Enemy Regen", "Plated Enemies", "Yen", "Range", "- Cooldown"): the Auto Modifier code stays. Cards seen: wave 2 offered Enemy Regen I / Plated Enemies I / Enemy Speed I, wave 5 offered Yen I / - Cooldown I / Range II (the card chosen, and whether the hub chose it, was not checked).
- **UI (Summer tab):** Summer Hunt box: toggle Auto Summer Hunt, a status label (weather and map, refreshed every 30 s). No equip button (user, 2026-11-01): the team is equipped by the toggle's loop before each join. Weather Teams box: a Weather dropdown (Any weather (default) plus the 10 weather ids, names from the `Weather` data), six searchable Slot dropdowns (all owned unit ids by name), Copy to All Weathers, Clear This Weather. Slot order = hotbar order, so the user's per-slot Auto Play settings follow it. A weather without a team uses the default one; no default means the hotbar is left alone.
- **Equip:** for each slot the best owned copy of the unit id (evolved, traits, xp: `Skins.score`) is put on the hotbar with `unequip_unit` and `equip_unit`. The server drops a call sent right after another one (found live: back-to-back unequips left a unit on the hotbar), so every call is checked against the profile and sent again once. A slot swap takes about 6 s.
- **Auto Summer Hunt (lobby loop every 5 s, one join per 40 s):** read the pad weather, equip that weather's team, `request_join_lobby`, `request_start_game`. If the team does not equip fully it does not join. Tested end to end 2026-11-01 22:18: team equipped for Blizzard, "joining the Hunt", match loaded 7 s later (the toggle was switched off right after).
- **Match end:** `Summer.want_lobby()` sends the finish chain to the lobby when the server hour changed since the hub loaded in a Hunt (`src/match.lua`), so the next team fits the new weather. UNVERIFIED that the rotation lines up with the full hour, and that the Hunt replays seamlessly (the Hunt's own replay was not run).
- **Not built:** the team planner (best DPS by element, bleed/slow rules, Vegito) that fills these presets, card choice for the Summer cards, weather-aware card voting, Charms. The presets are fully manual for now.

## Skins (user note 2026-11-01: summer skins buff yen/pearl rates and damage)
- `Skins` data: `{id, for_unit, name, _skin_rarity, _skin_set, _damage_boost, blessing}`. The `blessing` id (in `Blessings`) is only an animation set; the currency-rate effect is NOT in that data (UNVERIFIED where it lives: probably the unit's setup script or the server).
- `_skin_set == "summer2"` (this event): bulma_summer 0, frieren 1, gilgamesh 1.5, giselle 2 (Mythic), homura 2, ichigo 50 (Rare), law_2 1, saber 2.5, sakamoto 1. Older `*_summer` skins (armin, diane, kirito, tatsumaki, rukia, ...) have another set. What the numbers mean (percent? multiplier?) is UNVERIFIED: compare a placed unit's `_stats.damage` with and without the skin.
- Where it lives: skins are unique inventory items (`pd.inventory.unique_items[i].item_id = "<unit>_<set>_skin"`, 321 unique items on this account); an equipped skin is `owned_units[uuid].skin = {__save_item_info = <the item>, _skin_id}`. Applying looks like `use_unique_item(skinItemUuid, {unit_uuid = unitUuid})` (from the inventory UI code, not run); `remove_skin(unitUuid)` takes it off. `equip_unit_cosmetic` is a different thing.
- **VERIFIED 2026-11-01 (user rules: the unit must be unequipped and its current skin removed first):** `unequip_unit(unitUuid)` (returns true), `remove_skin(unitUuid)` (old skin item goes back to the inventory), `use_unique_item(skinItemUuid, {unit_uuid = unitUuid})`, then `equip_unit(unitUuid, "<slot>")` to put the unit back. Each call took effect within about 1 s, read back from `owned_units[uuid].skin._skin_id` and `.equipped_slot`. Without the first two steps the apply silently does nothing (returns nil, no message). Tested on Bulby: remove then re-apply bulma_summer, ended in slot 6 as before.
- This account: owns bulma_summer x2, ichigo_summer x17, sakamoto_summer x1, hoshino_summer x1, plus older summers; Bulby (slot 6) wears `bulma_christmas`, homura_evolved wears `homura_summer`, leafa wears halloween.
- **Summer tab (user, 2026-11-01):** the event has its own tab (`Tabs.Summer`, after Lobby). It holds Summer Skins now; the Hunt toggle and the weather-to-team presets go in it when built (no empty placeholder sections).
- **Built 2026-11-01: `src/skins.lua`, Summer tab > Summer Skins** (Show Plan, Equip Summer Skins, toggle Include older summer skins). Rules: skins with `_skin_set == "summer2"` (toggle adds `summer` / `*_summer`); a unit fits when it or the unit it evolved from (`Units[id].evolved.from`) is the skin's `for_unit` / `for_units`; best copy = evolved first, then trait count, then xp; one skin per unit, bigger `_damage_boost` claims the unit first; a unit already wearing a summer skin is left alone; a non-summer skin is replaced (it returns to the inventory). Hotbar units are put back in the same slot even when a step fails. Lobby only. Tested live: sakamoto_summer went on `sakamoto_evolved` (off the hotbar), and Bulby (hotbar slot 6, wearing Christmas) was swapped to bulma_summer and put back in slot 6 with the other five slots untouched. Not tested: several copies of one unit, a failure partway.
- Still open: the team scorer must read the equipped skin (`owned_units[uuid].skin._skin_id`); what a skin changes in a match is unmeasured.

## Open questions
- Does Next (`next_story`) also restart in place? Not tested.
- Does seamless replay apply to Raids/Portals/Challenges the same way (the hub only tested Story)?
- Joiner for Summer Hunt: pads, portals, or matchmaking only?
- Is `_LATEST_UPDATE` a new string? (`GameplaySettings._LATEST_UPDATE` returned nothing; find where the version lives.) The place name now reads "[UPD 21] Anime Adventures".
- Why does Namek Act 1 start with 100 money?

## Files touched
`src/match.lua`, `src/macro.lua`, docs.
