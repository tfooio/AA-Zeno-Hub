# Game tab (roadmap #9, #10)

## Status
Built 2026-10-23 (`src/match.lua`, `src/gameplay.lua`): Auto Skip Wave stop + stage types, Auto Sell Unit / Farm, Auto Leave, Performance, Auto Modifier. Abilities built (`src/abilities.lua`, see Abilities (ours) below). Unit Statistics and Manual Modified Features not built.

## Abilities (ours)
- Smart Auto Ability (user rule, 2026-10-25: one toggle must not activate it for everyone): a toggle plus a multi-select **Select Smart Units** listing only the units a rule is built for: Commander, Windsong, Elfy (Sylph) = Buff chain; Shadowgirl (Time Traveller) = Rotation (spaced); Snow Reaper (Final) = Meter rotation. Smart acts only on the selected units while the toggle is on (`cfg.smart_units[id]`); first load selects all five (what the old toggle did for them). The per-unit rule dropdowns and the generic "Enemy / Boss in range" rule are gone. Normal Auto Ability casts ready abilities of every other hotbar unit (and of selected ones while Smart is off).
- Only hotbar unit ids are cast: Erwin's summoned `aot_generic` scouts carry an active_attack stat and casting them failed ~2/s (406 refused calls in one match). A refused cast blocks that unit for 5 s.
- Two bugs found 2026-10-25 (user: Smart did nothing while recording): (1) the chain's sort compared "ready at" times that read `os.clock()` inside the comparator, so four fresh, never-cast copies made `table.sort` throw "invalid order function" 4 times a second and nothing cast; times are now computed once per copy. (2) The unit rows were built from a single hotbar read at load; in a match the hotbar (GUIService) is ready seconds later and `profile_data` is nil there, so no rows appeared. `equippedWait()` retries up to 30 s in a match. Verified live: rows for all 6 hotbar units, chain cast 0 / 2 / 30 / 32 s, 0 errors.
- Smart's casts are the hub's own calls (checkcaller true), so the recorder does not write them; the player's own clicks and auto toggles are recorded. A macro replays Erwin through Smart, not through steps.
- Elfy and Shadowgirl get their ability from `shared_setup_script`: not in Units data, only on the placed unit's `_stats`.
- Rotation (spaced): turns every max(cooldown / copies, Min gap) while an enemy is in range; Min gap default 12 s (4 s timestop + `Buffs.stun.buff_cooldown` 8 s; `freeze` is 10 s). Verified 2026-10-23 (3 Shadowgirls up 0, `homura:timestop`, cd 42): casts rotated #33 → #26 → #14 → #33 at 2.8 / 17.9 / 36.0 / 50.0 s (gaps 15.1, 18.1, 14.0; the longer gaps were waits for an enemy in range, 20/80 samples in range then). Timestop puts no value in enemies' `_buffs`, so the immunity time is not readable; the user saw every timestop freeze cleanly at the 12 s Min gap (kept, 2026-10-23).

## Built (ours)
- Stage types (`Game.STAGE_TYPES`, `Game.stage(LevelData)`): Story, Infinite, Legend, Raid, Infinity Mansion, Challenge, Daily Challenge, Portal, Assassin Contract, Dungeon Run. Verified: Story, Infinite (id `<world>_infinite`), Legend, Raid, Challenge (`_gamemode = "challenge"`), Daily (`id = "__DAILY_CHALLENGE"`), Mansion (`_gamemode = "infinite_tower"`). Portal / Contract / Dungeon Run come from LevelData flags, UNVERIFIED.
- Auto Skip Wave: at match load sends `toggle_setting("autoskip_waves", true)` (the game's own setting does the voting); from Stop Skip at Wave on (selected stage types only) sends `false` once. Server errors in the first seconds of a match ("index nil with 'profile_data'"), so it retries for 30 s. The client profile copy only refreshes on teleport; "off" shows as the key missing.
- Auto Sell Unit / Auto Sell Farm (`Core.config.game`): once per match when `_wave_num >= wave` (0 = `_is_last_wave`); our units, skipping `Units[id].unsellable`; Farm = `Units[id].farm_amount > 0`. Stage types: none selected = all. Verified: 12 units sold at the wave; farm sold 0 (Bulby is unsellable).
- Auto Leave: at the wave (after that wave's sales) saves config and calls `teleport_back_to_lobby`. Verified.
- Performance: Delete Map unparents `workspace._map` children except `obstacles` (placement raycasts onto `_terrain`; `_road`, `_BASES` untouched) and restores them. Boost FPS: shadows off, PostEffects off, SmoothPlastic, no CastShadow, emitters/trails/beams off, decals hidden, also for new descendants; every change remembered and restored. Black Screen: `Set3dRenderingEnabled(false)` + a black ScreenGui (DisplayOrder -100) under the HUD; right-click flips it. With 3D off, a GUI hidden later leaves a stale image (Roblox). All restored on unload. Verified.
- Auto Modifier: `show_roguelike_options` gives `{[slot] = {title, effects}}`; the game's Confirm sends `select_roguelike_option(slot)`. We pick the lowest rank under its per-run cap (41 cards, Nousigi's default order, sliders for rank and cap). Every offer is appended to `Data/roguelike_offers.log`.
  - Verified 2026-10-23 in the **April event** (`april2_event`, `_gamemode = "raid"`, no world, Future City; stage type "Event"); not offered in Infinite. One offer came at wave 5 (an earlier one was not logged); titles have no "+ " prefix. Offer `{1: Resistant Enemies I, 2: Yen I, 3: Range I}` picked Yen I (rank 1); two picks went through.
  - Cards outside Nousigi's list exist (`Resistant Enemies I`) and rank below all listed ones. UNVERIFIED: the full card list (the offer log collects names).
- Macro playback adopts a unit already standing at a spawn step's Pos (hub reload mid-match), verified.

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

## Snow Reaper (Final) meter ability (measured 2026-10-23, GamingBros_YT client, 3 placed)
- Unit id `rukia_bankai_evolved`, spawn cap 3. Toggle ability: `_stats.active_attack` is `rukia_bankai:active` while idle and `rukia_bankai:off` while on (it names what the next press does). Cast with `use_active_attack(model)` like Erwin. Cooldown between presses `_stats.active_attack_cooldown` = 4 s.
- Meter `_stats.rukia_bankai_active_bar` (0 to 100): drains about **4.9/s while on** (full bar lasts ~20 s), refills about **2.2/s while off** (empty to full ~45 s). At 0 she switches herself off. `_stats.attack_freeze` toggles during use (meaning UNVERIFIED).
- **Ceiling:** with one on at a time, sustained uptime is at most drain*U = refill*(3-U), so U = 3*2.2/(4.9+2.2) = **~93%**; 100% is only possible early while the bars start full. A smart rotation should: keep one on; when its bar is low (about 2 s left), turn on the fullest idle one, then the low one off (respect the 4 s cooldown); only run while enemies are in range so the bars are not wasted on empty waves (this is how to get closer to 100% where it matters). Rates may differ per unit (traits, upgrades): read them live, do not hard-code.
- **Rotation test (2026-10-23, `workspace\Zeno Hub\snow_rotation.lua`, waves 23 to 28):** switch at bar <= 12 to the fullest idle one with bar >= 30, then turn the low one off 0.2 s later; off when no enemy is in range. Every press returned `true`. Over 200 s: **freeze on 100% of the time, no gaps**, two on at once in 10.8% of samples (the handoff moments). As predicted, the bar each one starts with kept falling (100, 95, 91 ... 55, 37.5) and turns got shorter (about 18 s down to 7 s), so gaps would start a few minutes later; the run ended (sent to lobby, cause unknown, not this script) before that point.

## Equip
- **Solved (see lobby-tab.md):** `equip_unit("{uuid}", "<slot>")`, uuid with curly braces and slot as a string. Earlier attempts failed only because I left the braces off.

## Other Game-tab settings (from saved config, not tested live)
Auto Leave `{Enable, Wave}`; Auto Vote Start; Auto Skip Wave `{Enable, Stop at Wave, Stage Type{11 stage types}}`; Auto Sell Unit / Auto Sell Farm `{Enable, Wave, Stage Type}`; Auto Modifier `{Enable, Prioritize{card: rank}}` (about 40 cards). Stage types: Challenge, Portal, Legend, Infinity Mansion, Daily Challenge, Infinite, Event, Assassin Contract, Raid, Dungeon Run, Story.

## UNVERIFIED
Buff duration and exact buff values, how Smart handles fewer than 4 copies.

## Files touched
None. Probe helpers in `workspace\Zeno Hub\` (not in repo).
