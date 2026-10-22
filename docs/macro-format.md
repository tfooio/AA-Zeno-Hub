# Macro format

Observed from two sample files in `samples/`.

## Nousigi Anime Adventures format (`samples/aa-new-event.json`)
- Top-level object keyed by step number as a string. **Key order is not guaranteed; sort numerically.**
- Step fields: `Type`, `Time`, and per type:
  - `spawn_unit`: `Unit` (name, e.g. `Berserker (Rage)`, `Commander`), `Pos`.
  - `upgrade_unit_ingame`: `Pos` only. The unit is identified by position; one step per upgrade level, spam upgrades appear as repeated steps.
  - `vote_wave_skip`: no other fields.
- `Time` = `"<wave> <seconds into wave>"`. Seconds can exceed 60 (elapsed time, not mm:ss).
- `Pos` = 12-number CFrame string (position + rotation matrix). Y is constant per map.
- No sell, target or ability steps appear in this sample.

## Other-game sample (`samples/other-game-summer-sean.json`)
Types `PlaceUnit` (with `Phantom`) and `ToggleAutoUpgrade` (`Pos` = `"<Unit> - <n>"`). Same keying and `Time` idea. Only for reference.

## Our rules
- Read and write the Nousigi format so existing macros import. Parse `Time` into numbers once.
- On playback, match a placed unit to a step by nearest position within a tolerance.
- Optional extensions (new types and fields, UNVERIFIED until remotes are known): `sell_unit`, `set_target`, `use_ability`, and `Unit` on upgrade steps for sanity checks. Optional `Count` to compress repeated upgrades.
- Never replay `use_ability` steps for units covered by Auto Erwin.
- Never try to sell an UNSELLABLE unit.
- Playback: wait for earliest allowed time and for money, verify after each action, retry per the retry setting, then skip and log.
