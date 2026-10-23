# Run log (roadmap #3)

## Status
Done 2026-10-23. 3 runs logged live (Namek Act 1, replay loop, losses). Win and drop records not seen yet.

## Goal
One JSON line per match in `Data\runs\<UserName>.jsonl`, and a `run_finished` event for the webhook (#4) and later stats.

## Design
- `src/runlog.lua`, loaded by the loader before `match` (so its handler runs on the `game_finished` that match.lua emits). No UI.
- Subscribes to `Core.on("game_finished", result)`, builds the record, appends the line, then `Core.emit("run_finished", rec)`.
- Record: `date` (UTC ISO), `user`, `mode` (`LevelData._gamemode`), `map`, `level` (id), `name`, `difficulty`, `victory`, `waves` (`stats.waves_completed`), `num_waves`, `time` (`stats.time_taken`), `kills`, `damage`, `gems`, `gold`, `xp`, `resources` (`resource_reward`), `new_units`, `new_items`, `first_completion`.
- Drops (`resources`, `new_units`, `new_items`) are stored as sent, with non-JSON values (Instances, functions) turned into strings, since their shape is not verified.

## Verified facts
- One line per match, written before the replay vote (log 11:50:41, vote 11:50:44).
- Namek Act 1 loss, no units: `mode=story, map=namek_cartoon, level=namek_level_1, name="Act 1", difficulty=Normal, waves=8, num_waves=15, time~151, xp~29.3, gems=0, gold=0, kills=0, damage=0`.
- `resource_reward` is a map of currency to amount (`{GemsLegacy=0, AprilCoins=0}`); `new_units` / `new_items` are empty arrays on a loss.
- Raid win (Demonic Invasion, played by hand): `mode=raid, map=demonslayer_raid, level=demonslayer_raid_1, difficulty=Hard, waves=20/20, time~641, kills=459, gems=75, xp=55, first_completion=true`. `new_items` is a list of `{item_id, amount}` (`capsule_demonslayerraid` x1). Raid match PlaceId is `14918509670` (story was `14229839966`); the hub's lobby/match check still works.

## UNVERIFIED
- Shape of a `new_units` entry (no unit dropped yet).

## Open questions
- None.

## Files touched
`src/runlog.lua`, `loader.lua`.
