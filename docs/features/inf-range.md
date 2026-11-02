# Inf Range (tab "Inf Range", `src/infrange.lua`)

## Status
Version 1 built and tested live 2026-11-02 (Haunted Academy Infinite Hard). Research and the competitor comparison are in `competitor-ideas.md`.

## Goal
Competitor parity with Carti Hub's Infinite Range, plus our own strategy ("Maximized"). The user's words: it is not infinite range, it is **follow enemy**: the unit is moved to an enemy and only attacks when an enemy is inside its **original** range; the AOE then lands where the unit was moved.

## Design
- Pure client side: `unit:PivotTo(...)` every `RenderStepped` for each selected unit; targets are recomputed at 10 Hz (`think`). No remote is called. The original pivot is kept per unit and restored when the feature is off, the unit is deselected, or the hub unloads.
- Units: hotbar slots chosen in the `Units` multi dropdown (`Slot 1..6`); every placed copy of that unit that is ours (`_stats.player == LocalPlayer`, `_stats.id` matched to the hotbar through the GUIService session).
- Modes (`cfg.mode`): **Follow Enemy**, **Follow Player** (stands on the player's position), **Follow Cursor** (mouse ray onto the map), **Set Position** (a spot you clicked per slot: pick the slot, press `Set Position`, click the map; stored in `cfg.pos[slot]`).
- Follow Enemy only moves a unit while an enemy (tag `pve_units`) is within the unit's `_stats.range` of its **placed** spot, otherwise it stays home. Circle AOE units are not moved (user: does not work on them).
- Strategy per AOE type (`cfg.full / cone / line`): **Maximized** = the spot (an enemy position or the midpoint between an enemy and the front one) that covers the most enemies within the unit's range while still covering the enemy closest to the base (user's design); **Closest to base** = stand `Distance From Mob` studs (default 3.5) beside that enemy. "Closest to base" = smallest distance to a lane's `final` part (`_BASES.pve.LANES.<n>.final`). Maximized treats every shape as a circle of the unit's range around the spot (cone and line direction is not modelled yet).
- AOE shape of a unit: the game's attack data `Game.data("Attacks")[_stats.primary_attack].aoe[i].aoe_type.type`: `full_aoe` (full), `cone`, `straight` (line), `target_aoe_circ` (circle). Rukia's attack ids (`rukia_bankai:*`) are not in that table, so her shape is unknown and she uses the Full AOE strategy.
- Config: `Core.config.infrange` (hub.json): `enable, mode, slots, dist, full, cone, line, pos`.

## Verified facts (live)
- Tab builds (lobby and match), settings persist, module restores units when switched off (back to 0.0 studs from the placed spot).
- Follow Player, Follow Cursor and Set Position put the unit exactly on the target (0.0 studs XZ error in the test); switching off returns it to its placed spot.
- Follow Enemy with a Rukia: while displaced, damage landed from the moved spot (event log in `competitor-ideas.md`); in the controlled run of the prototype Rukia dealt 1.66x (1.49x per-hit-normalised) more damage with the loop on (8 windows, ABBA); in the module's own run, 105k vs 42k Rukia damage ON vs OFF (4 windows each).
- The status label reads, for example, `Follow Enemy: 3 unit(s) selected, 0 moving, 0 with an enemy in range`.

## UNVERIFIED
- Your stricter test (a Rukia whose real range covers only a sliver of the path kills enemies that are outside her real range): not measured. Two attempts: health-drop tracking saw nothing because she one-shots enemies; kill-position tracking got no Rukia kills in waves 15 to 21 (other units killed first). Needs a lineup of Rukia + farms only at a moment when enemies reach her.
- Maximized vs Closest to base: both compile and run, but I did not compare their damage. The enemy modes were not seen moving in the last run (no enemies reached the placed Rukia).
- Cone and line direction (Maximized uses a circle), Rukia's AOE shape per level, other units, Hard-only maps, multiplayer, mobile (cursor and click-to-set use the mouse).
- Why the server accepts the displaced position (no remote was seen).

## Open questions
- Where do cone / line units need to face (the unit's look direction is not changed)?
- Should Follow Player / Cursor also respect "an enemy must be in the original range"? (Not required by the game; not applied.)

## Files touched
`src/infrange.lua` (new), `src/ui.lua` (tab), `loader.lua` (module entry), docs.
