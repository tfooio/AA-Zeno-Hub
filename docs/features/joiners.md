# Joiners (roadmap #8, #13)

## Status
Built 2026-10-23 (`src/joiner.lua`): World, Legend, Raid, Infinity Mansion, Challenge, Daily Challenge, Joiner Cooldown, user-set Priority. Each joiner verified live (joined the right level). Dungeon Run: see [dungeon.md](dungeon.md). Portal built 2026-11-02 (see below). Not built: Holiday Hunt, Dungeon (Cursed Womb), Assassin Contract (roadmap #13), matchmaking options.

## Built (ours)
- Options in `Core.config.joiner` (hub.json). Lobby loop: after Joiner Cooldown, every 3 s try enabled joiners in **Priority** order (6 dropdowns "Priority 1..6"; a mode missing from the order is filled into an empty slot / the end at load). A joiner that started a match is not retried for 60 s.
- Pad modes: free pad = `Owner` nil and not `Teleporting`; `request_join_lobby`, then for owner-picked pads `request_lock_level(pad, level, true, diff)` + `request_start_game`; if still in the lobby 20 s later, `request_leave_lobby`.
- **Challenge / Daily pads ignore `request_start_game`** (tested: no teleport). Join only and wait for the pad timer (~35 s here); leave if no teleport in 90 s.
- Lists come from game data: `Worlds` (`legend_stage`, `raid_world`, else story; `levels["1".."6"] = {id}`, `infinite.id`), ordered by `WorldLevelOrder.WORLD_ORDER / LEGEND_WORLD_ORDER / RAID_WORLD_ORDER` (same order as Nousigi).
- Locks: `ProgressionServiceCore.check_if_unlocked_level(profile.level_data, id)`, `check_if_unlocked_difficulty(level_data, id, "Hard")`. Join Highest = unlocked story level with the highest `story_world_rank`, `story_level_rank` (here `shibuya_level_6`).
- Challenge: `get_normal_challenge()` returns `current_uuid`, `current_challenge`, `current_level_id`, `current_reward._show_rewards[i].params.item_id` (e.g. `StarFruitPink`). Select Reward (multi, empty = any) matches those ids. Each challenge uuid is tried once (shortcut, no retry after a loss). Daily: `get_daily_challenge().current_level._override_random_seed` is used as its id, tried once.
- Infinity Mansion: no pad. `request_start_infinite_tower(floor, "Normal"|"Hard")` (from the game's start button) with `profile.level_data.infinite_tower.floor_reached` (301 here). Match `_gamemode = "infinite_tower"`, `LevelData.id` is nil.
- Verified live 2026-10-23: World `namek_level_1` Normal, Raid `morioh_level_1` Hard, Legend `jojo_legend_1` Hard (place 14229762361), Challenge `namek_level_2` double_cost, Daily `__DAILY_CHALLENGE`, Mansion room 301; World + Raid both on with Raid at Priority 1 joined Raid.

## Portal joiner (built 2026-11-02, `modes.portal` in `src/joiner.lua`)
- Flow, verified live with the Divine Treasure Portal: `use_portal(itemUuid, {friends_only = true})` (the inventory "Open" button's call; no pad argument) -> the server gives a free `_PORTALS.Lobbies` pad to us (`Owner` = us, `PortalReady` true, `Level` e.g. `shibuya_portal_megumi2`, Timer 69) -> `request_start_game(padName)` teleports to place `14229762361` about 1 s later. Whole thing from toggle to Auto Play running: about 5 s.
- Options: `Core.config.joiner.portal = {enable, portals = {displayName = true}}`; Select Portal is a multi dropdown of every `Items` entry with `item_group == "Portals"` and `usage.type == "open_portal"`. Mode name "Portal" in the Priority list. First inventory copy of a selected portal with tries left is used.
- Each open costs one try: `_unique_item_data._portal_tries` of `_portal_max_tries` (3 for most portals, 99 for Divine Treasure; an item at its max is skipped). A pad that is already ours and ready is reused, so a refused start never spends a second try.
- Portal match LevelData: `_is_map_or_portal_level`, `_gamemode = "raid"`, `_portal_map_item_uuid` = the item uuid, `_override_infinite_bound_waves = 30`, Hard. Match flow excludes portals from Next/Replay (needs a pick UI), so the chain goes to Lobby and the joiner opens the next portal.
- **Pick Next Portal at match end (2026-11-02, verified live):** the game's end screen asks the host to pick a portal; the call is `set_game_finished_vote("replay", {item_uuid = portalUuid})`. `Joiner.next_portal()` (used by `Match.finish_chain` when the Replay toggle is on) returns the first portal from Select Portal that passes the game's own `LevelServiceCore.is_valid_replay_portal_item(session, uuid)`: same `portal_group` as the running portal (Shibuya group = only Divine Treasure here) and tries left. No valid pick = falls to Lobby, where the joiner opens a portal. Forced a loss with `vote_lose_game`: chain logged "portal replay: Divine Treasure Portal", `finish set_game_finished_vote replay`, and the client teleported straight into a new match (about 6 s, no lobby visit). Needs Replay on; only the host (we always are) can pick. In a match the profile is read from the GUI services' session (`GUIService.hover_info_ui.session`), since `Game.profile()` is nil there.
- Inventory here: Puppet x22, Eclipse x23, Noble x9, Deception x4, Sky x3, Demon Leader's x63, Divine Treasure x1 (tries 1 of 99 before the test).

## Goal
Join each mode from the lobby with no input, matching Nousigi's Joiner tab.

## Observed behavior (Nousigi, behavior only)
- **World Joiner (Planet Greenie, Act 1, Normal):** after the toggle, about 30 s passed before anything happened (not the "Joiner Cooldown", which was 0; reason unknown). Then:
  1. `request_join_lobby("_lobbytemplategreen1")`: the first free story pad.
  2. `request_lock_level("_lobbytemplategreen1", "namek_level_1", true, "Normal")`: **friendsOnly = true**.
  3. **No `request_start_game`.** The pad timer ran out (about 70 s) and the game started the match by itself, so an unstarted pad auto-starts (answers the old UNVERIFIED in remotes.md).
- **Select World** lists display names (e.g. "planet greenie", 22 worlds); **Select Act** appears after a world is chosen: act 1 to act 6 and infinite.
- **Daily Challenge (matchmaking):** one call, `request_matchmaking("__DAILY_CHALLENGE")`. It teleports to place **`14229762361`**. **Correction (2026-10-23):** that place is a real *match* place used by non-story modes (the Legend stage ran there too; it has the match UI), not a matchmaking holding place. Story matches use `14229839966`; the lobby is `8304191830`. When the client looked "stuck" it was probably waiting for other players or in a running challenge; `leave_matchmaking()` and `teleport_back_to_lobby()` did not move it out during that wait (UNVERIFIED why).
- **The game UI has a captcha template for matchmaking** ("Please enter this text to enter Matchmaking"); whether it appears in practice is UNVERIFIED (the elements I read may be hidden templates). We do not bypass or complete captchas. Pad-based (solo) joiners are unaffected.
- **Challenge Joiner:** joins only when the selected **reward and world match the current challenge** on the pads. With reward `star fruit` + world `sand village` (current pads: `naruto_level_4`, challenge `tank_enemies`, reward key `challengemain`) the only call was `request_join_lobby("_lobbytemplate316")`: no `request_lock_level`, because challenge pads are preset by the server. So Nousigi's "star fruit" = reward key `challengemain` (assumed). Other rewards did not join. World select is multi-select (22 worlds); reward select is single.
- **Holiday Hunt (Join Solo):** only `request_join_lobby("_lobbytemplate_event3")` (preset event pad). Needs `Select Event` = `april2_event`.
- **Infinity Mansion:** toggle alone did nothing in 60 s (maybe needs more settings or the mansion is locked; UNVERIFIED).
- **Raid Joiner (works):** saved settings are single-select (World "Strange Town", Level "Level 1"). Calls, 1 s apart: `request_join_lobby("_lobbytemplate211")`, `request_lock_level("_lobbytemplate211", "morioh_level_1", true, "Hard")`, `request_start_game("_lobbytemplate211")`. So Raid **does** call `request_start_game` right after the lock (the World joiner did not). Raids always use difficulty `"Hard"`. The first raid world I tried, Ant Kingdom (Midnight), is progress-locked on this account, which is why the first attempt did nothing. Raid acts unlock in order ("Complete previous raid stages to unlock this stage"); only unlocked levels can be joined.
- **Legend Joiner (works with Space Center, Stage 1):** calls: `request_join_lobby("_lobbytemplategreen1")`, then `request_lock_level("_lobbytemplategreen1", "jojo_legend_1", true, "Hard")`; the client then teleported into the stage. A `request_start_game` is probably sent right after (like Raid) but the log buffer was lost in the teleport, so it is UNVERIFIED. Legend is Hard only; level id pattern `<world>_legend_<stage>`. Worlds and stages are progress-locked like raids. The earlier attempt with Magic Hills (Elf Invasion) did not join in 70 s (UNVERIFIED why).
- **Legend and Raid joiners (earlier note):** each section has its own "Select World" plus "Select Stage" (Legend: 8 worlds, stages 1 to 3) or "Select Level" (Raid: 10 worlds, levels). Dropdown options appear only after the dropdown is opened, and the stage/level list only after a world is picked. With the first world + stage 1 / level 1 selected neither joined within 70 s (UNVERIFIED why: maybe locked on this account, or needs Hard Mode / more selections).
- Legend worlds: magic hills (elf invasion), spirit invasion, space center, fabled kingdom (generals), ruined city (midnight), virtual dungeon (bosses), dungeon throne, rain village. Raid worlds: ant kingdom (midnight), sacred planet, strange town, ruined city (the menace), cursed festival, future city (tyrant's invasion), storm hideout, future city, nightmare train, sand village.
- All Nousigi selects here (worlds, stages) behave as option lists that toggle on click.
- Choice lists (from the UI): Challenge rewards = star remnant, star fruit (plain, green, red, pink, blue, rainbow); Holiday Hunt event = `april2_event`; portals = 28 names (alien king's portal ... wish city portal). Full defaults in `reference/nousigi-config-defaults.json`.

## Our design notes
- Pad joiners: `request_join_lobby(pad)` then `request_lock_level(pad, levelId, friendsOnly, difficulty)`; either call `request_start_game(pad)` (start sooner) or let the timer run.
- Prefer solo/pad paths; avoid matchmaking unless the captcha question is settled by the user.

## UNVERIFIED
- Why the 30 s delay before the first call.
- How to leave the matchmaking place from the executor (the user can leave it by hand).
- Legend and Raid join calls (not triggered), Infinity Mansion, Dungeon (Cursed Womb key), Portal, Assassin Contract, Dungeon Run.

## Probe helpers (not in repo)
`workspace\Zeno Hub\nous_helpers.lua` (click toggles, pick dropdown options, set sliders), `rspy.lua` (remote logger).
