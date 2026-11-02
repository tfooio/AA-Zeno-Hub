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
| [features/macro-recorder.md](features/macro-recorder.md) | How Nousigi records macros (observed) and the step format it writes |
| [features/game-tab.md](features/game-tab.md) | Smart / Normal Auto Ability behavior, per-unit smart rules, equip notes, Game-tab settings |
| [features/lobby-tab.md](features/lobby-tab.md) | Claimer, gold shop, equip best remote calls; equip_unit argument format |
| [features/joiners.md](features/joiners.md) | How Nousigi's joiners call the lobby remotes (partial), matchmaking place and captcha note |
| [features/auto-play.md](features/auto-play.md) | Auto Play: how spots are found (lanes, game placement rules, hitboxes), options, what is verified |
| [features/place-anywhere.md](features/place-anywhere.md) | Place Anywhere (stack units, place on the road): client-only check, live test results, what is still open |
| [features/relics.md](features/relics.md) | Relic farming: recipes, drop sources, craft call, planner (fewest runs, best yield stage), what is unverified |
| [features/summer-update.md](features/summer-update.md) | Summer 2026 update (2026-11-01): what it can break, check order, new modes to build |
| [features/inf-range.md](features/inf-range.md) | Inf Range tab: Follow Enemy (Maximized / Closest to base), Follow Player / Cursor, Set Position; what is verified |
| [features/competitor-ideas.md](features/competitor-ideas.md) | What to take from Carti Hub (Infinite Range first), what to skip (lag switch) |
| `reference/goomba-ui-dump.txt` | Goomba Hub's AutoPlay options (observed 2026-10-25; its placing was not observed) |
| `reference/nousigi-config-defaults.json` | Nousigi's saved settings (webhook cleared): every option key, choice lists and defaults |
| `reference/nousigi-ui-dump.txt` | Condensed dump (2026-10-23) of every tab, section, option title and description in Nousigi's AA UI, read from its live GUI. Tabs: Lobby, Joiner, Game, Auto Play, Macro, Webhook, Misc. Use as the feature checklist. |
| `samples/` | Real macro files from other hubs (AA and another game) |
| `../tools/erwin-sim/` | Python simulations of the buff chain (steady state, opening) |

Status as of 2026-10-23: executor (Potassium) connected. Lobby and in-match remotes, match state and unit/profile data verified live.
