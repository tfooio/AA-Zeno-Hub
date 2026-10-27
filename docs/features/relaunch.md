# Rejoin / relaunch (roadmap #14 failsafe, outside the game)

## Status
Active and VERIFIED 2026-10-26: the game window was killed at 20:24:49; RAM relaunched it at about 20:26:04 (~75 s: 60 s RelaunchDelay plus scan), Potassium attached by itself, the autoexec loaded the hub in the lobby (log 20:26:06) and Nexus reconnected. Not yet tested: a real disconnect (Nexus 45 s shutdown), or Roblox closing while in a match (RAM relaunches to the lobby place).

## Why
A script inside the game cannot restart a client that closed, crashed or lost its executor. Seen 2026-10-26: Roblox still open on the dungeon Defeat screen, Potassium detached (no client), hub not running, nothing pressed Next.

## Design: Roblox Account Manager (RAM) Account Control + Nexus
- RAM (portable, `Downloads\Roblox.Account.Manager.3.7.2 (1)`, already running) has Account Control: a websocket server on `localhost:5242`. The Nexus Lua script runs in the game and connects to it; `Nexus:SetAutoRelaunch(true)` and `Nexus:SetPlaceId(id)` tell RAM to relaunch this account into that place when it is gone (RAM setting `[AccountControl] RelaunchDelay = 60`).
- Nexus closes the game 45 s after a disconnect error (`Nexus.ShutdownTime`), and if the game has not loaded in 60 s, so RAM can relaunch. `getgenv().NoShutdown = true` turns that off.
- `Nexus:Send` asserts the socket is connected, so the settings are re-applied on every `Nexus.Connected`.
- Needs a `WebSocket.connect` function in the executor: UNVERIFIED for Potassium (check `WebSocket and WebSocket.connect` when a client is attached). Without it, RAM's Account Control > Settings > "Use Presence API" relaunches an account that is no longer in game, with no script (cannot see a detached executor).
- Docs: https://github.com/ic3w0lf22/Roblox-Account-Manager (archived Oct 2024), `RBX Alt Manager/Nexus/NexusDocs.md`.

## Files (all outside the repo)
- `workspace\Zeno Hub\Nexus\Nexus.lua`: the official script, reviewed (only connects to localhost:5242, runs code RAM sends it), pinned copy; source in `SOURCE.txt`.
- `workspace\Zeno Hub\Nexus\zeno_nexus.lua`: the autoexec file, staged. Creating it directly in `Potassium\autoexec` was blocked by the session's safety check (autoexec = runs at every game start).

## Steps for the user
1. Copy `workspace\Zeno Hub\Nexus\zeno_nexus.lua` to `Potassium\autoexec\`.
2. Open RAM and click **Account Control** (leave it open). The GamingBros_YT account must be in RAM's list; its account file is encrypted so this was not checked.
Then restart the game once so Nexus loads.

## RAM log findings (2026-10-26)
- No Nexus / Account Control / relaunch lines in RAM's log, ports 5242 and 7963 not listening, no autoexec file loads Nexus: it was never running.
- RAM logs `ClientSettingsPatcher: Can't patch ClientAppSettings, RobloxPlayerBeta.exe not found` on each launch; launching still works.
