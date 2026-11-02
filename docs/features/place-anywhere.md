# Place Anywhere (Modded Placement)

## Status
Built 2026-10-26 (toggle `Game > Placement > Place Anywhere`, `src/gameplay.lua`, default ON for everyone, user 2026-10-26; an existing saved choice is kept); the built module itself is UNVERIFIED live (not reloaded yet). The same wrapper, injected by hand, was verified. Discovery done with Goomba Hub + Zeno Hub both executed, infinite mode, account GamingBros_YT.

## Goal
Toggle that lets a unit be placed on top of another unit and on the road (what Goomba's `Misc.PlaceAnywhere` does).

## Design (what the game does)
- The only client check is the placement preview, `ReplicatedStorage.src.client.Services.PlacementServiceClient` (script id `0.7443213883`). `can_place` is false when the ghost's `_hitbox` touches (1) another player unit's `_hitbox` (parent in `workspace._UNITS` / `_DEAD_UNITS`, tag `player_units`), (2) anything under `workspace._road`, or (3) a part of `Bounds` (blinks that part). Invalid = the ghost's range/AOE indicators turn dark red (131,64,64), valid = blue (41,144,255).
- `u1.on_place()` returns at once when `can_place` is false, otherwise `EndpointsClient.invoke_server("spawn_unit", equipped_unit_uuid, Util.CFramePLV(p, u1.lv))` (`p` = raycast hit, `lv` = look vector).

## Verified facts
- Manual placement with Goomba's Place Anywhere on: 4 x `spawn_unit(uuid, CFrame)` (own InvokeServer hook on `client_to_server`), all returned `true`, all became units; two pairs 1.10 and 1.34 studs apart (overlapping hitboxes). The calls were plain `spawn_unit`, no other remote around them. CFrame had identity rotation; Y sent 212.96, unit pivot ended 1.30 higher (server snaps / pivot offset).
- A plain `InvokeServer("spawn_unit", leafaUuid, CFrame.new(x, groundY, z))` (ground Y from a raycast onto `workspace._terrain`, no hub placing) was accepted: onto the exact X/Z of a standing Speedwagon (leafa 1 -> 2), onto `Workspace._road.4` (2 -> 3), onto `Workspace._road.7` via the raw function `pcall(r.InvokeServer, r, ...)` (3 -> 4). No `show_message`.
- The per-unit cap is checked before anything else: "Cannot place more than N of this unit!" (Speedwagon 3/3, Bulma 1/1 refused).

## UNVERIFIED
- The 2026-10-25 notes in `auto-play.md` (server refused two Speedwagons on one cell, road spots refused) are contradicted by the tests below; those runs had no Goomba loaded but were made through the hub's own placing, so the refusal may have been something else (cap/Unique trait/ground Y). Not re-derived.
- Goomba Place Anywhere switched OFF (same account, new match, plain `spawn_unit` with the raw function): on `_road.7` accepted (leafa 0 -> 1); onto a standing Speedwagon's exact X/Z accepted; onto the leafa that stood on the road at exactly the same spot REFUSED "Cannot place unit here!" (the only position refusal seen); then leafa +4, +2, +1.1, +0.9 studs from a standing leafa all accepted. Leafa hit its cap (6, "(Global)") before 0.5 / 0.2 / 0 could be tried. So the server enforces at most a tiny same-spot/same-type distance, not the road and not the client hitbox overlap; Goomba's toggle only changes the client.
- Server minimum distance (after selling the test leafas, anchor leafa on open ground, offsets in X or Z): 0, 0.2, 0.4, 0.6, 0.7 refused "Cannot place unit here!"; 0.8 and 0.9 accepted. So the server refuses a unit of the same type closer than about 0.75 studs to a standing one (threshold between 0.7 and 0.8, not pinned further). A leafa dropped on the exact X/Z of a standing Speedwagon was accepted earlier, so other unit types are probably exempt (UNVERIFIED: the reverse, Speedwagon/Bulma onto a leafa, hit their caps). Practical rule for a Place Anywhere: stack different units freely, keep >= 0.8 studs between copies of the same unit. Selling works with `sell_unit_ingame(model)` (6 of 6 sold, returned true).
- What Goomba does to switch the client check off (forces `can_place`, hooks `on_place`, edits the hitbox, or sends `spawn_unit` itself). No Goomba constant `PlaceAnywhere` is visible in `getgc`, so its code is probably obfuscated.
- Whether `Bounds` parts (trees, walls) and off-map terrain are accepted by the server.
- Unit-specific refusals (Unique trait) were silent in one test; not retested.

## Implementation
- Wraps `PlacementServiceClient.on_place` (the mouse click binding `ContextActionService "place"` and the mobile Place button both call `u1.on_place()` through the table, so the wrapper sees them). When the toggle is on, a preview that has a unit selected and a ground position (`equipped_unit_uuid`, `p`) gets `can_place = true` before the original runs; the original then sends `spawn_unit`. Wrapper restored on unload. No Goomba code involved, no extra remote.
- Hand-injected wrapper, normal clicks: a leafa placed on the road (hitbox overlaps `_road`, `can_place` was false, forced) and another on top of an Elyssia (1.14 studs from it). A third click 2 s later produced no unit (probably refused by the server, not checked).

- Nudge (user, 2026-10-26): with the toggle on, a click whose position is closer than `PLACE_GAP` (0.85, accepted at 0.8, refused at 0.7) in X/Z to a standing unit with the same `_stats.uuid` is pushed out to that distance (up to 4 passes, in case the push lands inside the next copy). Built-toggle log, before the nudge existed: placing a Speedwagon on a Speedwagon sent 6 calls 0.00-0.05 studs from the first, all refused "Cannot place unit here!"; road placements via the built toggle worked (4 units on `_road`). The nudge algorithm was run against the live units (moved 0.85 from each); the click path with the nudge in place is UNVERIFIED.
- Same-type is judged by owned uuid; two different owned copies of one unit_id are not nudged (UNVERIFIED whether the server's rule is per unit_id or per uuid).

## Open questions
- Hover over an invalid raycast surface (`_donotplace`, wrong hill/ground class) leaves `p` nil, so Place Anywhere does not place there; not needed so far.
- The red range tint on the preview stays red while forcing (cosmetic).
- Not yet tested with the built toggle after a hub reload; `Bounds` parts / off-map still unknown.

## Files touched
`src/gameplay.lua` (default `place_anywhere`, Game tab groupbox "Placement (match only)", wrapper after the `Hub.mode ~= "match"` guard).

## Auto Play use (2026-10-26)
- The ~0.75 stud rule is for default-size units only: a unit with a larger hitbox (Speedwagon radius 3) blocks about 2.1 studs around it, for other unit types as well (21:11 log, `auto-play.md`). Auto Play calls `spawn_unit` itself (no preview), so the client wrapper is not involved; the server rules above are what matters. With `Place Anywhere` on, Auto Play's `Pack Units Tight` skips the road/unit ghost check and packs units 1.0 stud apart (see `auto-play.md`).
