# Roadmap

Goal (2026-10-23): every feature Nousigi's AA script has, structured the same way (tabs, sections, option names), plus our own extras. Source of truth for the list: `reference/nousigi-ui-dump.txt`. Differences from Nousigi are listed under "Our changes".

Statuses: done / in progress / planned / skip. One chat per row of the build order.

## UI structure (matches Nousigi)
Sidebar tabs, in order: **Lobby, Joiner, Game, Auto Play, Macro, Webhook, Misc, Settings** (Settings = Information, UI setting, failsafe, config import/export, our Debug group). Inside a tab: sections with a title, then checkboxes, sliders, dropdowns, buttons. Each option has a one-line description.
Done 2026-10-23: `src/ui.lua` creates these 8 tabs; each module adds its own sections when it is built (no empty placeholder sections).

## Done so far
Core + UI shell, UI restructure to Nousigi tabs, Match flow (vote start, skip wave, next/replay/lobby, anti-AFK), Run log, Webhook (game finished + test). Macro player. Auto Play.

## Build order (one chat each)
Each chat: read `index.md`, `decisions.md`, `features/core.md` and its own feature note; test live through Potassium; update notes before ending.

| # | Feature (chat) | Covers checklist tabs | Status |
|---|---|---|---|
| 1 | Core + UI shell | — | done |
| 2 | Match flow | Game: Game Finished (Next/Replay/Lobby), Auto Vote Start, Auto Skip Wave | done |
| 3 | Run log | — | done |
| 4 | Webhook | Webhook | done for game finished; other events below |
| 5 | Macro player + status bar | Macro: Play Macro, retry limit, ignore timing | done |
| 6 | Macro recorder + manager | Macro: Manage, Importer/Exporter, Record, equip units | Manage + Record done; Importer/Exporter, equip units planned |
| 7 | UI restructure to Nousigi tabs | all tabs | done (tabs; sections come with each feature) |
| 8 | Joiners: world, legend, raid, mansion, challenge, daily | Joiner | done (no matchmaking, no Teleport Lobby new Challenge) |
| 9 | Game tab: sell, leave, modifier, performance | Game | done; Performance Mode added 2026-10-26, untested in a match (Unit Statistics, Manual Modified not built) |
| 10 | Auto Erwin / Wendy / Elfy + Smart Auto Ability | Game: Abilities | done (Erwin chain and Shadowgirl rotation verified; Wendy, Elfy, Snow Reaper not run) |
| 11 | Auto Play (no macro) | Auto Play | done 2026-10-25 (place order / wave / limit, positions, upgrades; verified story infinite, raid, dungeon room; see features/auto-play.md for what is not built) |
| 12 | Lobby tab: claimers, shop, summons, inventory | Lobby | built 2026-10-26, tested live (see features/lobby-tab.md); not built: Highlight obtainable Units, Team (Auto Equip Macro's Units) |
| 13 | Dungeon + Dungeon Run + Assassin Contract + Portal joiners | Joiner | partial: Dungeon Run built, Portal joiner built and run live 2026-11-02 (features/joiners.md); Dungeon (Cursed Womb) and Assassin Contract not built |
| 14 | Misc, Settings, failsafe, config import/export | Misc, Settings | built 2026-10-26 (features/misc-settings.md); match-only parts, real kick and webhook send not run. External relaunch via RAM+Nexus verified (features/relaunch.md) |
| 15 | Hosted build for friends | — | done: public repo tfooio/zeno-hub-dist, one-line loadstring (tools/publish_dist.py --push to update) |
| 17 | Summer 2026 update: re-verify (seamless replay first), then Summer Hunt joiner / card votes, Mansion multiplayer, Celestial Compass | in progress 2026-11-01: remotes diffed, seamless replay verified and match flow/macro patched (features/summer-update.md); Next, raids, abilities, Summer Hunt still to check |
| 18 | Summer Skins (equip owned summer skins on the best unit copy) | built 2026-11-01 (src/skins.lua, Summer tab; features/summer-update.md) |
| 19 | Auto Fuse Vegito in Auto Play | built and tested 2026-11-01 (features/summer-update.md) |
| 20 | Summer tab: Auto Summer Hunt with its own team planner and autopilot Auto Play settings, saved teams per weather | built 2026-11-01, tested live through a planned Hunt (src/summer.lua); not verified: plan quality (crude scoring), the hour-change return, weather cards |
| 16 | Goal farming (relics, crafting recipes) | our extra | built 2026-10-26 (features/relics.md); planner tested read-only, real craft and farm run not yet run |

## Full feature checklist (mirrors Nousigi)
Mark each row done in the feature's chat. `Own` = extra we add.

### Lobby
- Misc: Redeem all Codes, Right Click Teleport, Right Click Move (not built), Max Camera Zoom Distance, Open GUI (dropdown)
- Claimer: Auto Claim Quest, Auto Accept Daily Mission, Auto Claim Level Milestone, Auto Claim Battlepass
- Shop: Auto Gold Shop (+ Select Buy Item)
- Visual Inventory: Fake Trait Reroll GUI (local preview only), Highlight obtainable Units
- Inventory: Auto Open Star (Capsule). Auto Equip Best is dropped (user, 2026-10-25); Auto Equip Macro's Units goes in a Lobby "Team" section instead (see Macro Importer/Exporter)
- Auto Summon Banner: Unselect if Summoned, Teleport Lobby new Banner, Select Auto Sell Rarity (Summon)
- Auto Summoner Special / Legacy (+ Auto Exchange Legacy Gem Amount) / Event (+ Select Banner)

### Joiner
- Auto Join Setting: Joiner Cooldown
- World Joiner: Auto Join World, Select World, Select Act, Hard Mode, Join Highest, Join Matchmaking
- Legend Joiner: Auto Join Legend, Select Stage
- Raid Joiner: Auto Join Raid, Select Level
- Infinity Mansion Joiner: Auto Join Infinity Mansion
- Holiday Hunt Joiner: Auto Join Event (Matchmaking), Join Solo, Select Event
- Dungeon Joiner (Cursed Womb key): Auto Join Dungeon
- Portal Joiner: Auto Join Portal, Select Portal
- Dungeon Run Joiner: Auto Join Dungeon Run, Auto Start Dungeon, Auto Buy Dungeon Shop (item priority), Auto Accept Shrine, Decline Shrine Curse, Open All Chest after Depth
- Assassin Contract Joiner: Auto Join (Matchmaking), Tier Required, Select Ignore Challenge, Select Ignore Buff, Assassin Park Only, Auto Craft Deception Portal
- Challenge Joiner: Auto Join Challenge, Select Reward, Teleport Lobby new Challenge
- Daily Challenge Joiner: Auto Join Daily Challenge (Matchmaking)

### Game
- Manual Modified Features: Modded Placement (Place Anywhere), Infinite Range (Full AOE Unit Only) + Target Type + Set Current Standing Position, Griffin Dupe, Fused Hero Dupe, Fuse Vego-Carrot Anchor (dupes are low priority and unreliable: build last, flagged) [discovery 2026-10-26: features/place-anywhere.md]
- Gameplay: Auto Vote Start
- Auto Skip Wave: Auto Skip Wave, Stop Skip at Wave, Select Stage Type
- Auto Sell: Auto Sell Unit (+ Sell at Wave, Stage Type; skips unsellable), Auto Sell Farm
- Auto Leave: Auto Leave, Leave at Wave
- Abilities: Smart Auto Ability (+ View info), Normal Auto Ability
- Unit Statistics: Show Unit's Max Upgrade Range on Placement, Check Placed Unit Worthiness and Takedowns
- Auto Modifier: Auto Select Modifier (priority list), Reset Modifier Priority, Modifier Cap-Amount (per-card caps, about 40 cards)
- Game Finished: Auto Next, Auto Replay, Auto Return Lobby
- Performance: Delete Map, Boost FPS, Black Screen

### Auto Play
- Auto Play toggle (a stage macro has priority when Play Macro is on)
- Placement Manage: Place Order, Place Wave, Place Limit (per slot 1 to 6; limit 0 = native, -1 = skip slot)
- Position Manage (per game mode, stage, difficulty): Use Current Route, Set Middle Position, Reset Stage Positions
- Slot Position: Select Slot, Placement Target, Position Mode, Slot Position Editor, Set / Reset position, Set Position Coordinates
- Map Config: Place Gap, Hill Height, Distance Threshold, Placement Type, Prefer Position, Mass-Set Placement Type, Reset Position
- Auto Upgrade: Auto Upgrade, Upgrade Limit (per slot; 0 max, -1 after others, -2 never), Upgrade and Place, Focus on Farm, Upgrade Method, Upgrade Order (per slot)
- Advanced Automation: Auto Fuse Vego-Carrot Anchor, Auto Griffin Buff (needs Griffin Ascension + Commander)

### Macro
- Manage: Select Macro, Create Macro (1 to 26 characters), Delete Selected Macro
- Importer/Exporter: Import Macro (JSON, Discord attachment URL, raw URL), Copy Macro json, Send Macro json via Webhook, Check Macro's Unit, Equip Macro's Units, Auto Equip Macro's Units (In-Game)
- Macro: Play Macro, Record Macro
- Play Macro Config: Ignore Macro Timing, No Ignore Sell Timing, Macro Retry Limit (0 never skips)
- Information + assignments: Stage Macro (+ Clear), Select Raid / Infinity Mansion / Portal / Assassin Contract / Challenge Macro (one dropdown per map)

### Webhook
- Setting: Webhook URL, Mention Rares (Discord user id; blank = everyone), Test Webhook
- Notification: Game Finished (done), Sent with Unit Stat, Unit Summoned, Dungeon Chest Opened

### Misc
- Teleport to Lobby if Players Join (off with matchmaking)
- Secure: Walk Around

### Settings (Nousigi: Information, UI Setting, Custom UI Colors, Failsafe, Auto Execute, Script Config)
- UI Control: toggle keybind, mobile toggle button, Custom UI Colors (presets Light, Dracula, Midnight, Nord, Monokai, Solarized, Gruvbox, Ocean, Forest, plus per-role editor)
- Failsafe: Auto Rejoin, Rejoin Ping Freeze
- Auto Execute on Teleport (done in core)
- Script Config: export (minify, JSON type, copy, send via webhook), import
- Own: Debug group (done)

### Own extras (not in Nousigi)
Macro editor with timeline, macro dry-run validation, auto-switch macro after a loss, gems-per-hour stats, goal farming (relics / crafting), per-run logging (done), Erwin director with planner (see features/auto-erwin.md), config profiles.

## Planned from competitors (2026-11-02, see features/competitor-ideas.md)
Infinite Range (built, v1 in the Inf Range tab, see features/inf-range.md), Auto Cards, ability rules with conditions, stat feed / reroll farming, per-feature setup JSON import / export, per-slot upgrade holds. No lag switch.

## Our changes vs Nousigi
- No dupe-based shortcuts by default; they exist as flagged, last-built options.
- Auto Erwin / Wendy / Elfy director replaces the manual ability timing step in macros.
- Run log and status bar overlay (Last / Next action) are extras.
