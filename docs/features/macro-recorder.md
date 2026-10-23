# Macro recorder (roadmap #6)

## Status
Recorder done 2026-10-23 (`src/macro.lua`), verified live with two hand-played Namek Act 1 matches; the first recording replayed to a win. Importer/Exporter and Equip Macro's Units are not built yet.

## Goal
Record a run the way Nousigi does: toggle Record, play by hand, every action is saved; replay with the macro player.

## How Nousigi's recorder behaves (observed, behavior only)
- **Source of steps:** only calls made by the game's own client code. Calls sent from the executor (`checkcaller()` true) are ignored. Our hook saw hand placements as `GAME InvokeServer` and our own calls as `EXEC`.
- **Saved on every step**, not at the end: the file is rewritten while recording is on. A new file starts as `[]`.
- **Recording onto a file with steps overwrites it** (the old 3 steps were replaced; keys restart at 1). No warning appeared through the UI path I used.
- **Selecting a macro:** open the dropdown, click the option; the name is saved in its config as `"Macros"."Macro"`. Create Macro makes an empty file right away. Record on/off state is not persisted in the config.
- **Spam upgrades are not merged:** two upgrades 0.3 s apart are two steps (`Upgrade` 1 then 2).
- **No steps for** vote start, auto skip toggles or anything the executor does.

## Step format (current Nousigi, richer than the older sample in `samples/`)
Common: `Type`, `Time` = `"<wave> <seconds into wave>"`, `Elapsed` (seconds since record start), `Clock` = `"Wave"`.
| Type | Extra fields |
|---|---|
| `spawn_unit` | `Unit` (display name), `UnitId` (data id, e.g. `poseidon_evolved`), `UnitKey` (`p1`, `p2`, ...: placement counter, one per placed unit), `Pos` = the exact CFrame sent to `spawn_unit` |
| `upgrade_unit_ingame` | `Unit`, `UnitId`, `UnitKey`, `Upgrade` (level reached: 1, 2, 3 ...), `Pos` = the unit model's CFrame (Y about 1.28 higher than the spawn Pos; rotation matrix `0,-1,0,1,0,0,0,0,1`, so not equal to the spawn Pos) |
| `sell_unit_ingame` | `Unit`, `UnitId`, `UnitKey`, `Pos` (model CFrame) |
| `change_priority` | `Unit`, `UnitId`, `UnitKey`, `Prio` (e.g. `"last"`), `Pos` (model CFrame) |
| `vote_wave_skip` | none |
- A unit placed before recording started gets `UnitKey` `p1` the first time it is acted on (steps for it appear with no spawn step). **Always start recording before placing anything** (user rule; a macro recorded the other way round cannot replay).
- **Ability steps (tested 2026-10-23, `zzabil.json`):** `{"Type": "use_active_attack", "Unit": "Commander", "UnitId": "erwin", "UnitKey": "p4", "ActiveId": "erwin:buff_units", "Pos": <model CFrame>, "Time", "Elapsed", "Clock"}`. The game call is `use_active_attack(unitModel, nil)` (two args, second nil).
- **In-game auto ability:** toggling it sent **no remote call**, and units have no auto-ability flag in `_stats` or attributes. The client simply sends the same `use_active_attack(model, nil)` when the ability is ready. Nousigi records every such cast as a normal `use_active_attack` step (no toggle step type exists in the AA format).
- **Where the auto state lives (found 2026-10-23):** attribute **`_auto_active`** (bool) on the unit model root (`workspace._UNITS.<model>`). It is set on the client by the game's unit upgrade panel (`GUIService.unit_upgrade_ui.auto_active_connection` listens to it); no remote call. A unit that was never toggled has no attribute (treat as false). Seen live: three toggled Erwins had `false`, `true`, `false`.
- **Our recorder (user rule), using `_auto_active`:**
  - Watch `model:GetAttributeChangedSignal("_auto_active")` for every placed unit; on change, write one step `{"Type": "toggle_auto_ability", "UnitKey", "Unit", "UnitId", "Value": true|false, "Time", "Elapsed", "Clock"}` (our extension; Nousigi's AA format has no such type).
  - When a `use_active_attack` call comes from the game and that unit's `_auto_active` is true, do not record it (it is an automatic cast). When it is false or missing, record it as a manual cast.
  - **Setting `_auto_active` from a script does NOT start auto casting (tested 2026-10-23):** a ready, never-cast Erwin with the attribute set to true by script did not cast in 75 s, while an Erwin toggled through the game's panel cast on cooldown in the same window. The attribute reflects the state; the panel starts the casting some other way. So for **reading** state (recorder) the attribute is enough, but for **playback** a `toggle_auto_ability` step should be replayed by our own loop sending `use_active_attack(model)` whenever that unit's ability is ready (`_stats.last_active_cast` + `_stats.active_attack_cooldown`), until a later toggle step turns it off. Alternative (UNVERIFIED): press the panel's auto button for that unit.
- **Upgrades are only recorded when they succeed:** two Bulby upgrades the game sent right after placement (probably not enough money) were not written.
- **Recording restart (the user toggled Record off and on):** when recording restarted in the same match, the file was overwritten (`Elapsed` from 0) but the `UnitKey` counter kept going (`p4`, `p5`), and later steps referenced `p1`/`p2` whose spawn steps were no longer in the file. A replay of that file cannot map those keys. Our recorder must reset or remap keys on a new recording.
- Expeditions macros (`Nousigi Hub\Macro\AnimeExpeditions`, user's own) use another game's format: `PlaceUnit`, `UpgradeUnit {Amount}`, `SellUnit`, `ChangePriority {Prio}`, `ToggleAutoUpgrade`, `DisableAutoUpgrade`, `UseAbility {Abi}`, `ToggleAutoAbility {Abi}`, `Response`, with units labeled `"<Name> - <n>"`. That game has a separate auto-ability toggle step; AA does not.
- **User rule for our recorder:** record manual ability uses; when the in-game auto ability is on for a unit, record one toggle step instead of each automatic cast; if auto is turned off and the user casts by hand, record those casts again.
- Game calls seen: `spawn_unit(uuid, CFrame)`, `upgrade_unit_ingame(model)`, `sell_unit_ingame(model)`, `change_priority(model, "last")`, `vote_wave_skip()`.

## Design for ours
- Hook `__namecall` for `InvokeServer` only, filter the five (plus ability) remote names, and record only when `checkcaller()` is false; ignore calls our own player sends.
- Keep the Nousigi key/field names so its macros import and ours export. Always write `UnitKey` so playback can map upgrades by key, not by nearest `Pos`.
- Write on every step (cheap, crash safe), warn before overwriting a non-empty file (we improve on Nousigi here).
- Auto-stop and save at `game_finished` (win or loss).

## Built (2026-10-23)
- Writes Nousigi's format: `spawn_unit`, `upgrade_unit_ingame` (`Upgrade`), `sell_unit_ingame`, `change_priority` (`Prio`), `use_active_attack` (`ActiveId`), `vote_wave_skip`, plus our `toggle_auto_ability` (`Value`). Every unit step has `Unit`, `UnitId`, `UnitKey`, `Pos` (spawn: the CFrame sent; others: model pivot), `Time`, `Elapsed`, `Clock = "Wave"`. Empty file is `[]`.
- `UnitKey` restarts at `p1` for every recording (fixes Nousigi's restart bug). Units already placed get a key when first acted on; a notice warns at record start.
- `Time` is taken at the click, before waiting for confirmation. Only confirmed actions are written; an ability press counts only if `last_active_cast` changes; casts while `_auto_active` is true are not written.
- Upgrade spam: one step per level gained, each level once (pending handlers share a per-unit level). Playback treats an upgrade step whose `Upgrade` the unit already has as done, so older files with duplicates play right.
- The hook handler runs on the game's thread (identity 2), which raised "lacking capability Plugin" on some calls and lost 11 actions; it now calls `setthreadidentity(8)` first.

## Verified live 2026-10-23
- rec_test (34 steps, before the two fixes): replayed to a win, 0 skips; `toggle_auto_ability` playback cast p3 in waves 11 and 13.
- rec_test2 (25 steps, after the fixes): no errors, upgrade levels contiguous per key, final levels matched the live units exactly (Bulby 6, Homura 1 / 6 / 0, one sold).

## UNVERIFIED
- Whether the game's client code can be driven from the executor so that a recorder like Nousigi's sees it (we don't need this).
- How `use_active_attack` and `use_custom_unit_control` appear in a recorded file.
- `UnitKey` numbering after a replay or when a placed unit dies.

## Files touched
`src/macro.lua`. Probe artifacts: `workspace\Nousigi Hub\Macro\AnimeAdventures\zzprobe.json` (test macro, can be deleted).
