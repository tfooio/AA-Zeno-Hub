# Misc, Settings, failsafe, config import/export (roadmap #14)

## Status
Built 2026-10-26 (`src/misc.lua`). Lobby tests below; the match-only parts (Players Join, Walk Around in a match) are not run.

## Goal
Nousigi's Misc and Settings tabs: Teleport to Lobby if Players Join, Walk Around, UI control, Failsafe (Auto Rejoin, Rejoin Ping Freeze), Script Config export / import / reset, Custom UI Colors, Information.

## Design
- Options live in `Core.config.misc` (hub.json): `lobby_on_join`, `walk`, `ui_key`, `ui_button`, `auto_rejoin` (default on), `ping_freeze`.
- **Teleport to Lobby if Players Join** (Misc > Players, match only): every 2 s, any other player not listed in Joiner > Party Player (name or display name, exact or prefix) -> `Misc.rejoin`. We never use matchmaking, so Nousigi's "matchmaking turns this off" does not apply.
- **Walk Around** (Misc > Secure, next to Anti-AFK; the box is `Hub.SecureBox`, made in `src/match.lua`): match only, every 20 to 40 s `Humanoid:MoveTo` a random spot within 10 studs. Runs whenever on (Nousigi limits it to "while Macro / Auto Play runs"; not checked, harmless).
- **Misc.rejoin(reason)**: `TeleportService:Teleport(8304191830)` every 10 s, up to 10 tries, one at a time. The queued loader re-injects the hub in the lobby.
- **Auto Rejoin**: `GuiService.ErrorMessageChanged` with a non-empty message -> rejoin after 3 s. Default on.
- **Rejoin Ping Freeze**: `Stats.Network.ServerStatsItem["Data Ping"]` value unchanged for 120 s -> rejoin. Default off.
- **UI Control**: Toggle UI key picker (`Library.ToggleKeybind = Options.UIKey`, saved as `ui_key`), Display Toggle UI Button (a draggable on-screen button; Obsidian makes its own on mobile).
- **Script Config**: the file is `hub.json`. Export = `{"zeno_config":1,"config":{...}}` without `webhook.url`. Copy to Clipboard (`setclipboard`), Send via Webhook (multipart `.json` attachment to the user's own webhook), Import (JSON or a URL, double-click confirm), Reset (double-click confirm). Import and Reset write `hub.backup.json`, keep the webhook URL, save, then `Hub.reload()` (loader re-runs itself so every module re-reads hub.json). Nousigi's Reset kicks you out of the game; ours reloads the hub.
- **Themes** (Custom UI Colors): Obsidian's own ThemeManager (`ui.lua` loads the addon, `misc.lua` applies it to Settings; themes in `Zeno Hub/Themes`): presets, color editor, save and set-as-default.
- **Information**: version stamp (`Hub.version`, from the Dev mirror's VERSION.txt), mode, and a note that Auto Execute on Teleport is always on (no toggle: the farm depends on it).
- Obsidian's own "Config" section (SaveManager) is removed from Settings: no module saves through it (`Config/<user>/settings` was empty), and hub.json is the real config.

## Verified facts (2026-10-26, lobby, Potassium)
- All options exist; Settings renders (Debug, Information, UI Control, Script Config, Failsafe, Themes); no hub-log errors.
- Export is 6.5 KB, has no webhook URL, covers 10 sections.
- Import of an edited export: backup written, `misc` values replaced, everything else identical, webhook URL kept, hub reloaded itself (log: ui unloaded, loaded). Reset: all sections back to defaults, URL kept, reload. Importing the original export restored hub.json byte-for-key identical.
- `Data Ping` value changes between samples (134, 166, 141 ms), so "unchanged for 2 min" is a usable freeze signal.
- `Misc.rejoin` from the lobby: the teleport started at once and the hub re-injected in the new lobby server 6 s later (queue_on_teleport path).
- `MoveTo` moves the lobby character (7.2 of 8 studs in 3 s).
- Executor has `setclipboard` and `request`, no `getclipboard` (the clipboard text could not be read back; the export function was checked through a stubbed `setclipboard`).
- Test harness note: Obsidian's DoubleClick buttons do not take two `firesignal` clicks, so import and reset were tested through `Hub.Misc.import(text)` / `Hub.Misc.reset()`; the buttons call those.

## UNVERIFIED
- Teleport to Lobby if Players Join and Walk Around inside a match (character exists, MoveTo works there).
- Auto Rejoin on a real kick or disconnect (`ErrorMessageChanged` cannot be triggered from here).
- Rejoin Ping Freeze on a real freeze.
- Send Config via Webhook (no request sent; the multipart body is untested against Discord).
- DoubleClick confirmation by a real mouse click, Display Toggle UI Button, key rebind, theme presets.

## Open questions
- Nousigi's "Display Toggle UI Button (Mobile)" is a PC option here too; fine.
- Not built: Whitelist info (no whitelist), JSON Type / Minify Config (one format only).

## Files touched
`src/misc.lua` (new), `src/ui.lua` (ThemeManager, SaveManager config section removed), `src/match.lua` (`Hub.SecureBox`), `loader.lua` (`Hub.reload`, `Hub.version`, load `misc`), docs.
