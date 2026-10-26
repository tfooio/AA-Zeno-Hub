# Auto Play (roadmap #11)

## Status
Built 2026-10-25 (`src/autoplay.lua`, loader entry, Auto Play tab, `tools/autoplay-sim/coverage.py`). Second pass the same day (user: make it problem-free): exact placement check, economy-aware opening, value-per-yen upgrades, union-coverage planner, learned placements, plan preview, explainer, stats log, map snapshots. Verified live on story infinite runs, a raid and dungeon rooms (see Verified). Not built: Use Current Route, Placement Target "All", Mass-Set Placement Type, Prefer Position, Hill Height, per-map Map Config (gap / threshold are global, placement type is per stage), Auto Fuse / Griffin, boss-aware target switching, per-mode presets.

## Goal
Place and upgrade the six hotbar units with no recorded macro, on any map. A stage macro has priority when Play Macro is on and one is assigned to the stage (`macroOwns()`).

## Reference (observed, behaviour only)
- Goomba Hub (Luarmor, code not read): option list in `../reference/goomba-ui-dump.txt`. Its Auto Place did nothing in a dungeon room or on Planet Greenie Act 1 here (settings loaded, percentages 0), so its placement behaviour was **not observed**. User confirmed Distance Percentage = how far along the enemy path to place (0 = spawn, 100 = base). Long term (user): use unit min/max range to compute the placement with the best total path coverage at X% distance, with buffers in range. The planner below already does the coverage part.
- Nousigi: checklist in `../reference/nousigi-ui-dump.txt` (Auto Play section). Its model: a Middle Position per stage, units placed around it within Distance Threshold, Place Gap between units.

## Design (what the code does)
- Loop every 0.3 s in a match: wait for the hotbar (GUIService session), read lanes, then each tick one action: next placement, else next upgrade. Units already standing are adopted by count, so a hub reload mid-match is safe. Holds (nothing placed or upgraded) once Auto Sell / Auto Leave fired (`Hub.Gameplay.done`), when the match finished, or when a stage macro owns the stage.
- **Caps:** Place Limit (-1 skip, 0 native, N copies), Place Wave per slot, `spawn_cap`, 1 for singular traits ("unique"), and the number in the server message "Cannot place more than N of this unit!" (learned once, kept for the match). Copies are matched by uuid **and** unit id: summons (Elyssia's eels, Erwin's scouts) carry the owner's uuid.
- **Smart Opening** (default on): if the first wanted unit is not affordable, place affordable farm units first; if the wait is over 25 s (income = positive money deltas over 12 s, floor `resource_rate`), place the most expensive affordable unit. Off = strict Place Order.
- **Path:** `workspace._BASES.pve.LANES.<n>` parts `spawn`, `1..k`, `final` in that order = enemy route, resampled every 2 studs with progress 0..1. Enemy sampling checks the data against reality (ground enemies = tag `pve_units`, not `units_with_passive__Flying`): a spot where enemies walk more than 8 studs from every lane sample is added to the coverage after 3 sightings (none needed so far).
- **Spots:** every weighty path sample (Gaussian around Distance %, width = Path Spread) pulls in the 2-stud cells within the unit's planned range (farms: 30, second pass x2.5 when nothing passes). Ground by raycast onto `workspace._terrain` with the game's rule: hill units need hill, hybrids either, others ground. Score (dps units) = sum of sample weight / (1 + our attackers already covering it) x 2: so the lineup spreads along the route instead of stacking. Planned range = range at the Upgrade Limit level (or max) x the owned unit's `range_stat` x `player_range_scale`. Farms: near the center, off the path (`-0.4 dist - 2 x path weight within 10 studs`). Buffers: copies stay in range of each other (-40 if not), +4 per attacker in range. Saved position (slot position, or Middle with type "Middle Position") = tight cluster around it. Hybrid units follow Hill Percentage.
- **Validation before any call:** a ghost cylinder (the unit's hitbox size) asks `GetPartsInPart` for `_road` parts and a client copy of `ReplicatedStorage._bounds` (the same things the game's own placement preview tests), plus plain distance to every standing, planned or just-placed unit: hitbox radius sum + Place Gap. Up to 700 candidates are checked, at most 6 server tries per placement, refused cells are blacklisted for 120 s.
- **Learned placements:** `Learn Placements` records your own `spawn_unit` calls (game origin only, same namecall hook idea as the macro recorder) per map and slot; Auto Play then uses the n-th learned spot for the n-th copy of a slot, the planner for the rest.
- **Upgrades:** Upgrade Limit per slot (N, 0 max, -1 after the others, -2 never). Methods: Smart (default; damage per second gained per yen from `Units[id].upgrade[i].damage / attack_cooldown`; farms by `farm_amount` gain per yen, skipped when the stage's wave count says they cannot pay back; does not stall on an upgrade more than 15 s of income away while a cheaper one is affordable), Hotbar left to right, Customize order, Round robin. Upgrade and Place, Focus on Farm.
- **Target Priority:** optional (Game default / first / last / strongest / weakest / closest / farthest), set with `change_priority` on every attacking unit it places.
- **Show Plan:** simulates the whole remaining lineup (no calls) and draws neon discs with the slot number; refreshes every 2 s.
- **Explainer:** `Status` (what it is doing or waiting for) and `Slots` (n/cap and why a slot is not placing) labels in the tab.
- **Watchdog:** no progress for 25 s while something is affordable = log line + notification (waiting for money does not count).
- **Data written:** `Data/autoplay_runs.log` (one JSON line per match: stage, map, result, counts of placements / refusals / upgrades, enemy trail check), `Data/autoplay_maps/<map>.json` (lane samples and valid cells, input of `tools/autoplay-sim/coverage.py`).
- Config: `Core.config.autoplay` (hub.json); per stage key `Mode | Map | Difficulty` for `mid`, `slotpos`, `kind`; learned placements per map key (`LevelData.map`).

## Verified facts (2026-10-25, GamingBros_YT)
- `spawn_unit(uuid, CFrame)` returns `true`, or nil with a `show_message`: "Cannot place unit here!" (position) or "Cannot place more than N of this unit!" (cap). The "unique" trait refusal came with no message in one test.
- Game placement rule (client `PlacementCore.is_valid_raycast_hit` + placement hitbox check): see Design. Spots on the road are refused (road is about 2 studs wide per segment), tree markers and walls in `_bounds` too.
- A ghost query cannot see unit hitboxes (the server refused two Speedwagons placed on the same cell); spacing is therefore measured by distance. The query also counts every part under `_UNITS` unless filtered to player `_hitbox` parts.
- Enemy route direction: `_BASES.pve.LANES.1` runs `spawn` to `final` (our base). `_stats.base` of a unit is an ObjectValue (`Workspace._BASES.pve`), not a string; enemies carry the tag `pve_units`.
- Maps seen with Auto Play: Planet Greenie (infinite), Ruined City (raid The Menace, and the dungeon room), Alien Spaceship (dungeon room), Walled City, Sand Village, Haunted Academy (infinite). All six slots fill, 0 refused after the fixes (Haunted Academy: 12 placed, 0 refused; Walled City needed the wider pass for Bulby, whose hitbox is 10 studs wide).
- Dungeon rooms: `autoplay start Dungeon Run | ...` at once; lineup in 10 s with the room's start money.
- Smart Opening on Sand Village / Haunted Academy: Speedwagon first at 600 money, then more farms and Bulby, Carrot when 1300 was in hand (Focus on Farm was on for that account).
- Macro priority and the sell hold: status read "a stage macro is playing" / "units sold or leaving (Game tab)" and nothing was placed; both resumed afterwards.
- Priority: units placed with Target Priority "strongest" had it; earlier ones kept "first". Boss Target Priority: with `LevelData.boss` pointed at a live enemy id, every attacker switched to the boss priority within 2 s and back when it left (farms untouched); no real boss wave was run.
- Preset dropdown: choosing "Max damage" set Smart Opening off, Focus on Farm off and Path Spread 15 (controls moved, cfg written) and stored the choice under the stage type (`mode_preset`).
- Walled City raid (`aot_raid_1`): 1 lane, started at once, farms first, 0 refused.
- Learned placements: a manual spot was recorded (handler fed with a real `spawn_unit` call) and the next lineup put the first Speedwagon on it.
- Show Plan draws the same spots the lineup then uses.
- Stats line written at `game_finished` (`autoplay_runs.log`).
- `tools/autoplay-sim/coverage.py` on the Alien Spaceship snapshot: greedy union coverage 34.7 of 39.1, all-on-one-spot 14.4, random cells 23.7 (8 units).

## UNVERIFIED / open questions
- The last small edits (watchdog notice re-arms after progress, dead `widen` variable removed) were not re-run live: the executor lost its connection to the game after leaving the Walled City raid and did not come back. Before that the module ran clean on seven maps with every other change in.
- The `Learn Placements` namecall hook itself (the handler was driven by hand; the same pattern is what the macro recorder uses and that was verified).
- Multi-lane maps and maps where enemies leave the lane data (the sampler found none on Haunted Academy).
- Flying enemies: they are not part of the coverage (units that cannot hit air are not special-cased).
- Elyssia-style summoners, units with `_NO_ATTACKS_UNIT` that are not farms, AOE shapes (circle vs line vs cone) are scored as plain range circles.
- Boss waves: Target Priority is static; a switch to "strongest" for bosses is not built (no boss signal checked, the `BossHealth` GUI exists).
- Whether the farm payback rule is right: `farm_amount` is assumed to be per wave.
- Dungeon wave 15 (Medicine Man, 7M HP) killed a lineup that had no upgrades yet: a strength question, not a placement one.

## Files touched
`src/autoplay.lua`, `src/gameplay.lua` (one line: `Gameplay.done`), `loader.lua` (xpcall entry), `tools/autoplay-sim/coverage.py`, `docs/reference/goomba-ui-dump.txt`.
