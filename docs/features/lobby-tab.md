# Lobby tab (roadmap #12)

## Status
Built 2026-10-26 in `src/lobby.lua` (+ a hook in `src/match.lua`). Tested live in the lobby, except where marked UNVERIFIED.
Dropped by the user: Right Click Teleport, Right Click Move, Fake Trait Reroll GUI, Auto Equip Best. Not built yet: Visual Inventory "Highlight obtainable Units", Team (Auto Equip Macro's Units).

## Design
- Options live in `Core.config.lobby` (hub.json); one task per job, lobby only (`every(name, sec, enabled, fn)`, behind `LOBBY`). In a match the tab is built too (same options, editable, saved; a label says the jobs run in the lobby) and the module answers `Lobby.want_lobby()`. The UI build is wrapped in `xpcall` so a UI error cannot take `want_lobby` down. Match unit dropdowns: `get_hatch_setup_data` is tried 5 s, then the already selected units are shown (2026-10-26, user; verified live in a match: 23 options built, tab shows, no error; the unit-list fallback path was not forced).
- **Claimer** (every 60 s): quest = `redeem_quest(uuid)` for quests the game's own `QuestClassesCore.is_quest_complete` says are done (one quest got claimed live); daily mission = `request_claim_dailymission(id)` for `request_current_dailymissions` ids not claimed (checks the mission's `<id>__quest` quest first); level = `claim_player_level_rewards(level)` for unclaimed `PlayerLevelRewards` entries up to the level (`LevelServiceCore.calculate_level`); battlepass = `claim_battlepass_rewards()`. Nothing was claimable for mission / level / battlepass at test time, so those calls are UNVERIFIED beyond "no error".
- **Gold shop** (every 30 s): buys `min(stock - gold_shop_data.bought_items[id], gold / cost)` of each checked item with `buy_gold_shop_item(id, "<n>")`. The client's `shop_items_for_sale[id].stock` never drops; `bought_items` is the counter the game's UI uses. The dropdown lists the current rotation plus every id seen before (`cfg.shop.known`).
- **Stars**: items with `item_group == "Stars"` (37) opened with `use_item(id)` (verified, StarFruitCapsule). Payload of the reward event: `show_unit_and_item_rewards({ {item_id, amount} }, {unit uuids}, ...)`.
- **Summoners** (every 20 s; one pull loop per banner): `buy_from_banner(bannerId, "gems" | "gems10")`. Special = `EventClover`, Legacy = `Legacy`, Event = the selected banner (`April2025`, `SakamotoEvent`: `active` and `_does_not_rotate`). `"gems"` is the option name for every banner, whatever the currency (verified: Special pays gems, Legacy pays Legacy Gems, April2025 pays AprilCoins; SakamotoEvent's item cost is UNVERIFIED).
  - Featured units now: `get_hatch_setup_data()` returns `(rateup_units per banner, legacy pool by rarity, special pool by rarity)`. A target pull only runs while a selected unit is featured; the rotation key (sorted featured ids) is stored in `cfg.summon.done[banner]` once handled, so a rotation is summoned once (also when it stopped at the gem reserve).
  - Results: server event `unit_added(unit)` once per unit (`unit_id`, `uuid`, `shiny`, `traits`).
  - Keep Gems slider (default 5000) is an extra: auto summon never goes below it. Legacy: `exchange_legacy_gems(n)` converts gems 1:1 into Legacy Gems when they run low (slider, 0 = off).
- **Auto sell (summon)**: `sell_units({uuids})` (verified, returns true, unit gone, gold up). Rarities Rare / Epic / Legendary only. Sells a unit only if it is a banner result, its id is in the banners' obtainable pools, it is in the collection, not `_locked`, not shiny, has no traits and is not a selected target. After a sale the log line says how many are still owned (`lobby sell summoned N ret .. still owned M`). `autosell_hatched_units` did nothing when called by hand (the server checks the game's own `autosell_*` settings), so it is not used.
- **Quiet mode / popups**: the game's connections to `show_hatch_effect` (star + unit reveal, `SummonFX.open_star_new`), `show_item_hatch_effect` (star items) and `show_unit_and_item_rewards` (UnitInfo popup) are disabled with `getconnections`. Held by the auto loops and by the Hide Summon Animation toggle (default on, also hides manual summons); counted so they can overlap, restored on unload. Verified: after a pull with it on, no star or popup on screen, the pull still counts. `units_hatched_through_banner` (the game's own auto sell) is left alone. One Obsidian notification per pull: rarity counts, names of everything above Epic, units sold. Without `getconnections` the animation plays normally.
- **Speed**: the server accepts a summon only 3.35 s after the last accepted one (measured with a 0.5 s spam: accepted at 0.4, 3.7, 7.1 s), single or 10-pull, with or without the game's `quick_summon` setting. So loops use 10-pulls and send the next call right at the cooldown, retrying every 0.4 s. A refused call spends nothing but shows the red label "Slow down, summoning too fast!"; that one message is filtered by wrapping `GUIService.message_ui.show_message` (restored on unload).
- **Teleport Lobby new Banner**: `Match.finish_chain` asks `Hub.Lobby.want_lobby()`; true when a selected Special / Legacy unit is featured and not handled yet, then the chain is just `teleport_back_to_lobby`. UNVERIFIED in a match (needs `get_hatch_setup_data` to work in the match place; errors are swallowed and mean "no").
- **Redeem all Codes**: scrapes strong-tagged uppercase words from the videogameschronicle.com guide (page from Jan 2025, 4 codes, all dead: `redeem_code` returned nothing), each tried once (`cfg.codes.tried`). Misc: Max Camera Zoom Distance (applied every 5 s once changed), Open GUI = toggles any of the game's 42 `GUIService.*_ui` windows.

## Verified facts (2026-10-26)
- Single pull of Special costs 40 gems, a 10-pull 340 (the data says 50 per pull); Legacy single 40 Legacy Gems; April2025 single 150 AprilCoins.
- Quest ids, unit uuids include the braces.
- Profile `gem_amount` / `gold_amount` are stale; read `LocalPlayer._stats.gem_amount` / `gold_amount` / `_resource<Id>` (live).
- `LocalPlayer._settings` has the game's own `autosell_rare/epic/legendary/...` and `quick_summon` booleans; `toggle_setting(id, bool)` sets them (not used, except tested and restored).

## UNVERIFIED
Mission / level milestone / battlepass claim with something claimable; SakamotoEvent summon; Event loop end to end (only a manual pull); Teleport Lobby new Banner in a match; `getconnections` on other executors; auto sell of Epic / Legendary results (only Rare and Epic seen sold).

## Open questions
- Highlight obtainable Units (marks limited / unavailable banner units in the inventory UI): needs the inventory frame layout (frames named by uuid, with `LockIcon` / `BlackedOut`).
- Team: Auto Equip Macro's Units (`equip_unit("{uuid}", "slot")` verified earlier).

## Files touched
`src/lobby.lua`, `src/match.lua` (finish_chain hook), `loader.lua` (loads lobby).
