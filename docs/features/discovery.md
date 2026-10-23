# Discovery

## Status
Lobby pass and first match pass done 2026-10-23 (Namek Act 1: start, spawn, upgrade, ability, priority, sell, wave skip, replay, back to lobby all work).

## Goal
Verify every remote, arg and data path the hub needs before writing modules.

## Design
Probe scripts run through Potassium MCP, write results to `workspace\ZenoProbe\`, read from disk. Find client code via `getloadedmodules()` + `decompile` and grep for `invoke_server("<name>"`.

## Verified facts
See [../remotes.md](../remotes.md). Live tests: `request_join_lobby`, `request_lock_level`, `request_leave_lobby` (all return `true`), and read-only `get_normal_challenge`, `get_daily_challenge`, `get_event_challenges`, `get_current_event`, `get_lobby_more_params`. Units, loadouts and profile read from `LobbyServiceClient.session.profile_data`.

## UNVERIFIED
- `request_matchmaking`, what happens when the pad Timer reaches 0, `vote_start` before a match auto-starts (raids/infinite?).
- `next_story`, portal replay, `buff_off` / `unit_cooldown` payloads, the clock behind `last_active_cast`, exact sell refund %.

## Open questions
- Next: an Erwin chain test (2+ Erwins, cast on each other) to confirm tier growth and the `buff_on` rate per tier; check `buff_off` timing.
- Save the probe scripts as files in `tools/probes/` so later chats can rerun them (not done yet).
- `nousigi.lua` is in Potassium autoexec (changed 2026-10-23); it may auto-join or auto-play and interfere with tests. Disable it for testing.

## Files touched
docs only (`remotes.md`, `game-rules.md`, `roadmap.md`, `index.md`, `decisions.md`).
