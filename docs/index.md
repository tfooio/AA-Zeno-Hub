# Docs index

| Note | What is in it |
|---|---|
| [roadmap.md](roadmap.md) | Feature list with status, build order |
| [decisions.md](decisions.md) | Decisions made and why (do not re-litigate) |
| [game-rules.md](game-rules.md) | Game mechanics and facts, each marked verified or not |
| [macro-format.md](macro-format.md) | Macro JSON format, observed from sample files, plus our extensions |
| [architecture.md](architecture.md) | Modules, folders, lobby vs match flow, config |
| [remotes.md](remotes.md) | Verified remotes, args, lobby pads, client data paths |
| [features/discovery.md](features/discovery.md) | Executor discovery status and next steps |
| [features/core.md](features/core.md) | Loader, core modules, UI shell, dev sync, teleport re-inject |
| [features/auto-erwin.md](features/auto-erwin.md) | Erwin/Wendy/Elfy buff chain director |
| [features/match-flow.md](features/match-flow.md) | Auto tab: vote start, wave skip, next/replay/lobby chain, anti-AFK |
| [features/run-log.md](features/run-log.md) | One JSON line per match, `run_finished` event |
| [features/webhook.md](features/webhook.md) | Discord embed per match, URL per account, test button |
| `samples/` | Real macro files from other hubs (AA and another game) |
| `../tools/erwin-sim/` | Python simulations of the buff chain (steady state, opening) |

Status as of 2026-10-23: executor (Potassium) connected. Lobby and in-match remotes, match state and unit/profile data verified live.
