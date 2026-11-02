# Auto Erwin / Wendy / Elfy director

Status: built 2026-10-23 in `src/abilities.lua` (Smart Auto Ability rule "Buff chain"), verified live for Erwin: 100% buff on 4 Commanders once the chain runs. Rules and numbers: see `../game-rules.md` (buff units).

## Built
- Waits for 4 copies (no casts before: early base casts lock targets on a weak buff; user rule). More than 4: only 4 cast.
- On forming, slots (offsets from the cooldown, see the section below; 0 / 2 / 30 / 32 s at a plain 60 s cooldown) go to the copies in the order they become ready; start = earliest time every copy is ready for its slot (otherwise, with period = cooldown, a late copy stays late forever). Next cycle = first cast + max(60, max cooldown of the 4). Polling 0.25 s.
- Copies share model name and `_stats.uuid` (one owned unit); `_SPAWN_UNIT_UUID` attribute identifies a placement, so a sold + replaced copy re-forms the chain.
- Live 2026-10-23 (Namek Act 1, `rec_test_noab`): chain formed at wave 6, "starts in 27.5 s"; casts 95.3 / 97.3 / 125.2 / 127.5, then 155.4 / 157.4 / 185.8 / 187.8, 215.5 / 217.7. Buffed samples on the 4 Commanders: 80/80 per 5 s from 131 s on (75% during the 30 s ramp).
- Macro playback skips recorded ability / auto-toggle steps of units Smart handles.
- **Knife edge (found live 2026-10-25):** buff lasts 30 s and a cast does not renew a unit whose buff has not yet been removed. With a plain 60 s cooldown the pair-2 casts are due exactly at the expiry of the buffs they renew (offset +30 from the first cast), so jitter decides: a cast at 49.5 s, the same instant #19 and #21's buffs went OFF, was ignored for them; #19 stayed bare ~30 s (3 of 4 buffed, ~75%) until the next cycle. Casts that landed 0.1 to 0.3 s after the OFF always worked (periods 60.3 to 60.7 s).
- **Fix:** `holdForExpiry`: a chain cast waits while another copy's buff is about to expire (`onAt + 30 - now < 0.6`) or is past its estimate but still on (up to 1 s past); the cast goes right after it turns off. `onAt` comes from a 0.05 s sampler of `_buffs.damage_buff__physical` (magic for Wendy / Elfy); `buff length` lines in the hub log record each measured buff length to check the 30 s constant.
- **Plain and cursed copies (user, 2026-10-25: support both):** the cycle length is the longest cooldown of the 4 (`max(60, cooldowns)`), read live. Plain 60 s copies have no slack (cycle about 60.3 s, margins 0.1 to 0.3 s, the guard decides); a +SPA% copy (62.27 s) gives about 2.3 s of slack. A mixed group runs at the slowest copy's cycle. UNVERIFIED: a cursed group and a mixed group live.
- **Cursed Leafa group verified live (2026-10-31, dungeon room, 4 Leafa with +SPA, `active_attack_cooldown` 63.70):** 5 full cycles of 63.9 s, pairs cast at 0 / 2.1 s then 30.3 / 32.4 s (the 30.3 s gap before the second pair is a plain 30 s chain; the slack goes to the end of the cycle), every cast accepted. Per copy 3.6 s bare per cycle (about 94% buffed), which is the ceiling for a 63.7 s cooldown with 30 s buffs (60 / 63.7). Probe: an executor loop logging `last_active_cast` and `_buffs.damage_buff__magic` per copy.
- **Refused casts (found 2026-10-31):** `use_active_attack` returned false in bursts (03:28-04:03 and 06:13-06:46 that day: 80 lines, never before 03:28; none in the later rooms). Cause not found (the cooldown stat matched the accepted 63.9 s interval in the verified room). A refused step stalled the whole chain (a retry every 5 s, one 36 s stall seen). Now: the refusal line prints `cd`, seconds since the last cast, `active_queued_or_using` and any active buffs, and a later copy that is ready takes the refused slot ("chain N (swap)"). The swap has not met a refusal live yet; UNVERIFIED.
- Verified live 2026-10-25 (4 plain Commanders): measured buff length 30.02 and 30.00 s (30 s confirmed); with the guard, cycles at 217.6 / 248.2 / 278.7 s all renewed every copy (casts 0.5 s after each OFF, cycle 60.7 to 61.1 s, about 1.5% bare time per copy), where the unguarded cast at exactly the expiry had left one copy bare for 30 s.

## Cursed cooldown (+SPA%): the fixed 0 / 2 / 30 / 32 schedule fails (found and fixed live 2026-11-02)
- **Symptom:** with +SPA% cursed Erwins (cooldown 63.46 s, `_stats.active_attack_cooldown`; another set had 62.27 s) Smart cast every copy on time, yet the buff never climbed: every cast came out at tier 1 or 2 (25% / 56%) and the damage dealer sat at 25%. The `buff_on` payload always says `rate=0.25`; the real tier is not in it. It is reconstructed from who buffed whom and when: `tools/erwin-sim/analyze_run.py` on a log from the monitor below.
- **Cause:** with period = cooldown (63.46 s) the second pair lands about 33 s after the first, after the first pair's buffs (30 s) ran out, so its first caster casts bare each cycle and the ramp resets. Model: the old pattern scores about 24% average buff at 63.46 s (`tools/erwin-sim/margin.py`).
- **Fix (`src/abilities.lua`, `planFor` / `computePlan`):** the offsets are chosen per cooldown instead of fixed. Candidate grid scored by average damage-dealer buff in the model (buffs 30 s, first buff locks, tier from the caster's own buff, cast within 0.3 s of a target's expiry does not renew it), the best 60 re-ranked under expiry margins 0 / 0.3 / 0.6 s and +-0.3 s timing jitter. Computed once per cooldown in a background task (about 1 s), cached, logged as `buff chain plan ... offsets ...`. Cooldown <= 60.5 s keeps the proven 0 / 2 / 30 / 32. A cooldown change by more than 0.25 s re-plans at the end of a cycle. Python reference: `tools/erwin-sim/choose.py` (same output: 63.46 s gives 0 / 6 / 32.5 / 38.5, model 94.5%; 62.27 s: 0 / 6 / 31 / 37, 96.4%; 66 s: 0 / 6 / 35 / 41, 90.9%; 70 s: 85.7%; 80 s: 75%).
- **Live result (GamingBros_YT, 4 Erwins at 63.46 s, Summer run):** after a 2-cycle ramp every cast was 95-100% and the damage dealer (Vegito) was buffed **95% of the time at 100%**, with 1.3-2.4 s gaps, which is the model's ceiling (two 30 s windows per 63.46 s). Before: 25% buff.
- **Ceiling with a curse:** 60 / cooldown (94.5% at 63.46 s); a longer cooldown costs uptime, no schedule recovers it.
- **A purely reactive director (cast when ready and a target is bare) scores about 24%** in the model (`policy.py`): good schedules need deliberate delays.
- **Monitor used (paste into the executor, writes `workspace\Zeno Hub\erwin_run.log`):** log `CAST E<_SPAWN_UNIT_UUID>` when an Erwin's `last_active_cast` changes (poll 0.1 s) and every `buff_on` event of the physical type: `BUFF on <model>(<uuid>) rate=<rate> time=<buff_time> by <attacker uuid>` (server_to_client `buff_on`: target, kind, _, info with `info.attacker_unit`, `info.damage_types.physical.rate`, `info.buff_time`). Then `python tools/erwin-sim/analyze_run.py <log> [damage dealer prefix]`.
- **Not done:** warm-up still takes about 3 cycles (mid-cycle start); staggered placement (place two, cast, place the third, ...) would shorten it. Wendy / Elfy use the same planner (base buffs 30% / 50%): `BUFF_BASE` is 0.25 for all, so their modelled tiers are only approximate. UNVERIFIED live for those.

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

## Verified facts (2026-10-23, live; details in game-tab.md)
- Ability call: `use_active_attack(unitModel)`; readiness via `_stats.last_active_cast` (changes at each cast; compare deltas, not absolute time).
- Observed Nousigi's Smart Auto Ability with 4 Erwins: one cast every ~16.4 s in rotation, ~65.6 s per unit. Our model says that is ~91% buff; an exact-cooldown director (0, 2, 30, 32 or even spacing at 60 s) gets ~100%.
- Normal Auto Ability recasts at ~62.4 s (polling lag ~2.4 s).

## UNVERIFIED
How to read buff remaining time and ability cooldown; the ability remote; whether the caster excludes itself; how +SPA changes the cooldown; money-gated placement timing (800 yen per Erwin).

## Open questions
Does the placement cap of 6 matter for chains of 5 or 6? Is a 5th or 6th buffer worth it (redundancy)?

## Files touched
None. Simulations: `tools/erwin-sim/steady_state.py`, `tools/erwin-sim/opening.py`.
