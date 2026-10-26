# Auto Play (roadmap #11)

## Status
Built 2026-10-25 (`src/autoplay.lua`, loader entry, Auto Play tab). Placing, upgrading, per-slot options and position overrides verified live on a story infinite run (Planet Greenie), a raid (Ruined City, The Menace) and a dungeon room. Not built: Use Current Route, Placement Target "All"/per placement, Mass-Set Placement Type, Prefer Position, Hill Height, per-map Map Config (gap / threshold / placement type are global or per stage), Auto Fuse / Griffin.

## Goal
Place and upgrade the six hotbar units with no recorded macro, on any map. A stage macro has priority when Play Macro is on and one is assigned to the stage (`macroOwns()`).

## Reference (observed, behaviour only)
- Goomba Hub (Luarmor, code not read): option list in `../reference/goomba-ui-dump.txt`. Its Auto Place did nothing in a dungeon room or on Planet Greenie Act 1 here (settings loaded, percentages 0), so its placement behaviour was **not observed**. User confirmed the meaning of Distance Percentage: how far along the enemy path to place (0 = spawn, 100 = base). Planned later: use unit min/max range to compute the placement with best total path coverage at X% distance, with buffers in range.
- Nousigi: checklist in `../reference/nousigi-ui-dump.txt` (Auto Play section). Its model: a Middle Position per stage, units placed around it within Distance Threshold, Place Gap between units.

## Design (what the code does)
- Loop every 0.3 s in a match: wait for hotbar (GUIService session), read lanes, then each tick pick one action: next placement (Place Order, then slot; Focus on Farm first), else next upgrade. Money waits are waits (the first wanted slot blocks later ones). Units already standing are adopted by count, so a hub reload mid-match is safe.
- Slot caps: `Place Limit` (-1 skip, 0 native = `spawn_cap`, N copies), Place Wave per slot. A unit whose owned copy has a singular trait (`Traits[t].singular`, e.g. "unique") has cap 1.
- Path: `workspace._BASES.pve.LANES.<n>` parts `spawn`, `1..k`, `final` in that order = enemy route. Resampled every 2 studs. Target point = the point at Distance % of the longest lane, or the stage's saved Middle Position.
- Spots: 2-stud grid around the target (radius = Distance Threshold, else unit range + 6, 10..40), ground found by raycast onto `workspace._terrain` (ground / hill / terrain) with the game's rule (see Verified). Score = path samples inside the unit's range x 2 minus 0.5 x distance to the target. Farm units: stay near the target and off the path. Buff units (`_show_as_buff_unit`): minus 0.5 x distance to their copies. Saved position (Middle with type "Middle Position", or a slot position): tight cluster around it.
- Hill Percentage: share of hybrid units on hills (hill-only always hill, others ground); Ground = the rest.
- Refused spots go on a 120 s blacklist; up to 16 tries per placement; a slot with no spot is paused 10 s.
- Upgrades: Upgrade Limit per slot (N stop at N, 0 max, -1 after the others, -2 never), method Hotbar left to right / Customize order / Round robin, Upgrade and Place (one upgrade after each placement), Focus on Farm.
- Config: `Core.config.autoplay` (hub.json); per stage keys `Mode | Map | Difficulty` for `mid`, `slotpos`, `kind`.

## Verified facts (2026-10-25, GamingBros_YT)
- `spawn_unit(uuid, CFrame)` returns `true`, or nil with no message when refused (also nil without "Cannot place unit here!" for cap refusals).
- Game placement rule (client `PlacementCore.is_valid_raycast_hit` + placement hitbox check): raycast hits `_terrain.ground`, `.hill`, `.terrain` (first hit); the hit must be ground for normal units, hill for `hill_unit`, ground or hill for `hybrid_placement`; part named `_donotplace` invalid. The unit's `_hitbox` (a cylinder, diameter 3.73 normally, `override_hitbox_radius * 2` when set: Speedwagon 6, Bulby 10) must not touch another player unit's hitbox, any part of `workspace._road`, or `ReplicatedStorage._bounds` (tree trunks/leaves, rocks, walls; plus big terrain mesh copies).
- Spots are rejected on the road (the road is about 2 studs wide per segment, not just the waypoint line).
- Caps: Carrot (Ultra) and Vegeta (Mage II) carry trait `unique` (`Traits.unique.singular = true`): the server accepts one copy; every later try is refused with no message.
- Enemy route direction: `_BASES.pve.LANES.1` runs `spawn` (enemy spawn) to `final` (our base) on Planet Greenie and in the Ruined City raid; the `_BASES.player.LANES` copy runs the other way.
- Story infinite (Planet Greenie, Hard): all six slots filled (hill Carrot, leaf units, Speedwagon, Elyssia 2, Bulby) in about 90 s of wave time; Auto Upgrade took Carrot 0 to 5 in 10 s with money, then waited for the 9000 yen next level.
- Raid (Ruined City, The Menace): lane of 21 parts found, Carrot on hill at 50 % (-100, 14), Vegeta (-80, 16), Speedwagon off the path; a slot-3 position override placed the re-bought Speedwagon 4 studs from the saved point.
- Dungeon room (Depth 5, Ruined City map, `_dungeon` set): `autoplay start Dungeon Run | Ruined City | Hard 1 lanes`; same lane as the raid; Carrot, Vegeta, 3 Speedwagon, Bulby and Elfy placed in 10 s of wave 1 with the 2500-ish start money; same coordinates as the raid (deterministic).
- Macro priority: with `macro.play` on and a macro assigned to the stage, the status read "a stage macro is playing" and nothing was placed; it resumed when the macro was unassigned.
- The cell cache and 16-try loop kept cost low; no errors in the log.

## UNVERIFIED / open questions
- Other dungeon maps (only the Ruined City room was seen) and other raid / story maps.
- Maps with several lanes, air units, and enemies that fly (coverage only counts ground lane samples).
- Goomba semantics of Ground / Hill Percentage (our reading above).
- A big `_bounds` mesh copy is skipped in the box test (box tests on meshes block everything), so spots under it are found only by the server's refusal.
- The old loop finishes a running `place()` after a hub reload (harmless extra tries).

## Files touched
`src/autoplay.lua`, `loader.lua` (xpcall entry), `docs/reference/goomba-ui-dump.txt`.
