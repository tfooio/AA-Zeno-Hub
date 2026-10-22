# Auto Erwin / Wendy / Elfy director

Status: in design (nothing built). Rules and numbers: see `../game-rules.md` (buff units).

## Goal
Automate buff casting so DPS units hold close to 100% buff, with or without a macro, for Erwin (physical), Wendy and Elfy (magic). Each type is an isolated chain with its own planner.

## Design
- Ready- and timestamp-driven director, not a recorded timeline. Reads live state: which buffers are placed, the buff each holds with its expiry, ability readiness.
- Online planner: each decision, simulate forward with the model in `../../tools/erwin-sim/` and pick the next cast time; re-plan whenever reality deviates (placements by the macro, cooldown changes from +SPA).
- Steady state (4 buffers, cooldown 60s): two pairs, casts at 0s, 2s, 30s, 32s, repeat every 60s, about 100% buff. This is what players do by hand.
- Cooldown sweep (4 Erwins): 62s gives about 97%, 66s about 91%, 70s about 86%, 80s about 75%. Shorter than 60s does worse (50s: 60%, 58s: 25%) because the offsets stop lining up with the 30s buff. UNVERIFIED against the real game.
- Opening: placing the buffers staggered (two, cast, third, cast, fourth) reaches about 95% around 31s and 100% around 63s, versus 60s and 90s when all are placed and cast from the start. Score over 240s: 1.88 versus 1.81. Search was heuristic hill climbing, not proven optimal.
- Fewer than 4 buffers only gives the base buff. 4 is the minimum for the full chain.
- Modes:
  - Cycle: toggle; starts when 4 are placed; runs the pair schedule.
  - Smart: starts at 2 placed; reacts to each later placement (macro or manual); no stored map positions needed.
  - Optional later: Burst (hold until a boss is in range), In-range (only when enemies are in range).
- Casting margin: an expired buff counts as buffless; add a small margin before a cast near expiry. Boundary jitter not yet simulated.
- The macro never needs ability steps; playback skips recorded ability steps for units this director covers.
- For no-macro Auto Play only: place Erwins clustered near an auto-detected middle position (all buffers mutually in range, DPS in range of all).

## Verified facts
None yet.

## UNVERIFIED
How to read buff remaining time and ability cooldown; the ability remote; whether the caster excludes itself; how +SPA changes the cooldown; money-gated placement timing (800 yen per Erwin).

## Open questions
Does the placement cap of 6 matter for chains of 5 or 6? Is a 5th or 6th buffer worth it (redundancy)?

## Files touched
None. Simulations: `tools/erwin-sim/steady_state.py`, `tools/erwin-sim/opening.py`.
