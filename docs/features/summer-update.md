# Summer 2026 update (Discord log pasted 2026-11-01)

## Status
2026-11-01: impact review done, first live check done (below). The table rows are still UNVERIFIED unless listed under "Verified live".

## Verified live (2026-11-01, Potassium, Namek Act 1 Normal)
- `client_to_server` has 218 remotes (was 180), `server_to_client` 222. Every remote in remotes.md that we call still exists. New: `vote_lose_game` (works, args none, returns true, ends the match as a loss), `party_invite/kick/leave/respond_invite`, `hub_my_server`, `look_server`, `lobby_world_skip`, `get_lobby_more_params`, `get_celestial_compass_units`, `set_celestial_compass_pick`, `get_current_artifacts`, `get_artifact_passives`, `request_unequip_charm`, `claim_summer2_map_board_lines`. Args of the new ones are not read yet.
- Lobby join path unchanged: `request_join_lobby` + `request_lock_level(pad, "namek_level_1", true, "Normal")` + `request_start_game` still teleports into the match (place 14229839966). Hub re-injects through queue_on_teleport and loads clean.
- **Seamless replay**: `set_game_finished_vote "replay"` does not teleport. Same client, same `JobId`, the hub stays loaded (a marker in getgenv survived), `runs` +1, `_DATA.GameFinished` back to false, `GameStarted` false, wave 0, `VoteStart.VotingFinished` false, ~35 s later the story match auto-starts again. `game_finished` fires again next match; Auto Play resumed on its own and placed units in the new round.
- Namek Act 1 starts with money 100 now (docs said 600); income reached 600 by wave 2. Cause UNKNOWN (wave speed-up or a new modifier).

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

## Open questions
- Does Next (`next_story`) also restart in place? Not tested.
- Does seamless replay apply to Raids/Portals/Challenges the same way (the hub only tested Story)?
- Joiner for Summer Hunt: pads, portals, or matchmaking only?
- Is `_LATEST_UPDATE` a new string? (`GameplaySettings._LATEST_UPDATE` returned nothing; find where the version lives.) The place name now reads "[UPD 21] Anime Adventures".
- Why does Namek Act 1 start with 100 money?

## Files touched
`src/match.lua`, `src/macro.lua`, docs.
