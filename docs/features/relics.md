# Relic farming (roadmap #16)

## Status
Built 2026-10-26 (`src/relics.lua`, Joiner tab "Relic Farm", joiner mode "Relic Farm"). Tested live 2026-10-26: one real craft and one real farm run (see Verified facts). Not tested: a craft chain through `plan()` itself, a full multi-stage cycle, the daily-tries limit running out.

## Goal
Read the craftable relics and their recipes, farm the missing ingredients on the easiest stage, craft, repeat, with no input.

## Design
- Data is read from the game, nothing hand-seeded: `Items` entries with `_craft_type == "Relics"` and a `crafting_recipe` (ingredient = count, `crafting_cost` gold). Targets = relics (`item_group == "Relics"`) that no other recipe uses.
- Craft call: `craft_item(itemId, "craft_relics_ui")` (the second argument is the relic window's `_ui_instance_name`; same call for relics and their materials such as `ingots_steel`). Count with `session.inventory:get_number_of_owned_item(id)` (works for unique items too).
- `Relics.plan()` (lobby, called by the joiner every 3 s while Relic Farm is on): evaluate every relic, craft the ones that are complete, then return a joiner plan `{folder, level, diff, on_join, on_fail}` for the stage to farm. Evaluation: `expand` the recipe against stock (intermediates like ingots are used from stock or crafted from raw materials; owned relics are never counted or used), giving raw items still missing and the crafts in order. Runs estimate = sum of missing / best yield among open stages. Relic with the fewest runs wins (0 = craft now).
- Stage for a relic: the missing item that needs the most runs (bottleneck) is farmed on the stage with the best yield of it; ties (score = yield + 0.1 x other missing items it drops) go to the lower stage. "Open" = unlocked (`Joiner.unlocked`), not blocked by a refused lock (1 h), daily tries left.
- Yield per run, from the stage's `rewards`: weights = `chance`, `_item_multichoice {min,max}` picks k of the listed items, so P(item) = k x chance / sum(chances), amount = (min+max)/2. Kill drops ("Varies" in `_show_rewards`, e.g. `arrancar_mask`) = per-kill `drop_chance.story` x 150 kills (prior). Stages with a `warning_message` (very challenging raids) get a 0.5 win-rate prior. The prior counts as 2 runs and is blended with the real average from the run log (`Data/runs/<user>.jsonl`, losses included), so a stage you keep losing loses its rank.
- Daily raid tries (`_raid_daily_tries`, 3): counted by us per UTC day in `Core.config.relics.tries` when a join succeeds (the game's own counter was not found). If the server refuses the lock the stage is blocked for 1 h.
- Match: `Relics.want_lobby()` makes `Match.finish_chain` go straight to `teleport_back_to_lobby` when the match is the stage this module joined (`cfg.running`, cleared on every lobby load), so the inventory (not readable in a match) is re-read before the next stage is chosen. Costs one lobby load per run. The farm run itself needs Auto Play or a stage macro, set up as for any other stage.
- Options: `Core.config.relics` (hub.json): `cap` (stop at N owned, default 5), `chains` (default off), `want` (relic names to farm, set; empty = all; changed from a skip list on user request 2026-10-26), `tries`. The enable toggle is `Core.config.joiner.relics.enable` so the joiner priority list handles it ("Relic Farm", last by default).
- "Show Plan" button: one line per relic (ready / ~N runs / why not).

## Verified facts (2026-10-26)
- 13 relics: Amplifying Codex (`relic_book`), Kunai, Steel Shiv (`relic_dagger`), Endless Blades (`relic_switchblade`), Infernal Gaze (`eternal_eye`), Mirrorblade (`lostvayne`), 5-Leaf Clover (`asta_clover`), Mermaid Crown (`noelle_crown`), Clover Of The Wind (`yuno_clover`), Miracle Timepiece (`hourglass_relic`), Tear Crown (`bleach_crown`), plus intermediates Tear Blade (`arrancar_blade`, 10 `arrancar_mask`) and Tear Shark Blade (`tier_sword`, 4 blades + 1 ingot). Gold cost 100 to 10,000 each. Item ids of materials are in `Items_RelicMaterials`.
- Sources found in level data (account had all unlocked): `clover_legend_1` (Magic Hills stage 1: fairy wings, circlet, book, yuno blade, ore, leaf, scroll), `clover_legend_2` (horns, skull, tail, book, ore, leaf, scroll), `clover_legend_3` (`devil_heart` 10%, `julius_page` 1 to 2), `bleach_legend_1..5` (`arrancar_mask` kill drops, 3.75% per kill), `kai_planet_level_4` (`relic_shard` 10%), `kai_planet_level_5` (`relic_shard` x1 every clear, 3 tries a day, "very challenging"), `7ds_portal` (`demon_book`, portal item only: no pad, so not farmable yet).
- `craft_item` with too few materials returns nil and changes nothing (tested with `ingots_steel`, 10 of 15 ore).
- Inventory caps (`GameplaySettings`): `relic_shard` 20, `devil_heart` 8, most materials 250 to 1000, `ingots_steel` 100.
- Planner output on the real account: 3 relics ready, Endless Blades / Infernal Gaze to `kai_planet_level_5` (relic shard), Mermaid Crown / 5-Leaf Clover to `clover_legend_2` (Demonic Skull, 1.07/run).

- Real craft (direct `craft_item("relic_book", "craft_relics_ui")`): relic_book 0 to 1, `book_material` 150 to 130, gold -5,000; the client inventory count was already up 0.3 s later, so the confirm loop works.
- Real farm run through the joiner: plan picked `kai_planet_level_5`; pad `_lobbytemplate211` joined and locked Hard, match loaded, Auto Play ran it, 20 waves, win in 814 s (about 13.6 min), 428 kills. `new_items` = `majin_symbol` x23 and `relic_shard` x1 (the guaranteed shard), 75 gems. `game_finished` chain was just `teleport_back_to_lobby` (`want_lobby` works) and the lobby loaded 8 s later.
- The planner re-read the inventory after the run and chose the same stage again (blended yield 0.67/run after one win); the daily counter went to 1 per join.
- Gotcha: turning Relic Farm off by editing `hub.json` on disk does not work while the lobby is about to load (its save overwrites the file, and the joiner starts a run 9 s after load). Use the toggle in the UI; it saves through `Core.save_config`.

## UNVERIFIED
- That Tear Crown's chain does not eat equipped relics (why chains are off by default).
- Whether `_item_multichoice` really picks a random subset (assumed uniform) and whether end-screen `new_items` includes kill drops (the Pure Form shard is a reward, not a kill drop): check after runs on `bleach_legend_*`.
- Behaviour when the 3 daily tries are used up (the code should fall back to `kai_planet_level_4`, 0.1 shard/run); at 13.6 min per run the shard raid gives about 3 shards a day.
- Daily tries reset time (UTC day assumed). `demon_book` supply (28 owned, 5 per Mirrorblade) until a Portal joiner exists.
- Relic crafting on an account with no `relic_shard` source unlocked.

## Open questions / not built
- Portal joiner (for `demon_book`), replay instead of lobby while the target stage is unchanged, a minimum gold reserve, per-relic caps, time per run in the yield score.

## Files touched
`src/relics.lua` (new), `src/joiner.lua` (mode `relics`, `on_join` / `on_fail`, exports `unlocked`), `src/match.lua` (`want_lobby` hook), `loader.lua`.
