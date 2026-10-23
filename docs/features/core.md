# Core (loader, core modules, UI shell)

## Status
Done 2026-10-23. Tested live in lobby and match (Namek Act 1) on Potassium.

## Goal
Skeleton every feature builds on: loader, folders, log, per-account config, event bus, game read helper, teleport re-inject, empty Obsidian UI.

## Design
- `loader.lua`: waits for game load, unloads a previous instance, sets `getgenv().ZenoHub` (`Hub`), queues itself on teleport, loads `core`, `game`, `ui`. `Hub.mode` = `"lobby"` if PlaceId is `8304191830`, else `"match"`. `Hub.require(name)` loads `src/<name>.lua` and passes `Hub` as `...`.
- Dev mode: on when `workspace\Zeno Hub\Dev\loader.lua` exists. Run `tools/sync.ps1` after every edit; it mirrors `loader.lua` + `src\` there. Run with `loadstring(readfile("Zeno Hub/Dev/loader.lua"))()`. Hosted mode: `BASE_URL` in loader (not set yet).
- `src/core.lua`: `Core.paths`, `Core.log(...)` → `Logs\<UserName>_<date>.log`, `Core.config` + `Core.save_config()` → `Config\<UserName>\hub.json` (non-UI state), `Core.on(name, fn)` (returns unsubscribe) / `Core.emit(name, ...)`.
- `src/game.lua`: `Game.loader()`, `Game.data(name)`, `Game.profile()`, `Game.remote(name)`, `Game.invoke(name, ...)`, `Game.state()` → `{money, wave, wave_time, last_wave, hp, max_hp, level}` (nil/0 where not present).
- `src/ui.lua`: Obsidian (+ SaveManager in `Config\<UserName>\settings`, autoload). Tabs: Macro, Joiners, Auto, Farm Goals, Webhook, Settings. Settings has a Debug groupbox (mode, level, money, wave, base HP, gems, gold; 1 s refresh) and an Unload button. Toggle key RightControl.
- Teleport: the queued string is guarded with `getgenv().ZenoHubBooted`, and each server queues once (`ZenoHubQueued`).

## Verified facts
- `readfile` cannot read outside `workspace`, and does not follow a directory junction (returns nil). Hence the sync script.
- `queue_on_teleport` exists; Potassium keeps every queued string (a reload in the same server queued a second copy → two loads after teleport). Guard fixes it: lobby → lobby rejoin gave exactly one load.
- Re-inject works on `request_start_game` (lobby → match), `teleport_back_to_lobby` and `TeleportService:Teleport`.
- `LocalPlayer.OnTeleport` did not fire (no log line on 3 teleports), so state must be saved explicitly before calling a teleporting remote.
- `workspace._MAP_CONFIG` = `{Area (StringValue, e.g. "namek"), IsLobby (BoolValue)}`; PlaceId check is enough, not used.
- `script` works as the `load_data` / `load_client_service` argument inside a `loadstring` module.
- Match start sits in "Vote start" (0/1) on Namek Act 1 when the hub does nothing: money and wave read 0 until it starts.

## UNVERIFIED
- Behaviour with the Nousigi autoexec active (was active during these tests; no visible conflict).
- Obsidian `main` updates may break the UI (not pinned).

## Open questions
- Hosted URL for friends (repo is private; raw GitHub needs a token, so likely a separate public build or gist).

## Files touched
`loader.lua`, `src/core.lua`, `src/game.lua`, `src/ui.lua`, `tools/sync.ps1`, docs.
