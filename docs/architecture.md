# Architecture (core built 2026-10-23, see features/core.md)

## Folders
- Source: this repo. Runtime data: `workspace\Zeno Hub\`
  - `Macro\AnimeAdventures\*.json` (shared macros)
  - `Config\<UserName>\` (per-account config via Obsidian's SaveManager)
  - `Data\` (recipes, drop sources, unit data dumps)
  - `Logs\` (run logs)
- Create folders one level at a time (makefolder is often not recursive).

## Modules (planned)
Built: `loader.lua`, `src/core.lua` (fs, config, log, events), `src/game.lua` (read helper), `src/ui.lua`.
`loader` plus `core` (fs, config, log, events), `game` (remotes, wave, units, money), `macro` (format, recorder, player), `ability` (buff director), `joiners/*`, `goals/planner`, `webhook`, `ui`.

## Lobby vs match
The loader checks the PlaceId. Lobby: joiners, goal planner, shops, summons. Match: macro player, buff director, status bar, webhooks. Every replay/next teleports, so: save session and goal state to disk before teleporting, re-inject with `queue_on_teleport`, resume from the file. Keep module load fast (it repeats every run).

## Goal farming (later)
Data tables (recipes, drop sources) in `Data\`; inventory reader; goal queue expands recipes, subtracts owned, picks a source mode and macro; re-reads inventory after every run; state persisted across teleports. Data seeded from the Anime Adventures wiki, then checked against the game.

## Required discovery before coding
See the end of game-rules.md.
