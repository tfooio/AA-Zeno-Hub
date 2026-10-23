# Decisions (2026-10-22 unless noted)

- Hub name: Zeno Hub; repo `AA-Zeno-Hub` (private, https://github.com/tfooio/AA-Zeno-Hub). For the user and friends only, so support per-account configs: `Config\<UserName>\`, auto-loaded by username. Macros and data files are shared.
- UI: Obsidian library (not the note app). Compact: tabs for Macro, Joiners, Auto, Farm Goals, Webhook, Settings; small toggles/dropdowns in groupboxes.
- Structure: loader + modules. Dev mode loads local files; later can load from a hosted URL.
- Build order: basics first (macro record/play, joiners, auto next/retry, webhooks), then complex features. The game revamp is coming; revisit then. Skip Fool's Hunt (rotating out) and dupe features.
- Macro format: stay compatible with Nousigi's JSON (see macro-format.md); add optional fields and new step types.
- Macro UX:
  - Create: type a name, press Create, an empty .json is made. Starting a recording on a non-empty file warns and asks for confirmation.
  - Recording auto-stops and saves at match end, win or loss (also manual stop).
  - Failed step: retry slider 1 to 100, plus Infinite toggle; when exhausted the step is skipped and logged. 0 = never skip (competitor convention).
  - Status bar overlay (draggable, always visible, also during playback): Last action, Next action, and the waiting reason (money, wave time, retry).
  - Macro choice is per mode and map, with a name dropdown when several macros exist for the same map.
  - Playback skips recorded ability steps when Auto Erwin is on.
- Every replay/next teleports (no seamless replay): save state to disk before teleporting, re-inject with queue_on_teleport. Lobby script and match script behave differently (check PlaceId).
- Auto Erwin: two modes, a simple cycle (starts when 4 placed) and a smart mode (starts at 2 placed, re-plans from live state). Needs no stored map positions. Details in features/auto-erwin.md.
- Log every run (placements, money over time, wave reached, drops) from day one; useful for coaching and goal farming later.
- Docs live in this folder (`docs/`); one chat per feature.
- (2026-10-23) Read game data through the game's own `Loader` (`load_data`, `load_client_service`) instead of scraping GUIs; call remotes directly with `InvokeServer` using the args the game's client code uses. Probe output goes to files, since the Potassium MCP console does not capture prints.
