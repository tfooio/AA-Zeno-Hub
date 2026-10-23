# Lobby tab (roadmap #12)

## Status
Observed in Nousigi, 2026-10-23 (lobby, live, logger). Nothing built.

## Verified remote calls (sent by Nousigi from the executor, args as logged)
| Feature | Call | Notes |
|---|---|---|
| Auto Claim Quest | `redeem_quest("{questUuid}")` | one call per claimable quest, about 1 s apart |
| Auto Accept Daily Mission | `request_claim_dailymission("<missionId>")` | e.g. `"mha 12.0.0_dailymission_dressrosa_daily"` |
| Auto Claim Battlepass | `claim_battlepass_rewards()` | no args |
| Auto Claim Level Milestone | none seen | nothing to claim at the time |
| Auto Gold Shop (items checked: ramen bowl, star fruit) | `buy_gold_shop_item("ramen_xp", "10")` | item id + amount as a **string**; two calls 2 s apart for the same item; the cached profile gold did not update (profile data is stale until refreshed) |
| Auto Equip Best | `unequip_all()` then `equip_unit("{uuid}", "1")`, `"2"`, `"3"`, `"4"` | 1 s between calls; it picked 4 units (replacing the user's hotbar of 3) |
| Equip by script | `equip_unit("{uuid}", "<slot>")` | **ids include the curly braces and the slot is a string**; my earlier attempts without braces did nothing. Restoring the user's hotbar with the same call worked. |
- Unit uuids in the game's own data include braces (`"{6c61b6a8-...}"`), as do quest ids.
- **Auto Summon (Special), Jose (Shining Gem) selected:** `buy_from_banner("EventClover", "gems10")`, sent twice 2 s apart (two 10-pulls for gems; "EventClover" is the Special banner id at that time, "gems10" the purchase option). Summon results and the gem cost were not read (profile gems stayed cached at 7447, so the cached value is stale). Special's unit list has 94 Mythic-style options (lowercase names, e.g. `jose (shining gem)`). Settings also include `Delete Rarity` (auto delete summoned units by rarity; all off, never enabled here).
- Event summon (april2025 banner selected): no call within 30 s. Probably not a current banner (the live event is `april2_event`); nothing was spent. The summon remote and args are UNVERIFIED.

## Settings structure (saved config, see reference/nousigi-config-defaults.json)
- Gold shop: 28 items (alien core, coin bag, cooked fish, curse talisman (I and II), fiend coffee, fruit, jewel pendant, magic stone, magical artifact, mysterious fluid, mystic flower, odd shard, pirate grapes, ramen bowl, sovereign's potion, spirit bean / candy / rod, star fruit in 6 colors, stone pendant, tavern pie, xp potion).
- Auto Open Star: about 32 star types (Academy, Enlightened, Curse, Haunted, ... Super Capsule).
- Summoners: Special, Legacy (about 60 legacy units), Event (`april2025`, `sakamotoevent` offered).
- Misc: Right Click Move / Teleport, Redeem Code, Max Camera Zoom (40 default).

## UNVERIFIED
Summon calls (Special, Legacy, Event), Auto Open Star call, Redeem all Codes (uses web lookup), Level Milestone call, how Nousigi picks "best" units (it chose kento_evolved, kisuke_evolved, poseidon_evolved, kite_evolved_precision; text says rarity, level, then damage).

## Files touched
None. Hotbar was restored to poseidon_evolved, bulma, erwin after the equip test.
