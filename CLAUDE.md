# AA Zeno Hub (Anime Adventures)

Private Roblox script hub for Anime Adventures. Luau, Obsidian UI library, loader + modules.
Repo: https://github.com/tfooio/AA-Zeno-Hub (private). Planning is documented in `docs/`.
**Read `docs/index.md` first**, then only the notes for the feature you are working on.

## Working rules
- One chat = one feature. Read `docs/index.md`, `docs/decisions.md`, and `docs/features/<feature>.md` (create it from the template below if missing). Do not read everything.
- Game facts and rules live in `docs/game-rules.md`. Never guess a remote name, game path or number: if it is not in the docs, mark it `UNVERIFIED` and say how to check it (executor discovery).
- Before ending a chat: update the feature note (status, what was verified, open questions), add any new decision to `docs/decisions.md`, and update the status line in `docs/roadmap.md`.
- Keep notes short: rules and decisions, not conversation logs.
- Never commit webhook URLs, tokens or per-account config.

## Feature note template (`docs/features/<name>.md`)
Status / Goal / Design / Verified facts / UNVERIFIED / Open questions / Files touched

## Paths
- Source (this folder): `C:\Users\tyfoo\AppData\Local\Potassium\scripts\AnimeAdventures`
- Runtime data (written by the script via the executor): `workspace\Zeno Hub\` (Macro\AnimeAdventures\, Config\<UserName>\, Data\, Logs\)
