# Game rules and facts

Source: the user (told in chat, 2026-10-22) unless marked. Everything here is UNVERIFIED against the game's real data until discovery is done. The game has not been updated since early 2025 and a revamp is coming.

## Modes
Story, Legend Stages, Raids, Infinity Mansion, Challenges (Daily and Half-Hourly, rotating rewards and modifiers), Dungeon, Portals, Cursed Womb. Limited modes (Fool's Hunt) are ignored.

## Flow
- Lobby is a separate place from the match. Before the 2026-11-01 Summer update Replay and Next both teleported; the update adds Seamless Replay (BETA): VERIFIED 2026-11-01 for Story, the match restarts in place with no teleport and ~35 s of loading; Next is untested (features/summer-update.md).
- Unit slots 5 and 6 are unlocked for everyone since Summer 2026 (told by the update log, UNVERIFIED).
- Hotbar: 6 slots. One unit per slot, no duplicate units; one unit is placed several times from its slot (placement cap, up to 6 for Erwin). Erwin costs 800 yen.
- UI facts from a screenshot: upgrade hotkey is R; the target button cycles targeting (shows "First"); farm units (e.g. Bulby, tags GRND/FARM) can be UNSELLABLE; the hotbar shows the placement cost per slot; an eye icon toggles the range preview; top HUD shows money, wave and base HP.

## Dungeon
20 depths, boss at the end, chests at set depths, 5 hearts. Each depth offers three room choices (Hoard, Shop, Chest, ...) with a preview strip of upcoming rooms; shrines with curses exist. Full room list and what costs a heart: UNVERIFIED, need a walkthrough.

## Buff units (all in-range, 30s buff, 60s cooldown)
| Unit | Type | Base buff | Notes |
|---|---|---|---|
| Erwin ("Commander" in macros) | Physical | 25% | chain 25, 56, 95, 100 (cap) |
| Wendy / Wind Dragon | Magic | 30% | same mechanic as Erwin; 30, 69, 100 |
| Elfy / Sylphy | Magic | 50% | buffed by another Elfy: 100 |

Rules:
- A unit's buff is locked for its full 30s: the first buff on a unit stays until it expires, no refresh, no overwrite, no stacking. A buff cast on a unit with 0.5s left does not refresh it.
- A caster's strength comes from the buff he holds when he casts (most recent buff = the only one). When his buff expires his tier is gone and he casts at base again.
- Strength formula (matches the user's numbers): `min(1, (1 + base)^(tier + 1) - 1)`.
- Physical and magic buffs are isolated: magic buffers only buff magic units, physical only physical.
- The caster does not buff himself (assumed; UNVERIFIED).
- +SPA% curse on a unit lengthens the ability cooldown: VERIFIED 2026-10-23, the user's cursed Erwin has `_stats.active_attack_cooldown` = 62.27 s (base 60). Players use it so the in-game auto ability alone keeps the 4-Erwin cycle going.
- Typical setup: 4 buffers of one type (placement cap is 6).

## Verified from game data (2026-10-23)
See [remotes.md](remotes.md) for remotes and data paths.
- Erwin (`erwin`, "Commander"): base cost 775 in data (user saw 800: likely a modifier, UNVERIFIED), physical, range 15, spawn_cap 6, ability `erwin:buff_units` cooldown 60, 6 upgrades (1000/1500/2000/4000/5500/7000).
- Wendy (`wendy`, "Windsong"): cost 800, magic (+air), range 15, spawn_cap 6, ability `wendy:buff_units` cooldown 60, upgrades 1200/1750/2500/4000/6000/8000.
- Elfy is `leafa_evolved` ("Elfy (Sylph)"). Bulby is `bulma`.
- Buff duration (30s) and buff % are not in the Units table; probably in the `Buffs` data module or attack scripts: UNVERIFIED.

## Still to read
Where money and base HP live in match, buff remaining time readout, wave/timer values in match.
