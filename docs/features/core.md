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
- `src/ui.lua`: Obsidian (+ SaveManager in `Config\<UserName>\settings`, autoload). Tabs (Nousigi order): Lobby, Joiner, Game, Auto Play, Macro, Webhook, Misc, Settings; each module adds its own groupboxes, titled like Nousigi's sections. Settings has a Debug groupbox (mode, level, money, wave, base HP, gems, gold; 1 s refresh) and an Unload button. Toggle key RightControl.
- Teleport: the queued string is guarded with `getgenv().ZenoHubBooted`, and each server queues once (`ZenoHubQueued`).

## Look (2026-11-02, user wanted a softer, more visual UI like another hub)
- `ui.lua` sets `Library.Scheme` (dark navy, pink accent `240,143,181`) before `CreateWindow`, plus `CornerRadius 12`, `Font GothamMedium`, `TabButtonsStyle` (padding 6, tab radius 8), tab-switch and dropdown animations, size 820x560. A theme saved as default in Settings > Themes still overrides the colors.
- Verified in the lobby: accent, rounding and font applied, no errors. Not done: sidebar section headings, user card, glass transparency (not built into Obsidian). Next: visual Auto Play (unit portrait strip, order rows) through `Groupbox:AddUIPassthrough`; unit icon asset ids are UNVERIFIED.

## Verified facts
- `readfile` cannot read outside `workspace`, and does not follow a directory junction (returns nil). Hence the sync script.
- `queue_on_teleport` exists; Potassium keeps every queued string (a reload in the same server queued a second copy → two loads after teleport). Guard fixes it: lobby → lobby rejoin gave exactly one load.
- Re-inject works on `request_start_game` (lobby → match), `teleport_back_to_lobby` and `TeleportService:Teleport`.
- `LocalPlayer.OnTeleport` did not fire (no log line on 3 teleports), so state must be saved explicitly before calling a teleporting remote.
- `workspace._MAP_CONFIG` = `{Area (StringValue, e.g. "namek"), IsLobby (BoolValue)}`; PlaceId check is enough, not used.
- `script` works as the `load_data` / `load_client_service` argument inside a `loadstring` module.
- Match start sits in "Vote start" (0/1) on Namek Act 1 when the hub does nothing: money and wave read 0 until it starts.

## UNVERIFIED
- Obsidian `main` updates may break the UI (not pinned).

## Open questions
- Hosted URL for friends (repo is private; raw GitHub needs a token, so likely a separate public build or gist).

## Friend package (2026-10-26, user: set it up for a friend, same way the user runs it)
- `python tools/pack_friend.py` builds `dist/ZenoHub-<rev>.zip` from the **last commit** (not the working tree, so another session's half-done edits never ship): `Zeno Hub/Dev/loader.lua`, `src/`, `VERSION.txt`, and `Zeno Hub/README.txt` (needs, install, autoexec line, saved-file locations, update steps). The friend unzips into the executor's `workspace`, then runs `loadstring(readfile("Zeno Hub/Dev/loader.lua"))()`, i.e. the same dev-mode layout the user runs. Nothing is published; `dist/` is gitignored.
- Checked: no webhook, token or account name in the shipped files; all 13 files compile in the user's client (compile only); first run creates its own folders and a per-account config. NOT done: a real fresh install on another machine or executor, and the hosted build (`BASE_URL`), which would need a public place to serve the files.
- Needed from the friend's executor: readfile, writefile, appendfile, isfile, isfolder, makefolder, listfiles, delfile, loadstring, game:HttpGet, getgenv, gethui; queue_on_teleport (re-run after teleports); hookmetamethod, newcclosure, checkcaller, getnamecallmethod (macro recording only).
- **Hosted build (user, 2026-10-26: a one-line loadstring is easier than a zip):** `python tools/publish_dist.py` builds the public repo `tfooio/zeno-hub-dist` (loader with `BASE_URL` set to its raw URL + `src/`, README.md, VERSION.txt) from the last commit into `dist/zeno-hub-dist` (gitignored); `--push` also pushes. The dev repo `AA-Zeno-Hub` stays private. The friend runs `loadstring(game:HttpGet("https://raw.githubusercontent.com/tfooio/zeno-hub-dist/main/loader.lua"))()` (or saves it in `autoexec`). A machine with Dev files can test the hosted path with `getgenv().ZenoForceHosted = true` first. **Status: live (2026-10-26).** The user created the public repo (the session's safety check blocked creating it from here); `publish_dist.py --push` published 8b6a597. Verified: all 13 files fetched from the raw URL are byte-identical to the build; a launch from the raw URL with `ZenoForceHosted` in the user's client gave `dev=false`, all 12 modules, 10 tabs, no ERROR lines, 3 s. A docs-only commit does not need a republish (the shipped files do not change); republish after any change to `loader.lua` or `src/`. raw.githubusercontent caches about 5 min per push.
- **Autoexec stays current (2026-10-26, user):** `autoexec\zeno_hub.lua` (in the Potassium folder, not the repo) loads `workspace\Zeno Hub\Dev\loader.lua`; if that file is missing it loads the public build instead (hosted mode). `tools/sync.ps1` mirrors the working tree into `Dev` and writes `Dev\VERSION.txt` (commit, number of uncommitted files, sync time); the loader writes it to the hub log (`loaded ... dev 61dc617 +5 uncommitted synced 2026-10-26 13:24`), so the running version is visible. `publish_dist.py` re-syncs `Dev` as its last step. I sync after every edit. NOT automatic for commits made outside Claude: git hooks that sync after every commit were blocked by the session's safety check (persistent code); `sh tools/install_hooks.sh` installs them if the user wants that. Verified: normal boot uses Dev, forced fallback loads the hosted build.
- First package: 2100f03. The user's own working tree differed for autoplay, dungeon and webhook (uncommitted edits), so the friend got the committed versions of those three.

## Files touched
`loader.lua`, `src/core.lua`, `src/game.lua`, `src/ui.lua`, `tools/sync.ps1`, docs.
