# Dungeon Run

Status: discovery not started (2026-10-25). Nothing built.

## Goal
Dungeon Run automation: Auto Join Dungeon Run, Auto Start Dungeon, room pick priority, Auto Buy Dungeon Shop, Auto Accept / Decline Shrine curse, Open All Chests after depth. Roadmap #13 (Dungeon Run part); Nousigi has the same options (`reference/nousigi-ui-dump.txt` "Dungeon Run Joiner").

## Design
Rebuild from the game's own client code and remotes, not from the friend's script (it is MoonSec V3, 349 KB, unreadable). The friend's config is used only as a spec of the options and the ids the game uses.

## Friend's config (pasted by the user, 2026-10-25) - UNVERIFIED ids until seen in game data
- `Priority Item Join Dungeon` (room pick priority, first = best): bossfinal, chestopen, treasure_gold, shop, shrine, treasure, money, Curse
- `Shrine.Accept`: _curse_explode, _curse_shop, _curse_money, _curse_shield, _curse_health, _curse_super_armored, _curse_super_chaos, _curse_super_explode, _curse_super_speed
- `Shrine.Deny`: _curse_super_health, _curse_speed, _curse_super_burst, _curse_regen, _curse_super_regen, _curse_random, _curse_fly
- `Shop.Buy Priority` (first = best): gold_branch, gold_mask, gold_shroom, genie_lamp, tome, belt, mage_coat, hook, hook2, icebane, hammer_legendary, moon_fragment, philospher_stone, scythe, stormbringer, sword1, sword2, sword3, boots, bow3, bow_legendary, celestial_blade, chest_mock_item, cloak, bow1, bow2, deathcap, fire_axe, frost_axe
- `Shop.Ignored Buy`: axe, axe_legendary
- Loader: `loadstring(game:HttpGet(".../Bocchi-World/Bocchi-Main/.../dugeon.lua"))()` after `wait(5)` + game loaded.

## Verified facts
- `LevelData._dungeon` flag is how `Game.stage` detects "Dungeon Run" (src/game.lua, from flags, not tested in a run).
- Remotes seen in code, not tested: `select_roguelike_option(option)`, `dungeon_enter_room(choice_str)`, `load_team_loadout(key)` (see remotes.md).
- `_DUNGEONS.Lobbies` has `_lobbytemplate_event222` Level=`jjk_finger` = Cursed Womb key lobby, a different thing from Dungeon Run.
- Auto Next / Replay skip dungeons (src/match.lua), they need a pick UI.

## UNVERIFIED / to check by executor discovery
- Dungeon Run entry: lobby pad, remote, cost (key/ticket?).
- Room ids on the 3-choice screen, and whether they match the friend's names (bossfinal, chestopen, treasure_gold, ...).
- Shrine curse ids and shop item ids vs the game's data (find via `Loader` `load_data`, readable client scripts, remote spy during a manual run).
- Which remote accepts/declines a shrine, buys a shop item, opens a chest; what costs a heart.
- Whether units must be placed in the dungeon (macro) or it is another combat model.

## Open questions
See the chat of 2026-10-25 (Dungeon Run vs Cursed Womb, how the dungeon is played, test account access).

## Files touched
None yet (this note only).
