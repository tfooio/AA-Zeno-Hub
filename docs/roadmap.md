# Roadmap

Statuses: planned / in design / in progress / done. One chat per row (split big rows into several chats).

## 0. Discovery (needs executor)
| Item | Status |
|---|---|
| Remote spy: place, upgrade, sell, target, ability, skip, start, joiners | done (tested live, see [remotes](remotes.md)) |
| Game state: wave, timer, money, base HP | done |
| Unit data dump, inventory structure, buff/cooldown readout | done; Erwin chain tier check and `buff_off` payload still open |

## 1. Build order (one chat each, in this order)
Each chat: read `index.md`, `decisions.md`, `features/core.md` and its own feature note; test live through Potassium; update notes before ending.

| # | Feature (chat) | Scope | Done when | Status |
|---|---|---|---|---|
| 1 | Core + UI shell ([notes](features/core.md)) | loader, core, game helper, Obsidian tabs, teleport re-inject | runs in lobby and match | done |
| 2 | Match flow (Auto tab) | auto vote start, auto wave skip, auto replay / next / leave to lobby after `game_finished`, anti-AFK | an unattended match loops replay 3 times | planned |
| 3 | Run log | append one JSON line per match from `game_finished` (mode, map, result, waves, time, rewards, drops) to `Datauns\<UserName>.jsonl`; emit `run_finished` | 3 runs logged with correct fields | planned |
| 4 | Webhook | Discord embed on `run_finished` (result, rewards, drops), URL per account in config, test button | message arrives; URL never committed | planned |
| 5 | Macro player + status bar | load Nousigi-format JSON, place/upgrade/sell/target by money and wave, retries and skip, macro per mode+map dropdown, draggable status overlay | a sample macro clears Namek Act 1 | planned |
| 6 | Macro recorder | create file, hook our own remote calls (spawn/upgrade/sell/priority/ability), save on stop and at match end, overwrite warning | record a run, replay it with #5, same result | planned |
| 7 | Joiners | story, legend, raid, challenges, daily, event: pick target and difficulty, join, lock, start; resume after lobby teleport | each mode joins from the lobby with no input | planned |
| 8 | Auto Erwin / Wendy / Elfy ([notes](features/auto-erwin.md)) | first a short discovery (chain tiers, `buff_off`, cooldown readout), then Cycle mode, then Smart mode | buff uptime logged near the sim numbers | in design |
| 9 | Hosted build for friends | public loader URL (repo stays private), version check, config defaults | a friend's account loads it with one line | planned |
| 10 | Utility pack | boost FPS, delete map, unit highlight, range preview, auto sell | toggles work and persist | planned |
| 11 | Portals and infinity mansion joiners | portal item pick, portal replay vote, mansion | one portal run loops | planned |
| 12 | Shops, summons, quests | auto claim quests and dailies, auto summon/shop with limits | items claimed without input | planned |

Order reasons: 2 makes every later test unattended; 3 and 4 reuse the `game_finished` payload already verified; the player comes before the recorder because Nousigi sample macros exist to test it; joiners close the loop lobby → match → lobby; Erwin needs the macro player to skip ability steps.

## 3. Complex (after the game revamp is known)
Goal-based item farming, Dungeon automation, Auto Play (no macro), macro editor, macro dry-run, per-run stats.
