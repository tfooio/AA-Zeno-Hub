# Dungeon Run

Status: built 2026-10-25 (`src/dungeon.lua`), verified live through a full 20-depth run (hoard, shop, chest, final boss, chest opening, Finish, auto restart). Shrine and death not seen yet; the code handles them from the game's own client logic and logs the first raw state of each (`dungeon first ...` in the log).

## Goal
Dungeon Run automation (Nousigi "Dungeon Run Joiner" options): Auto Join Dungeon Run, Auto Start Dungeon, room pick priority, Auto Buy Dungeon Shop (item priority), Auto Accept Shrine / decline shrine curse, Open All Chest after Depth. Roadmap #13 (Dungeon Run part).

## Design
Rebuilt from the game's own client code and remotes. The friend's script (MoonSec V3, 349 KB, unreadable, not run) is used only as a spec of options and defaults. Its config is stored below as our default settings.

## Verified (read from decompiled client code + live data, lobby)
- No pad or NPC: the dungeon is driven only by the `DungeonUI` through remotes. Open it with the lobby `Dungeon` button, or by using the `dungeon_key` item (item name "Dungeon Run Key", `Items_Shibuya`). In a match it opens from the end screen ("Open Dungeon" replaces Replay).
- The 8 client to server remotes (RemoteFunctions in `endpoints.client_to_server`, all confirmed to exist):
  | Remote | Args | Where / when |
  |---|---|---|
  | `dungeon_start` | none | Start screen (`_started` false) |
  | `dungeon_enter_room` | `choice_str` = `"1"`, `"2"` or `"3"` | Room select; enters the room (a match) |
  | `dungeon_buy_shop` | shop index `i` (key of `current_shops[1].data`) | Shop room |
  | `dungeon_continue_shop` | none | Leaves a Shop, Chest or Shrine room (also the shrine "No" button and the last-room "Finish") |
  | `dungeon_open_chest` | none = normal chest, `true` = rare chest | Chest room (`OPEN_CHEST`), one call per chest |
  | `dungeon_shrine_accept` | none | Shrine room "Yes" |
  | `dungeon_continue_death` | none | Death screen (`_dead`) |
  | `dungeon_quit` | none | Quit button (lobby only); all rewards lost |
  Server to client: `dungeon_changed(dungeon_data)`, `dungeon_selected_changed(selected_next)`.
- State: `GUIService.session.profile_data.dungeon_data` (load GUIService with `Loader.load_client_service`). Keys: `_started`, `_items` (list of `{id}`), `_resources{money, treasure, treasure_gold}`, `selected_next{choice_str, lives}` (lives out of 5), `next` (see below), `current_shops` (list; first entry is the room to resolve: `{_t = type, data = ...}`), `_dead{depth_reached}`, `_finished` (last room reached).
- Room tree: `next["1".."3"]` = the three current choices, each `{_d = depth, _t = {[TYPE] = true | {id=curseItemId}}, _r, _l = LevelData}`; `next.next1..3["1".."3"]` = preview of the choices after each. `_l` has `map`, `_lobby_difficulty_scale`, `_strong_against`, `_weak_against`, `_dungeon.depth`. The UI hides the Enter button for choices that are not `selected_next.choice_str` once one is selected.
- Constants (`DungeonServiceCore`): `NUM_ROOMS = 20`, `OPEN_CHEST_ROOMS_INTERVAL = 5` (chest rooms at depths 5, 10, 15). Room `TYPES`: `"0"` CURSE (room carries a curse item), `"1"` SHOP, `"2"` MONEY (Hoard), `"3"` TREASURE_GOLD (rare chest), `"4"` TREASURE (chest), `"5"` BOSS_FINAL, `"6"` OPEN_CHEST, `"7"` SHRINE. Functions: `sum_item_values(dungeon_data, key)`, `has_item_value`, `calculate_luck_multiplier(dungeon_data)`.
- Shop price = `item.cost * (1 + sum_item_values(data, "shop_prices"))`, rounded up (so a taken `_curse_shop` raises prices 10%). Item cost by tier: t1 200, t2 300, t3 500, legendary 1000, curses 500.
- In a dungeon match the start money is 2500 (`calculate_initial_resource`). Item effects are wave modifiers (damage, range, cooldown, cost, luck, ...).
- `LevelData._dungeon` marks the match. The end screen's Replay is replaced by "Open Dungeon"; there is no vote replay.
- Current account state (read only): `_started = true`, depth 1 (three Hoard rooms), `selected_next = {lives = 5, choice_str = "1"}`, no items, resources 0. Dungeon Run Key count not found by name in `pd.inventory` (UNVERIFIED how keys are stored).

## Item and curse ids (all 47 in `DungeonServiceCore.ITEMS`): friend's ids match 100%
- 16 curses (cost 500). Normal curse: explode (+12 explosive deaths range), fly (+20% flying), health (+80% enemy HP), money (-10% hoard drops), regen (+1%), shield (+3), shop (+10% prices), speed (+25%). Super curse: armored (+100% armored chance), burst (+100% burst chance), chaos (all curses random), explode (+24), health (+200% HP), regen (+3%), speed (+50%), `_curse_random` (hidden). Curse items have `curse_chance` / `curse_super_chance`.
- 31 shop items: t1 (200) `chest_mock_item`, `cloak`, `sword1`, `bow1`; t2 (300) `belt`, `sword2`, `bow2`, `hook`, `icebane`, `mage_coat`, `scythe`, `axe`, `gold_branch`; t3 (500) `boots`, `bow3`, `fire_axe`, `frost_axe`, `gold_shroom`, `hook2`, `sword3`, `tome`; legendary (1000) `axe_legendary`, `bow_legendary`, `celestial_blade`, `deathcap`, `genie_lamp`, `gold_mask`, `hammer_legendary`, `moon_fragment`, `philospher_stone`, `stormbringer`. Full names and effects: read `DungeonServiceCore.ITEMS` live.
- The friend's lists cover all of them: shrine Accept (9) + Deny (7) = the 16 curses; Shop Buy Priority (29) + Ignored (2) = the 31 shop items.

## Default settings (from the friend's config)
- Room pick priority: OUR default (user, 2026-10-25), best first: Open Chest, Rare Chest, Chest, Shrine, Shop, Hoard, Final Boss, Curse. (The friend's was bossfinal, chestopen, treasure_gold, shop, shrine, treasure, money, Curse.) These are the `TYPES` names; a room with several flags is scored by its best flag (UNVERIFIED how the friend breaks ties).
- Shrine Accept: _curse_explode, _curse_shop, _curse_money, _curse_shield, _curse_health, _curse_super_armored, _curse_super_chaos, _curse_super_explode, _curse_super_speed. Deny: _curse_super_health, _curse_speed, _curse_super_burst, _curse_regen, _curse_super_regen, _curse_random, _curse_fly.
- Shop Buy Priority (best first): gold_branch, gold_mask, gold_shroom, genie_lamp, tome, belt, mage_coat, hook, hook2, icebane, hammer_legendary, moon_fragment, philospher_stone, scythe, stormbringer, sword1, sword2, sword3, boots, bow3, bow_legendary, celestial_blade, chest_mock_item, cloak, bow1, bow2, deathcap, fire_axe, frost_axe. Ignored: axe, axe_legendary.

## Verified live (user's manual run, 2026-10-25, own logger `workspace\ZenoProbe\dungeon_spy.txt`)
- `dungeon_enter_room("1")` -> `true`, teleports straight into the room's match. Dungeon matches have their own PlaceIds (depth 1: 14918509670, depth 2 Magnolia: 8349889591); `LevelData._dungeon = {choice_str, depth, items}` (`items` = dungeon items held).
- Hoard room (`_t = {2 = true}`): `_resources.money` +362 after the match. Shop+chest room (`_t = {1 = true, 4 = true}`): the chest is only `_resources.treasure` +1 (opened later in a chest-open room); the shop opens after the match.
- After the match ends the server fills `dungeon_data.current_shops` (shop). Calls seen: `dungeon_buy_shop(1)`, `(3)`, `(2)` (numeric index, one call per item), each `-> true`; then `dungeon_continue_shop()` -> `true`, which clears `current_shops` and `selected_next` and loads the next depth's choices into `next`.
- `dungeon_buy_shop` returns `true` even when the buy did not happen: three buys only added `sword1` to `_items` (200 coins), so check `_items` / money afterwards. Why the other two failed is UNVERIFIED (money or already owned).
- The number of choices per depth varies (depth 3 had only one room, a shop). `next` is rebuilt every depth.
- Dungeon rooms are random raid-boss levels: `_l` has `_gamemode = "raid"`, `name = "Dungeon Room (Depth N)"`, a `boss`, and a `map`. Maps seen in one run's previews: berserk, entertainment_district, mha_city, jjk, marineford, sao, plus the earlier magnolia and others (different PlaceId per map). The pool looks large (one preview of 8 rooms showed 6 different maps), so a macro per map is impractical; no Dungeon Run section exists in `macro.lua` (Game.stage returns "Dungeon Run" and SECTIONS has no such mode), so no stage macro is selected in dungeon matches. Placement in dungeon matches needs Auto Play (roadmap #11) or a single generic macro.
- After the match, auto return to lobby (`teleport_back_to_lobby`) works and the dungeon state survives; the next room can be entered from the lobby UI.
- Match behaviour: the user's own macro / hub ran the match normally (`vote_start`, `spawn_unit`, `upgrade_unit_ingame`, `vote_wave_skip`, `sell_unit_ingame`); nothing dungeon-specific was needed in the match.
- Hearts: `selected_next.lives` 5/5 after two cleared rooms. A LOST match costs one heart (5 -> 4) and `selected_next` stays set: the same room must be entered again (the room's `Enter` is locked to `choice_str`). A win clears `selected_next`.
- `dungeon_enter_room` works from the match end screen (no lobby trip needed): straight into the next match.
- Shop room after a win: `current_shops[1] = {_t = "1", data = {1={id="hook"}, 2={id="frost_axe"}, 3={id="sword2"}}}` (array of 3 offers). `dungeon_continue_shop` returns nothing but the profile changes.
- Choice count by depth seen: 1 (depth 1: 3 hoard rooms), 3 (depth 2), 1 (depth 3: shop), 2 (depth 4: shop+chest, plain).

## Built (src/dungeon.lua, loaded by loader before joiner)
- Config `Core.config.joiner.dungeon` (hub.json): `enable, start, shrine, chest_depth (default 20, 0 = off), rooms (8 type ids, best first), buy (item id set), decline (curse id set)`. Defaults: room order is the user's (chests and shrines first); buy and decline lists are the friend's. UI: its own **Dungeon** tab (after Joiner): Dungeon Run (Auto Join Dungeon Run, Auto Start Dungeon, Open All Chest after Depth, "Last pick" label), Room Priority 1..8, Shrine (Auto Accept Shrine, Decline Shrine Curse), Shop (Auto Buy Dungeon Shop).
- `Dungeon.next_room()` resolves what the server waits on, in order: death -> `dungeon_continue_death`; a pending room (`current_shops[1]`): shop (buy the best affordable wanted item by the friend's order, one try per item id, check items/money changed, then `dungeon_continue_shop`), shrine (accept only if Auto Accept Shrine and no offered curse is declined, else `dungeon_continue_shop`), chest-open (open all rare then normal chests when depth >= chest_depth, then `dungeon_continue_shop`); not started -> `dungeon_start` only with Auto Start; else pick the room.
- Room pick: if `selected_next.choice_str` is set (a room already entered, e.g. after a lost match) that room is entered again. Otherwise each of the 1 to 3 rooms is scored by its best flag in the user's order, then by how many things it offers (curse not counted; so Chest+Shop+Hoard beats a lone Chest, fixed 2026-10-27, the old tie-break summed flag ranks and preferred the lone Chest), then the lower sum of flag ranks, then lowest number. Logged as `dungeon pick 1: Shop+Chest (depth 4) | 2: plain (depth 4) -> room 1 by your room priority`.
- Lobby: joiner mode "Dungeon Run" (also in the Joiner tab's priority list) (`modes.dungeon` returns `dungeon_enter_room`). Match: `game_finished` handler waits (up to 25 s) for the room's shop/shrine/chest, resolves it, then enters the next room straight from the end screen (3 tries, 20 s apart), then `teleport_back_to_lobby` if Auto Return Lobby is on. `Match` skips its own chain for dungeon matches (`Dungeon.owns_finish`).
- Run presets (Dungeon tab, "Run Preset" box): Balanced (friend's order), Damage - Physical, Damage - Magic, Attack Speed (-SPA), Range, Economy (unit cost), Control (slow enemies), Rewards (chest luck). A preset sets `buy_order` (focus items first, then the friend's order) and the `buy` selection; Rewards also turns on Auto Accept Shrine and sets chest depth 20. Item groups come from `DungeonServiceCore.ITEMS` effects (`stat_mul attack_cooldown` = -SPA, `range`, `_dmg_mul_physical/magic`, `unit_cost`, `luck_increase`, `enemy_speedup`, ...). Room priority and the decline list are not touched by presets. `cfg.buy_order` is saved in hub.json.
- Dungeon Info tab: read-only wiki built live from the game data: How a run works, Rooms, shop items by tier (cost, shop chance, effect) and curses / super curses. Text for "how a run works" is from the game's own tutorial dialog (`Gambler` sells keys; chests can be opened at checkpoints or at the end; opening at the end gives a chance at a secret limited unit).
- Room presets (Dungeon tab, Room Priority box, own "Apply Room Preset" button; separate from the shop Run Preset): Chests & Shrines (default), Power Up (items), Safe, Cursed (hard). Applying sets `cfg.rooms` and the 8 Priority dropdowns; each slot can still be changed by hand.
- A failed action backs off 15 s so the joiner loop does not spam.

## Verified live, full run to the end (2026-10-26, Auto Play session's account)
- Depth 20 (Final Boss + Open Chest): after the win the module opened all 12 stored chests (rare first), saw "Dungeon Complete!", sent Finish (`dungeon_continue_shop`), then went to the lobby with no chest left closed. The next run started by itself 0 s later from the lobby joiner (Auto Start Dungeon): `dungeon_start` uses one Dungeon Run Key (key count -1) and enters depth 1.
- A shop bought the Philosopher's Stone through the module (`dungeon_buy_shop`), which converted all 12 stored chests to rare ones. So module buys work.
- Rewards seen in the lobby diff of one full run: `star_remnant_limited` +30, gems +5850, `reroll_stat_all` +9, `reroll_stat_specific` +3, one key used. A reward is lost when its inventory cap is full ("Capacity for Cursed Token is full! (20/20)"): spend capped items.
- A lost match at depth 18 cost a heart (5 -> 4), and the retry was won; lives return to 5 after a finished run's restart.

## UNVERIFIED
- The `_dead` state (0 hearts) and what a death screen looks like.
- Shrine room data shape (list of `{_t = "Item", id}`; one curse or several; what Yes grants) and what curses / shrines do to the reward (game text only says shrines give stronger curses 'at a chance to greatly boost your rewards').
- Whether `dungeon_start` can be called while `_started`.
- Curse items in `ITEMS` carry only negatives (enemy buffs; `_curse_money` -10% Hoard drops). User (2026-10-27, from memory): a shrine is a trade, a reward for a curse. Room pick therefore does not count a Curse flag as a thing; user is fine with that.

## Open questions
- Which team and macro to use in the dungeon matches (a dungeon-specific macro or the map's stage macro)?

## Files touched
None in `src/` yet. Probe logger: `workspace\ZenoProbe\dungeon_spy.lua` (not committed).

## Chests at the last room (2026-10-25, user request)
- The game's own Finish prompt (`_finished` true, "You are at the last Room of the Dungeon! Make sure you open all your Chests before leaving") means unopened chests are lost when the run ends. `chests()` now treats `_finished` as "open everything" whatever Open All Chest after Depth says (0 = off only applies to the earlier chest rooms), retries failed opens (4 in a row) and does not send `dungeon_continue_shop` (Finish) while any chest is left. The `game_finished` handler also keeps calling `next_room()` for up to about 5 minutes while `_finished` and chests are left before it goes back to the lobby, and notifies if some could not be opened. VERIFIED live 2026-10-26 (see below); the earlier chest-open rooms (depth 5/10/15) still follow the depth setting.

## Overnight run 2026-10-25/26 (user, GamingBros_YT, Auto Start Dungeon on)
- Result from the log: one full run, depths 1 to 20, 15 wins in a row (about 8 min each, 0 refused placements, Smart upgrades 48 to 56 per match). Last room: `dungeon chest room depth 20 last true open true chest 7 rare 3`, then 3 rare + 7 normal `dungeon_open_chest` calls (each answers `nil`, but every one changed the profile, so all 10 were consumed) and `dungeon_continue_shop` (Finish) at 01:37:24.
- Then nothing for 7.5 h: the hub sat in the finished match (Auto Return Lobby is off), and when the lobby loaded the Dungeon Run joiner threw `dungeon.lua:83 invalid value (nil) at index 1 in table for 'concat'` every 3 s: `sig()` joined `_resources` fields that are nil once the run is over (`dungeon_data = {}`), so `dungeon_start` for the next run was never sent. Fixed: `sig()` stringifies the fields; a finished run (`_started` false, not dead) now goes back to the lobby on its own.
- What the 10 chests gave is UNKNOWN: the calls return nothing and no reward event was logged. `chests()` now logs every server event while chests open (`dungeon chest event ...`), the `dungeon_key` count before and after, and waits 2 s before Finish. The user saw no new rewards and `dungeon_key = 10` in the inventory afterwards (before: unknown; if each chest costs a key, 20 before).

## Chests: rule, logger, webhook (2026-10-26, user)
- Rule (user): chests are only opened after beating the last room (`_finished`), because the luck multiplier is highest then; chest rooms on the way only keep them. The depth slider is gone: toggle `Open All Chests at the End` (`chest_end`, default on; off = never open).
- Logger: `Data/dungeon_chests.log`, JSON lines. `kind=opened` right after Finish (depth, normal/rare counts, luck, items held, `dungeon_key` before/after, every server event seen while opening) and `kind=rewards` in the next lobby visit (inventory diff against the snapshot `Data/dungeon_inv.json` taken at the previous lobby visit: items, units, gems, gold). `Core.config.joiner.dungeon.pending_chests` carries the marker between the two.
- Webhook: Webhook tab > Notification > `Dungeon Chest Opened` (default on) sends both records as embeds (`dungeon_chests` event).
- The inventory has `star_remnant_limited` (the likely "remnants"): 2 at the 2026-10-26 09:18 snapshot, so the next run's diff shows what the chests gave. Verified live 2026-10-26: that run gave `star_remnant_limited` +30 (and gems, rerolls).

## Room priority without Open Chest / Final Boss (2026-10-26)
- Logged picks show that every room offered at depth 5, 10 and 15 carries the Open Chest flag (e.g. `Shop+Curse+Rare Chest+Open Chest | Chest+Open Chest | Curse+Rare Chest+Open Chest (depth 5)`) and depth 20 offers only `Final Boss+Open Chest`: both flags describe the depth, not a choice, so ranking them did nothing. The default order and the four room presets now hold only the six real choices (Rare Chest, Chest, Shrine, Shop, Hoard, Curse), the priority box has six slots, and a saved order on an account is cleaned of "6"/"5" once at load (the rest keeps its order).

## Last room, unattended (2026-10-26, user left the PC)
- Last room = `_finished` or depth >= `NUM_ROOMS` (20). After its win the handler calls `next_room(true)` (noStart): `chests()` opens every chest (rare first), waits 2 s, sends Finish, and `next_room` then returns "run finished" instead of calling `dungeon_start` from inside the match (without noStart the fixed `sig()` would have started the next run from the match). Then a guard loop keeps calling `next_room(true)` every 5 s while `_finished` and chests are left ("no data" is never read as "no chests"; 5 minutes of failing = `kind=stuck` record, webhook alert, notification); only then `teleport_back_to_lobby` (Auto Return Lobby on or the run is over). The lobby joiner starts the next run (`dungeon_start`, Auto Start Dungeon on). A `dungeon state heartbeat ...` line goes to the log every 60 s (lives, money, stored chests, finished). Verified live 2026-10-26.

## Verified live 2026-10-26: the last room and the chests
- Run 2 reached depth 20 at 12:22 (one depth-18 loss, lives 5 to 4, won on the retry after the upgrade-stall fix, see decisions.md). Depth 19's shop bought `philospher_stone`: all 12 stored chests became rare (0 normal, 12 rare). Boss won 12:32:07; 12:32:10 `last room finished, chests 12 stored`; 12 `dungeon_open_chest true` calls (each answers nil; each fires a `show_unit_and_item_rewards` event); 12:32:30 `Dungeon Complete!` and Finish; 12:32:33 `nothing to enter: run finished`, `back to lobby`; lobby loaded 12:32:37; `dungeon_start -> true` 12:32:47 and depth 1 entered: the loop is closed. Lobby report: `dungeon_key -1, reroll_stat_all +9, reroll_stat_specific +3, star_remnant_limited +30, gems +5850`.
- Chest rewards come as `show_unit_and_item_rewards(items, units, ..., {new_resources})`; one chest gave 450 gems (twice), 3 reroll_stat_all, 5 star_remnant_limited ... The event `show_message("Capacity for Cursed Token is full! (20/20)", "Error")` appeared once: a reward was lost to a full inventory cap (spend Cursed Tokens). `Game.profile()` is nil in a match, so the key count before/after in the match log is `nil`; the lobby diff shows the key used (-1 per run). The chest record now carries `rewards` and `messages` built from those events (the first 80 raw events were mostly fight noise).

## Stall 2026-10-26 15:26 (run 3, depth 2 to 3): hub lost after a match-to-match teleport
- Run 2 completed cleanly (chests opened, lobby, `dungeon_start`). Run 3 entered depth 2 at 15:26:23 (`dungeon enter 1 from match`); the Roblox log shows the teleport at 15:26:25 (place 14229839966 to 14229839966, same universe). The hub never came back in the new server: no log line after 15:26:23, no heartbeat, and the next room was lost at wave 8 with nobody placing units (Defeat screen waiting on "Next" at 15:42). Roblox PID 25252 stayed up and Potassium still showed "Attached", but `roblox-executor` listed no client and `potassium execute_script` dispatches wrote nothing (ping files never appeared): the client's script runner was dead, so neither `queue_on_teleport` nor the autoexec fired. Same family as the earlier "executor detaches after a teleport" incidents.
- Nothing was at risk: 0 chests were stored (`chest 0 rare 0`), keys 8, remnants 54 at the last lobby diff. A depth-2 loss only costs a life and a retry.
- UNVERIFIED how often it happens (3 of 3 overnight/day runs survived the lobby-to-match hops; this one was match-to-match, the first inside a run after Vegito's fusion wave). Cannot be fixed from inside the hub (no hub = no code running). Options: (a) press Run on `loader.lua` in Potassium, or re-execute the autoexec after any stall; (b) an external watcher (PowerShell) that notices the log going quiet for N minutes and alerts; (c) have the hub use `teleport_back_to_lobby` instead of match-to-match hops only if it proves to be the trigger.

## Shop: "Magic + Big Items (only)" (2026-10-26, user)
- New run preset with `only = true` (`apply_preset` buys exactly its focus list, no friend's-order fill): philospher_stone, deathcap, celestial_blade, stormbringer, tome, mage_coat, genie_lamp, moon_fragment, gold_mask, bow_legendary. Small items and physical-only items are never bought. Set in GamingBros_YT's `hub.json` (buy, buy_order, preset); not committed.
- `shop()` saves coins when an unaffordable, not-yet-owned philospher_stone is on offer (buys nothing cheaper that visit; coins carry to the next shop). UNVERIFIED live (executor was down): that money carries over between shops, and the exact % of tome/mage_coat (the choice of "big" items rests on the preset notes, not a live ITEMS read).

- Update (user): the preset dropdown now lives inside the Shop box as "Shop Preset" / "Apply Shop Preset"; every shop preset changes only the buy list and order. The Rewards preset no longer turns on Auto Accept Shrine (use that toggle). UNVERIFIED in game (executor down): UI render.
