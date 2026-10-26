# Dungeon Run

Status: built 2026-10-25 (`src/dungeon.lua`), tested live through hoard, shop, shop+chest rooms, one lost match and entering rooms from the match end screen. Shrine, chest-open, final boss, death and `dungeon_start` not seen yet; the code handles them from the game's own client logic and logs the first raw state of each (`dungeon first ...` in the log).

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
- Room pick: if `selected_next.choice_str` is set (a room already entered, e.g. after a lost match) that room is entered again. Otherwise each of the 1 to 3 rooms is scored by its best flag in the user's order, then by the sum of its flags, then lowest number. Logged as `dungeon pick 1: Shop+Chest (depth 4) | 2: plain (depth 4) -> room 1 by your room priority`.
- Lobby: joiner mode "Dungeon Run" (also in the Joiner tab's priority list) (`modes.dungeon` returns `dungeon_enter_room`). Match: `game_finished` handler waits (up to 25 s) for the room's shop/shrine/chest, resolves it, then enters the next room straight from the end screen (3 tries, 20 s apart), then `teleport_back_to_lobby` if Auto Return Lobby is on. `Match` skips its own chain for dungeon matches (`Dungeon.owns_finish`).
- Run presets (Dungeon tab, "Run Preset" box): Balanced (friend's order), Damage - Physical, Damage - Magic, Attack Speed (-SPA), Range, Economy (unit cost), Control (slow enemies), Rewards (chest luck). A preset sets `buy_order` (focus items first, then the friend's order) and the `buy` selection; Rewards also turns on Auto Accept Shrine and sets chest depth 20. Item groups come from `DungeonServiceCore.ITEMS` effects (`stat_mul attack_cooldown` = -SPA, `range`, `_dmg_mul_physical/magic`, `unit_cost`, `luck_increase`, `enemy_speedup`, ...). Room priority and the decline list are not touched by presets. `cfg.buy_order` is saved in hub.json.
- Dungeon Info tab: read-only wiki built live from the game data: How a run works, Rooms, shop items by tier (cost, shop chance, effect) and curses / super curses. Text for "how a run works" is from the game's own tutorial dialog (`Gambler` sells keys; chests can be opened at checkpoints or at the end; opening at the end gives a chance at a secret limited unit).
- Room presets (Dungeon tab, Room Priority box, own "Apply Room Preset" button; separate from the shop Run Preset): Chests & Shrines (default), Power Up (items), Safe, Cursed (hard). Applying sets `cfg.rooms` and the 8 Priority dropdowns; each slot can still be changed by hand.
- A failed action backs off 15 s so the joiner loop does not spam.

## UNVERIFIED
- What `dungeon_start` costs (key? where stored?) and whether it can be called while `_started`.
- The `_dead` state (0 hearts), and the final room (`_finished`, `BOSS_FINAL`) and what it pays.
- Exact shape of `current_shops[1].data` for shop (read it live when a shop is open) and shrine (list of `{_t = "Item", id}`; one curse or several; what Yes grants).
- What curses / shrines do to the reward (game text only says shrines give stronger curses 'at a chance to greatly boost your rewards'; the server computes it).
- Chest-open room (`OPEN_CHEST`, every 5 depths): reward format, one chest per `dungeon_open_chest` call, the rare flag (`true`).
- Whether buying actually works through the module (`dungeon_buy_shop(index)` was only used by hand; the module has not had enough coins yet).

## Open questions
- Which team and macro to use in the dungeon matches (a dungeon-specific macro or the map's stage macro)?

## Files touched
None in `src/` yet. Probe logger: `workspace\ZenoProbe\dungeon_spy.lua` (not committed).
