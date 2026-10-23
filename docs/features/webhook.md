# Webhook (roadmap #4)

## Status
Done 2026-10-23. Test button and real match end delivered live (Discord 204).

## Goal
Discord embed per match (result, rewards, drops), URL per account, test button.

## Design
- `src/webhook.lua`, loaded after `runlog`. Subscribes to `Core.on("run_finished", rec)`; posts in a `task.spawn` so it does not delay match.lua's next/replay.
- Settings in `Core.config.webhook = {url, enabled}` (`Config\<UserName>\hub.json`), not SaveManager, so they apply after every teleport. Enabled defaults to off.
- Webhook tab, "Discord" groupbox: URL input (Enter to save; only `https://…discord….com/api/webhooks/…` accepted), "Send after each match" toggle, "Send test" button (notifies result).
- HTTP via executor `request` (fallbacks `http_request`, `syn.request`, `http.request`). The URL is never logged.
- Embed: title `Victory|Defeat - <name> (<map>)`, green/red; fields Mode/difficulty, Waves, Time (m:ss), Kills, Damage, First clear, Rewards (gems, gold, xp, non-zero resources), Drops (`id xN` from `item_id`/`unit_id`/`id`/`name`, else JSON). Footer = username, timestamp = record date.
- `Hub.Webhook.send(payload)` → `ok, status` and `Hub.Webhook.embed(rec)` are reusable (e.g. for later goal alerts).

## Verified facts
- Potassium has `request`; Discord returns 204 for test and match embeds.
- Embed built from the logged raid win renders the `new_items` drop as `capsule_demonslayerraid x1`.

## UNVERIFIED
- Unit drop rendering (`new_units` entry shape unknown; falls back to JSON text).

## Open questions
- Ping on rare drops / per-mode filters: not built, add when asked.

## Files touched
`src/webhook.lua`, `loader.lua`.
