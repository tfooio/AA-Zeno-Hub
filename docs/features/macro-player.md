# Macro player + recorder + status bar (roadmap #5 and #6)

## Status
Paused 2026-10-23 (user is studying Nousigi; tab layout may change to match it). Player verified live once (won Namek Act 1 from a hand reload at wave 3). After-teleport start and the recorder are untested since the last fixes.

## Goal
Play Nousigi-format macros: place / upgrade / sell / target / ability / wave skip, gated by wave time and money, with retries and skip; one macro per map; draggable status overlay. Record the player's own clicks into the same format.

## Design
- `src/macro.lua`, loaded after `match`. Options in `Core.config.macro` (hub.json): `play`, `retries` (0 = never skip), `overlay`, `overlay_pos`, `maps[levelId] = macroName`.
- Macros: `Macro\AnimeAdventures\<name>.json`. Steps sorted by numeric key; `Time` = `"<wave> <s>"`, `Pos` = 12-number CFrame (same as `tostring(CFrame)`).
- Macro per map: keyed by `LevelData.id` (e.g. `namek_level_1` = mode + map + act). Picked in the Macro tab inside a match; remembered, so the next match on that level plays it without input.
- Wave clock: seconds since `_wave_num` last changed (if the hub loads mid-wave, from load). A step runs once `wave > w` or `wave == w and elapsed >= s`.
- `Unit` = `Units[unit_id].name` (display name, e.g. `Commander`), mapped to a hotbar uuid from `GUIService.session.collection.collection_profile_data`.
- Placed unit for upgrade/sell/target/ability: our unit nearest the step's `Pos` in XZ, within 3 studs (model pivot sits ~1.3 above the spawn CFrame).
- Money: waits until `resource >= cost * player_cost_scale` (spawn `def.cost`, upgrade `def.upgrade[n+1].cost`); waiting does not use retries. A failed call retries every 1 s; after `retries` failures the step is skipped and logged (`macro skip`). Max-level upgrade and `unsellable` sell skip at once.
- Extensions: `sell_unit`, `set_target` + `Priority`, `use_ability`.
- Macro tab sections (Nousigi names): Manage (Select Macro, Create Macro = type + Enter, 1 to 26 chars, Delete Selected Macro = double click, Refresh list), Macro (Play Macro, Record Macro), Play Macro Config (Macro Retry Limit, Show status bar), Select Stage Macro (Stage Macro for the current level id, Clear Stage Macro).
- Recorder: records into Select Macro, toggle Record Macro. A non-empty file needs a second toggle within 10 s. Hooks `__namecall` InvokeServer for `spawn_unit`, `upgrade_unit_ingame`, `sell_unit_ingame`, `change_priority`, `use_active_attack`, `vote_wave_skip` with `not checkcaller()`, so only the game's own calls (the player's clicks) are recorded, not the hub's. Each action is confirmed (unit appears, upgrade +1, unit leaves `_UNITS`, priority set) before it is written; the file is saved after every step and on stop / `game_finished`. Upgrade/sell Pos reuses the recorded spawn Pos string.
- Stops on `game_finished`, Play off, unload. Overlay: ScreenGui in `gethui()`, Last / Next / Waiting.

## Verified facts
- `spawn_unit` returns `true` on success, `nil` on a bad spot (`show_message "Cannot place unit here!"`).
- `_wave_time` counts down (58 → 56 in 2 s): not the elapsed time Nousigi records.
- `Units.bulma.unsellable = true`; Erwin `upgrade[1].cost = 1000`.
- Namek Act 1 Erwin spots: `(-2865, 91.72, -735)`, `(-2862, 91.72, -740)`. Carrot (Ultra) refused at three nearby spots.
- Test macro (two Erwins, maxed, target strongest) won Namek Act 1 (15 waves); overlay showed "money 1125 / 2000" while waiting.
- Right after a teleport, things are not ready when the hub loads: `require(Loader)` / `load_data` can fail with "Cannot require a non-RobloxScript module from a RobloxScript", `GUIService.session` is nil, `Loader.LevelData` is nil. `Game.loader`, `Game.data`, the hotbar read and the level read now retry up to 30 s.
- A plain Lua `__namecall` hook installed at match load broke the game's own startup (`get_player_session` returned the RemoteFunction; match stuck at wave 0). Now a `newcclosure`, installed once per server on the first Record.

## How Nousigi plays a macro (observed 2026-10-23, `zzplay.json`, 38 steps, Namek Act 1)
Settings: Play Macro on, Ignore Macro Timing on, No Ignore Sell Timing on, Retry Limit 0. Logged from wave 8 (Nousigi loaded late, see "loading screen" below) to wave 15.
- **Strictly in file order.** It never runs a later step before an earlier one, so one unaffordable step holds back everything after it.
- **Wave-gated, not second-gated:** each step ran during or after its recorded wave (wave 9 upgrades in wave 9/10, abilities in wave 10, spawn + sell in wave 11, ...), but not at the recorded second. With Ignore Macro Timing on, the seconds within the wave are ignored.
- **Money-gated:** when the next step is affordable it fires at once; consecutive affordable steps go out about **0.2 s apart** (money drops after each). It waits for money otherwise (e.g. wave 13: one upgrade at $1.5k, then the next three only once money reached ~$13.9k).
- **Sell timing:** the recorded spawn + sell of Erwin `p5` (2 s apart in the recording) went out 0.2 s apart. So "No Ignore Sell Timing" did not keep the gap relative to the spawn (or keeps only the wave). UNVERIFIED which.
- **Unit mapping is right:** upgrades, abilities and the sell went to the correct unit type each time (by `UnitKey`). Bulby vs Erwin never mixed up.
- **Abilities:** replayed as `use_active_attack(model)` with one argument (the game itself sends `(model, nil)`).
- **Wave skips are not replayed:** no executor `vote_wave_skip` appeared; the game's own auto-skip setting voted instead. UNVERIFIED whether Nousigi skips them on purpose.
- **Spawn Pos is the recorded CFrame, sent as is** (`spawn_unit(uuid, CF(<recorded Pos>))`).
- Earlier run with the same macro stopped after one step in wave 7, while my logger was broken (it changed the method of every call it passed on). Do not read that run as a Nousigi stall.

## Nousigi playback with Ignore Macro Timing OFF (observed 2026-10-23, same macro, full match logged)
- Sends `vote_start()` as soon as the match loads (Play Macro starts the stage itself).
- **`Time` = wave + seconds since that wave started, and playback waits for both.** Matched gaps (playback vs recording):
  - Wave 1: wave skip then Bulby spawn 2.95 s later (recorded 4.99 s and 7.93 s = 2.94 s).
  - Wave 10: the two Erwin abilities 1.42 s apart (recorded 1.35 s).
  - Wave 11: Erwin spawn then its sell 1.73 s apart (recorded 1.64 s).
- **Money still gates:** wave 2 Erwin spawn went out 6.1 s after the wave skip (recorded 4.0 s) because money was $100 until it reached the cost.
- **Minimum spacing ~0.2 s:** three upgrades recorded 0.12 to 0.14 s apart were sent 0.2 s apart.
- **Wave skips ARE replayed** with timing on: an executor `vote_wave_skip()` about 0.1 s after the game's own auto-skip vote, for each recorded skip (waves 1 to 5). With timing off they were not sent.
- **All 38 steps were sent, in order**, ending with the wave 15 Sea God spawn, its upgrade, `change_priority(model, "last")`, and the last Erwin ability.
- `_wave_time` counts down within a wave (it is not "seconds since wave start"); measure wave start ourselves from `_wave_num` changes, as Nousigi seems to.

## Loading screen stall (2026-10-23)
- After some teleports the game's `PlayerGui.TransitionUI` stays enabled although the match runs normally (waves advance). Seen with none of our scripts loaded, so it is a game or client issue.
- Nousigi waits for that screen to close before it loads; hiding it (`TransitionUI.Enabled = false`) made Nousigi load about 25 s later.
- Our hub should detect a stuck `TransitionUI` in a started match (e.g. still enabled 10 s after `_DATA.GameStarted` is true) and hide it, then continue. Also: our probes must never call a `:Method()` inside a `__namecall` hook before passing the call on.

## UNVERIFIED
- Playback starting by itself after a teleport (fixes above not yet seen working).
- Nousigi playback with Ignore Macro Timing off; Retry Limit behavior when a step cannot run; what happens to steps of waves already passed when playback starts late (waves 1 to 7 were not logged).

## Open questions
- Tab and option names may change to match Nousigi (see roadmap rewrite from the Nousigi study).
- Skip ability steps when Auto Erwin is on (shortcut comment in `use_ability`).
- Decisions to add to decisions.md when resumed: macro keyed by level id; recorder records only `not checkcaller()` calls; hook is lazy cclosure.

## Files touched
`src/macro.lua`, `src/game.lua` (retries), `loader.lua`. Test macro (not committed): `workspace\Zeno Hub\Macro\AnimeAdventures\namek_act1_test.json`.
