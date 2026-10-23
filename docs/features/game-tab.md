# Game tab (roadmap #9, #10)

## Status
Partly observed in Nousigi, 2026-10-23. Nothing built. Auto Sell / Auto Sell Farm and Auto Modifier were NOT tested.

## Abilities (observed, Namek Act 1, live)
- **Normal Auto Ability** sends `use_active_attack(unitModel)` (from the executor) as soon as an equipped unit's ability is ready. One Erwin recast every **~62.4 s** (86.06 - 23.73 = 62.3 s; 148.53 - 86.06 = 62.5 s). **Correction:** that Erwin's real cooldown is `_stats.active_attack_cooldown` = 62.27 s because the user's Erwin has a **+SPA% curse** (used on purpose so the in-game auto ability alone can keep the 4-Erwin cycle going), so Normal Auto Ability has almost no lag. Read the cooldown per unit from `_stats.active_attack_cooldown`; never assume 60 s. `_stats.last_active_cast` changes at each cast.
- **Smart Auto Ability** (multi-select list of 17 units, lowercase option names). Observed with 4 Erwins placed: casts **one Erwin every ~16.4 s in a fixed rotation** (E4 at 0 s, E1 +16.1, E3 +32.8, E2 +49.4, then E4 +65.6, E1 +82.2, E3 +98.3). So each Erwin recasts every ~65.6 s, not 60 s.
  - In our buff model (`tools/erwin-sim`), that cycle averages ~91% buff, versus ~100% for our pair schedule (0, 2, 30, 32) or even spacing (0, 15, 30, 45) at an exact 60 s cooldown. The loss comes from the extra ~5.6 s per cycle. A director that casts exactly on cooldown and polls often beats it.
- Per-unit Smart rules (text shown in Nousigi's UI, "View Smart Auto Ability Info"):
  - Rotate four placed copies to maintain the buff (needs 4 placed, upgrade 0+): commander, elfy (sylph), wind dragon.
  - Rotate three upgraded copies using native cooldowns (3 placed, upgrade 6+): trickster (release).
  - Use when a valid enemy is in range: delinquent (1 placed, upgrade 4+), lulu (emperor) (upgrade 8+), menace (terror) (upgrade 6+), time wizard (chronos) (upgrade 0+).
  - Use when a boss is in range: jio (over heaven) (upgrade 0+), priest (heaven) (upgrade 9+), shadowgirl (time traveller) (upgrade 0+), supreme being (sovereign) (upgrade 7+).
  - Other: enlightened (nirvana) switches to Scythe form (upgrade 3+); fiery commander (hellfire) needs a boss in range and more than 250 souls (upgrade 8+); illusionist (final) when enemies approach the base; illusionist (transcended) when a boss is below 35% health; usurper (founder) on boss waves.
- Buff units are keyed by data id (`erwin`, `wendy`, `leafa_evolved`); display names above are as listed in Nousigi.

## Equip
- **Solved (see lobby-tab.md):** `equip_unit("{uuid}", "<slot>")`, uuid with curly braces and slot as a string. Earlier attempts failed only because I left the braces off.

## Other Game-tab settings (from saved config, not tested live)
Auto Leave `{Enable, Wave}`; Auto Vote Start; Auto Skip Wave `{Enable, Stop at Wave, Stage Type{11 stage types}}`; Auto Sell Unit / Auto Sell Farm `{Enable, Wave, Stage Type}`; Auto Modifier `{Enable, Prioritize{card: rank}}` (about 40 cards). Stage types: Challenge, Portal, Legend, Infinity Mansion, Daily Challenge, Infinite, Event, Assassin Contract, Raid, Dungeon Run, Story.

## UNVERIFIED
Auto Leave behavior (the stage ended before my test), Auto Sell, Auto Modifier, buff duration and exact buff values, how Smart handles fewer than 4 copies.

## Files touched
None. Probe helpers in `workspace\Zeno Hub\` (not in repo).
