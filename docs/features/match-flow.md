# Match flow (Auto tab, roadmap #2)

## Status
Done 2026-10-23 (replay loop and Next tested live). Lobby fallback still untested.

## Goal
Unattended matches: auto vote start, auto wave skip, replay / next / lobby after `game_finished`, anti-AFK.

## Design
- `src/match.lua`, loaded by the loader after the UI (pcall). Adds the "Match flow" groupbox to the Auto tab.
- Options in `Core.config.auto` (hub.json): `vote_start`, `wave_skip`, `next`, `replay`, `lobby`, `finish_delay` (s), `anti_afk`. Saved on every change, so they survive teleports with no SaveManager config.
- Vote start: while `_DATA.VoteStart.VotingFinished` is false, call `vote_start` every 2 s (server errors on the first votes after load, harmless).
- Wave skip: on `start_vote_wave_skip`, call `vote_wave_skip`.
- `game_finished`: `Core.emit("game_finished", result)` (for run log / webhook), then build a chain of enabled + available actions in order Next → Replay → Lobby, save config (`auto.runs` +1), and call each in turn, 15 s apart, until one teleports.
- Availability copies the end screen's own logic (`0.0247...lua` decompile): Next = story + victory + `ProgressionServiceCore.get_next_story_level(id)`; Replay = story victory, or `GameplaySettings.REPLAY_GAMEMODES[_gamemode]`, or `LevelServiceCore.level_can_replay(LevelData, victory)`. Portals, contracts, dungeons, infinite tower are excluded (they need a pick UI). Portals have their own step since 2026-11-02: with Replay on, `Joiner.next_portal()` picks the next portal and the chain sends `set_game_finished_vote("replay", {item_uuid})` (see joiners.md).
- Anti-AFK: `LocalPlayer.Idled` → `VirtualUser:ClickButton2`. Runs in lobby and match.

## Verified facts
- `game_finished`, `start_vote_wave_skip`, `replay_started`, `vote_replay_changed` are RemoteEvents in `endpoints.server_to_client`.
- In the match place the endpoint folders are not populated when the hub loads: always `WaitForChild` (now done in `Game.remote`). The first version crashed here, so auto replay never hooked `game_finished`.
- Namek Act 1 loss: `level_can_replay` is true (chain = Replay, Lobby). Win chain = Next, Replay, Lobby.
- Unattended loop: 3 losses on Namek Act 1 in a row, each `game_finished` → replay vote 3 s later → re-injected hub in the new match ~3 s after that (11:17–11:23). No load errors.
- In the match, `LobbyServiceClient` has no session; the hotbar is at `GUIService.session.collection.collection_profile_data.equipped_units` (also `StatsServiceClient`, `UnitCollectionServiceClient`).
- Next: win on Namek Act 1 (one Erwin, upgraded to max) → chain 3 → `next_story` 3 s later → hub reloaded in `namek_level_2` 8 s after that.

## UNVERIFIED
- Lobby fallback after a call that does not teleport (needs a case where Replay is refused).
- `vote_start` on a mode that does not auto-start (raid/infinite).
- Anti-AFK actually prevents the 20 min kick (not waited out).
- 11:31:22: left Act 2 to the lobby 42 s after load with no `game_finished` or finish log line. Not from this hub or Nousigi (excludes this account by username). Cause unknown; watch for it.

## Open questions
- Stop after N runs / on a goal: belongs to Farm Goals, not here.

## Files touched
`src/match.lua`, `src/game.lua` (`Game.remote` waits for the endpoint), `loader.lua`.

## Seamless replay (2026-11-01)
Replay no longer teleports (Story, Challenge verified). The finish chain waits 15 s in 1 s steps and stops when `_DATA.GameFinished` drops; vote-start keeps polling; wave skip re-enables itself; the macro restarts. Details and Mansion gap: [summer-update.md](summer-update.md).

## Loading failsafe (2026-10-26)
- `src/match.lua` (lobby and match): if `PlayerGui.Loading` (the game's own "Traveling to..." screen) stays Enabled for `load_timeout` s (default 60, slider 30 to 300, toggle `load_failsafe` on, Misc > Secure), the hub saves its config and calls `TeleportService:Teleport(8304191830)`; retries after another full timeout. TeleportService, not the `teleport_back_to_lobby` remote, because that remote may not answer while the server is stuck.
- `loader.lua`: separate fixed 60 s guard for Roblox itself never finishing `game.Loaded` (then no module runs, so no config either).
- Seen stuck 2026-10-26: dungeon room (Ant Kingdom, depth 11) loaded, `_initial_client_ready` and `SERVER_READY` true, wave 0, no character, `Loading` GUI still enabled, Performance Mode on. Cause UNKNOWN (Performance Mode not ruled out). The `Loading` GUI has no script of its own; what closes it is UNVERIFIED.
- Verified live 2026-10-26: the same `TeleportService:Teleport(8304191830)` call, run from the stuck state, returned the client to the lobby (new job id), and the joiner re-entered the dungeon. The 60 s timer itself was not waited out.
