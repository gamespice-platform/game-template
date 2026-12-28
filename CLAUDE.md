# GameSpice Game Template

The repository a third-party developer copies to start a game on the platform: a small, complete, playable networked game (Coin Grab), and its README is the guide. It is the organisation's (`gamespice-platform/game-template`), not a game author's, because it is part of the platform's front door.

Read the family [CLAUDE.md](../../CLAUDE.md) first (and the addon index `~/godot/ADDONS.md`: shared code lives in an addon, this template extends it and copies no other game), then gs-game's, gs-net's and gs-server-deploy's own. The reasoning is in [docs/design.md](docs/design.md).

**Every line here is a line a stranger reads before they write their first one.** The other games show what the platform can do; this shows what a game has to do, and nothing else. The budget is small on purpose: anything a newcomer does not need on day one (voice, moderation, bots, art, sound) is left out and named in the README as the next thing to add, rather than shipped half-explained. Accounts are in (sign-in, stats, achievements, leaderboard, store, emotes; README section), wired by the addons with as little code as they allow. Chat is in, because a player must be able to read the server's own lines and run `sm` (self-mute) in every game, this one included ([design](docs/design.md#chat-and-why-it-is-in)).

## Read before

| Read | Before |
| --- | --- |
| [docs/design.md](docs/design.md) | changing any game file, the pack rules, `tools/rename.sh`, or the README's local-server steps |
| [docs/history.md](docs/history.md) | what building it found outside this repository |

## Layout

| Path | What |
| --- | --- |
| `game/tpl_game.gd` | the whole game's rules; movement and collection run natively (gs-sim `GSSimCoinGrab`), as do the client's intent, frame ticks, input packet and the view's drawing (`GSSimCoinClient`); `step` is static and pure (what prediction runs) |
| `game/tpl_arenas.gd` | the maps, as data: id, name, size, coin count, floor; what M lists |
| `game/tpl_workshop.gd`, `provides.json` | Workshop maps, solo only: `accepts` map kind `coin_arena`; a pack map's `scene` is a JSON arena document read into `TplArenas.workshop`, played through `change_arena` |
| `game/tpl_module.gd`, `tpl_server.gd` | the thin `GSGameModule` (plus the arena vote and the M menu's server half) and the server scene |
| `game/tpl_client.gd`, `tpl_view.gd` | the client (settings through `GSMenuSettings`, console through `GSConsoleKit`, chat through GameSpice UI's `GSChatWindow`) and drawing |
| `game/tpl_progress.gd` | the stat, achievement and leaderboard definitions; reports when the server holds a credential |
| `game/tpl_paths.gd` | `rebase()` / `rebase_onto()` for delivery |
| `game/net/` | `tpl_bridge.gd` (the only file naming the game and GameSpice Net), `tpl_link.gd` (the one `@rpc` node), `tpl_command.gd`, `tpl_event.gd`, `tpl_request.gd`, `tpl_player_net.gd` |
| `examples/` | `headless_config`, `headless_workbench`, `headless_rules`, `headless_net`, `headless_pack`, `headless_workshop`, and `suite.gd` (sections and a CHECKS total) |
| `tools/cover_server.tscn`, `tools/render_cover.sh` | a real client on a real server in a second process, rendered under the loading cover and just after it lifts (`screenshots/`, ignored) |
| `tools/shot_workshop.tscn` | renders a solo pack map (`../../tools/screenshot.sh gs-game-template out.png --wait 6 --scene res://tools/shot_workshop.tscn`) |
| `addons.lock`, `tools/sync-lock.sh` | the addon release tags the game builds against (resolve-deps.sh clones them); the same tags as gs-server-deploy's `addons.lock`, so a pack's `requires.json` levels never exceed what the server installs. Run `sync-lock.sh` after gs-server-deploy's lock moves |
| `tools/check.sh`, `tools/rename.sh` | everything, including the rename test; the rename a developer runs first |
| `.gitignore` | the dependency manifest: every `/addons/<name>` line is an addon gs-bootstrap and gs-ci link |

## Running and testing

```bash
tools/check.sh                                                 # every suite, the pack rules, the rename test
godot --headless --path . res://examples/headless_rules.tscn   # the rules
godot --headless --path . res://examples/headless_net.tscn     # server + client over a socket
godot --headless --path . res://examples/headless_pack.tscn    # the pack rules
../../tools/screenshot.sh gs-game-template out.png --wait 6   # look at it
```

Every suite shares `examples/suite.gd`: sections entered against sections completed, and a CHECKS total, because a script error aborts a section silently. GameSpice Server Deploy's `template_client` is the only place it runs mounted, and it packages this repository's HEAD.

## The games' game.sh is generated

`tools/game.sh.in` is the one template of every game's `game.sh` (play, online, server, test, soak, suites, shot); a game keeps a `game.conf` (name, pack, extra packs, suite list, `FEATURES` such as `soak weapon_art suite_timeouts netchaos tool_checks min_timeouts ui_checks suite_args content_links gitignore_optional visual perf`) and runs `../gs-game-template/tools/gen-game-sh.py .` to write `game.sh`, committed as before (hv and gpu.sh offload need the file in the checkout). `gen-game-sh.py --check .` fails when `game.sh` is not what template plus conf produce. `tools/check-games.sh` runs that check across every sibling game with a `game.conf` (run it after any template change). Per-game settings live in `game.conf`, never in a hand-edited `game.sh`: `SUITES`, `PACK`, `EXTRA_PACKS`, `MIN_TIMEOUTS`, `SUITE_SHARDS`, `FIXED_FPS`, `UI_CHECKS`, `TIMEOUT_NOTE`, and for `./game.sh defs` the `defs` feature with `DEFS_ACH`/`DEFS_LB`. Also `fixed_fps`, `mobile_pack`, `gitignore_noglob`, `defs`, `perf_gate` (with `PERF_GAME`), `pack_paths`, and `gd_perf_lint`, which the generator turns on by itself when the game has `tools/gd_perf_lint.py` (the launcher of gs-ci's `check-gd-perf.py`) and its `ci/efficiency/gd-perf.tsv` baseline: a full `test` then fails on a new or worse GDScript perf site, and a game without them gets no step. A change to the shared logic goes in `game.sh.in` once, then each game regenerates. `tools/test_gen_game_sh.py` is the generator's selftest (every feature block renders and parses; suite args, raised limits, content-link check, optional addons, UI checks and the visual/perf commands run against a fake godot); CI runs it. A new feature is an `#@if` block in the template plus a name in the generator's `FEATURES`, and must leave every converted game's `--check` passing.

## Rules that bite

- No hard caps in `TplConfig`: an `@export_range` has a floor and `"or_greater"`, never an upper bound unless the number is a unit (a fraction, a percentage); a value below the floor is refused by the cvar, never clamped, and `headless_config` fails on a capped field. Regenerate the shipped yml with `addons/gs_game/qa/gs_game_cfg_templates.gd`.

- Keep it small: a feature a newcomer does not need on day one goes in the README as a next step, not in the code.
- No `class_name`; every `res://` string naming the game's own files through `TplPaths.rebase()`; `extends`/`preload`/scene paths relative. [design](docs/design.md#the-pack-rules-enforced-in-three-places)
- Per-tick, per-player code is Rust, never GDScript: this template's is gs-sim's `GSSimCoinGrab` (one call for all players) and `GSSimCoinClient` (the client's frame, input and drawing), no GDScript twin; only the HUD stays script. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- `TplGame.step` is pure; nothing that differs between machines may reach it, and the client predicts with the decoded input. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- A player this machine simulates (your own connected, everybody offline) is drawn at `Player.drawn_position(alpha)`, between its last two ticks; connected the alpha is the clock's `render_alpha` (by name), not the engine's fraction. Anything new that moves once a tick and is drawn gets the same. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- Every input packet carries the last `INPUT_COPIES` commands; the server skips copies at or below `last_consumed_tick`. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- Nothing is sent to a client before its READY. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- Read keys with `Input.is_physical_key_pressed`: `project.godot`'s input map does not travel in a pack. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- `_intent` returns zero while the chat box is open, before the steer hook: keys are polled, and a focused line does not stop that. [design](docs/design.md#chat-and-why-it-is-in)
- Chat goes through `GSClientLink.send_chat` and comes back on `chat_received`; never draw a line on send, and never send `!sm`/`/sm` (the box runs them). [design](docs/design.md#chat-and-why-it-is-in)
- Every arena fits inside `TplGame.ARENA`, the range positions are sent in; arena ids are the wire (the ARENA event names one). The server sends ARENA before COINS, on admit and on every change. [design](docs/design.md#arenas-and-the-m-menu)
- M is GameSpice Menu's `use_maps` on the client and GameSpice Vote's map menu on the server; who may change directly is `sv_map_menu_flag` (`generic`, staff, by default), everybody else gets a vote. Change the arena only through `TplGame.change_arena`, which the menu, the vote and solo all call. [design](docs/design.md#arenas-and-the-m-menu)
- **Map packs are downloaded, never built in.** A game with its own map pack declares `gamespice/maps/packs` in `project.godot` and reads the folders with `GSGameMapPacks.follow()` when offline ([gs-game docs/map-packs.md](../gs-game/docs/map-packs.md)); the server side reads `GSGameContent.map_dirs`. Coin Grab has no pack, so neither is wired here.
- **Workshop maps are solo only.** The client calls `TplWorkshop.follow()` offline; a server never does, so the vote and the online M list stay `TplArenas.LIST` (ids are the wire). `TplWorkshop.accepted()` equals `provides.json`'s `map_kinds`; `headless_workshop` compares them.
- **Still loading.** `TplGame.collect` asks `can_be_harmed(player_id)` first, the one choke point; the module assigns `harm_gate = can_be_harmed` on a server only (offline nobody loads). Anything new that hurts or takes from a player asks the same, and `headless_net` fails if `collect` stops asking. The client must not replace `platform.gate.cover` without freeing the stock one (it does not).
- **A game with maps takes dropped maps through `GSMapDropIntake` and refuses unsupported drops out loud.** That covers a file or folder dropped on the window, dropped on the executable, or named with `--map-path=`; the intake comes from gs-map API 26 or later. Register one acceptor per kind the game can load. It returns `{}` for "not mine", and the intake then says what the game takes. Otherwise it returns `{added, errors}`. Gate the hookup at runtime so that older gs-map builds still run. Take the game's own config flags out of the arguments before looking for paths, so that a folder passed as a flag's value is not read as a drop. Models: PLAYLOT `game/client/playlot_map_drop.gd`, hide-n-seek `game/hs_map_drop.gd`, and each game's `headless_mapdrop`.
  ```gdscript
  if GSAddonApi.build_level("gs_map") >= 26 and ResourceLoader.exists(INTAKE):
      var intake: Node = load(INTAKE).new()  # INTAKE = "res://addons/gs_map/core/gs_map_drop_intake.gd"
      intake.call(&"add_acceptor", "a <game> map (.json) or a folder of them", func(path: String, into: String) -> Dictionary:
          return {} if not _is_mine(path) else _add(path, into))  # {} = refused out loud
      intake.connect(&"handled", func(r: Dictionary) -> void: _say(r))  # added names and errors
      add_child(intake)  # watches the window itself
      (func() -> void: intake.call(&"handle", <paths from GSMapDropIntake.paths_in_args>, "command line")).call_deferred()
  ```
- RPC methods are named `_rpc_*`, never a Node virtual. [design](docs/design.md#the-shape-and-why-each-piece-is-the-one-it-is)
- The HUD is a full-rect root Control the menu themes and scales (`settings.menu.follow_hud(root, accent)`, by name); put everything the HUD draws under it, and give your accent as a Theme rather than colouring Labels by hand.
- Commit before trusting GameSpice Server Deploy's `template_client`: it packages HEAD. [design](docs/design.md#the-pack-rules-enforced-in-three-places)
- `tools/rename.sh` leaves Markdown alone and refuses a repository name the site cannot use as a pack id; `tools/check.sh` must keep the survivor check. [design](docs/design.md#the-rename)
- Every export preset keeps `cfg/*` in `include_filter` (`export_presets.example.cfg` has it; copy it to `export_presets.cfg`). Exports drop `.yml`, so without it the addons' `cfg/addon/*/*.yml` defaults vanish from a build and nothing errors. gs-ci's `check-export-filter.sh` fails a repository without it. Web presets also need `*.html`; add `sounds/ambience/*.json` when the game ships a GSAmbience set (moods.json is not a resource).
- Add an addon only by adding its `/addons/<name>` line to `.gitignore` and using it; a pack is checked against the addons it names.
- `project.godot` carries no comments: the editor drops them, and any key left at its default, the first time it saves the file, so the reasons live here. The renderer is `gl_compatibility` because the client shell a published game is mounted into is, a browser being one of its targets. Nothing in that file travels in a pack (not the renderer, the input map or the gravity), so anything the game depends on at runtime is set from code. `[importer_defaults]` keeps new textures at `detect_3d/compress_to=0`, so the editor never re-imports one VRAM-compressed on a first open and leaves the checkout dirty.

## Not here yet

- **Voice, moderation and chat channels of the game's own.** `GSGameServices` is the way (mg-buses-from-hell's `bfh_services.gd` is the short example), with `send_chat`/`send_voice` on the bridge. Chat itself is in, through GameSpice Server's own chat manager; routing it through the game is the step for team or proximity channels.
- **An exit probe.** The family's `dedicated` suites re-run themselves in a second process to catch "leaked at exit"; add it when the game grows.
- **The site half of the README is described, not run here.** Sections 8 and 9 follow website-city's `publish_release.ts` and `pack-id.ts`, and a server installing `someone/gs-game-template` from a site-shaped local origin was run end to end; a release published through the real site has not been verified from this repository.
