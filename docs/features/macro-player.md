# Macro player + recorder + status bar (roadmap #5 and #6)

## Status
Paused 2026-10-23 (user is studying Nousigi; tab layout may change to match it). Player verified live once (won Namek Act 1 from a hand reload at wave 3). After-teleport start and the recorder are untested since the last fixes.

## Goal
Play Nousigi-format macros: place / upgrade / sell / target / ability / wave skip, gated by wave time and money, with retries and skip; one macro per map; draggable status overlay. Record the player's own clicks into the same format.

## Design
- `src/macro.lua`, loaded after `match`. Options in `Core.config.macro` (hub.json): `play`, `retries` (0 = never skip), `infinite`, `overlay`, `overlay_pos`, `maps[levelId] = macroName`.
- Macros: `Macro\AnimeAdventures\<name>.json`. Steps sorted by numeric key; `Time` = `"<wave> <s>"`, `Pos` = 12-number CFrame (same as `tostring(CFrame)`).
- Macro per map: keyed by `LevelData.id` (e.g. `namek_level_1` = mode + map + act). Picked in the Macro tab inside a match; remembered, so the next match on that level plays it without input.
- Wave clock: seconds since `_wave_num` last changed (if the hub loads mid-wave, from load). A step runs once `wave > w` or `wave == w and elapsed >= s`.
- `Unit` = `Units[unit_id].name` (display name, e.g. `Commander`), mapped to a hotbar uuid from `GUIService.session.collection.collection_profile_data`.
- Placed unit for upgrade/sell/target/ability: our unit nearest the step's `Pos` in XZ, within 3 studs (model pivot sits ~1.3 above the spawn CFrame).
- Money: waits until `resource >= cost * player_cost_scale` (spawn `def.cost`, upgrade `def.upgrade[n+1].cost`); waiting does not use retries. A failed call retries every 1 s; after `retries` failures the step is skipped and logged (`macro skip`). Max-level upgrade and `unsellable` sell skip at once.
- Extensions: `sell_unit`, `set_target` + `Priority`, `use_ability`.
- Recorder: Create (name → empty `{}` file), pick "Record into", toggle Record. A non-empty file needs a second toggle within 10 s. Hooks `__namecall` InvokeServer for `spawn_unit`, `upgrade_unit_ingame`, `sell_unit_ingame`, `change_priority`, `use_active_attack`, `vote_wave_skip` with `not checkcaller()`, so only the game's own calls (the player's clicks) are recorded, not the hub's. Each action is confirmed (unit appears, upgrade +1, unit leaves `_UNITS`, priority set) before it is written; the file is saved after every step and on stop / `game_finished`. Upgrade/sell Pos reuses the recorded spawn Pos string.
- Stops on `game_finished`, Play off, unload. Overlay: ScreenGui in `gethui()`, Last / Next / Waiting.

## Verified facts
- `spawn_unit` returns `true` on success, `nil` on a bad spot (`show_message "Cannot place unit here!"`).
- `_wave_time` counts down (58 → 56 in 2 s): not the elapsed time Nousigi records.
- `Units.bulma.unsellable = true`; Erwin `upgrade[1].cost = 1000`.
- Namek Act 1 Erwin spots: `(-2865, 91.72, -735)`, `(-2862, 91.72, -740)`. Carrot (Ultra) refused at three nearby spots.
- Test macro (two Erwins, maxed, target strongest) won Namek Act 1 (15 waves); overlay showed "money 1125 / 2000" while waiting.
- Right after a teleport, things are not ready when the hub loads: `require(Loader)` / `load_data` can fail with "Cannot require a non-RobloxScript module from a RobloxScript", `GUIService.session` is nil, `Loader.LevelData` is nil. `Game.loader`, `Game.data`, the hotbar read and the level read now retry up to 30 s.
- A plain Lua `__namecall` hook installed at match load broke the game's own startup (`get_player_session` returned the RemoteFunction; match stuck at wave 0). Now a `newcclosure`, installed once per server on the first Record.

## UNVERIFIED
- Playback starting by itself after a teleport (fixes above not yet seen working).
- Recorder end to end: does the game's click path go through `__namecall` InvokeServer? (If not, nothing records.)
- Nousigi's wave numbering and clock; whether its `Pos` is the CFrame sent to `spawn_unit`.

## Open questions
- Tab and option names may change to match Nousigi (see roadmap rewrite from the Nousigi study).
- Skip ability steps when Auto Erwin is on (shortcut comment in `use_ability`).
- Decisions to add to decisions.md when resumed: macro keyed by level id; recorder records only `not checkcaller()` calls; hook is lazy cclosure.

## Files touched
`src/macro.lua`, `src/game.lua` (retries), `loader.lua`. Test macro (not committed): `workspace\Zeno Hub\Macro\AnimeAdventures\namek_act1_test.json`.
