extends GSGameModule

const TplArenas := preload("tpl_arenas.gd")
const TplBridge := preload("net/tpl_bridge.gd")
const TplGame := preload("tpl_game.gd")
const TplPaths := preload("tpl_paths.gd")
const TplProgress := preload("tpl_progress.gd")

## This game, as a module a dedicated server loads (`module:` in game.yml).
## What every server game repeats is [GSGameModule]'s; what is left is this game's.
## No `class_name`: a delivered pack's class names are never registered in the host.

## The players' say over the arena: gs-vote's director, whose commands include the map
## menu's server half. See [method _build_map_menu].
var director: GSVoteDirector = null
var vote_commands: GSVoteCommands = null

## GameSpice Workbench over the config; the players never see it.
var workbench: GSGameWorkbench = null

## Stats, achievements and the leaderboard. See tpl_progress.gd.
var progress: TplProgress = null

## player id -> the score last counted, so only what was just collected is added.
var _counted: Dictionary = {}

## Connected to the server, which outlives this module, so it is let go in [method _game_unload].
var _on_left: Callable = Callable()


## For a server that has this game in its own project rather than in a pack: the suites, and a
## server run straight from this repository. A deployed server reads game.yml instead.
static func game_descriptor() -> GSGameDescriptor:
	var descriptor := GSGameDescriptor.new()
	descriptor.game_id = "tpl"
	descriptor.display_name = "Coin Grab"
	descriptor.scene = TplPaths.rebase("res://scenes/tpl_server.tscn")
	return descriptor


func _module_name() -> String:
	return "tpl"


func _game_service() -> StringName:
	return TplGame.SERVICE


## The engine's physics rate, which the server has already set from `sv_tickrate`: the
## module's tick is driven by the physics frame, so any other number would be a netcode
## counting time at one rate inside a process ticking at another.
func _net_config() -> GSNetConfig:
	return TplBridge.net_config(Engine.physics_ticks_per_second)


func _make_bridge() -> Node:
	return TplBridge.new()


## Sign-in: a player who came from the site keeps their account and avatar; a guest still plays.
func _make_identity() -> Node:
	return GSPlatformIdentity.new()


func _game_load() -> GSResult:
	_bind_config((game as TplGame).config_binder)
	add_command("tpl_status", _cmd_status, "Show the players, their scores and the coins")
	_build_map_menu()
	# "Still loading": a player behind their client's cover collects nothing (TplGame.collect).
	# The player id is the session's userid, which is the roster's seat.
	(game as TplGame).harm_gate = can_be_harmed
	_build_progress()
	return GSResult.success(null)


## Counts every coin, awards achievements and fills the leaderboard. With a server token the
## numbers go to the site; `stats_report 0` keeps them on this server.
func _build_progress() -> void:
	progress = TplProgress.new()
	progress.name = "Progress"
	progress.players = (game as TplGame).players
	add_child(progress)
	GSLog.result("tpl", "stats and achievements", progress.setup("user://tpl_achievements", false))
	# The same key the Tab board's numbers are filed under: the account's, else the guest's.
	progress.durable_key_fn = func(id: StringName) -> String:  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		var session := server.session_by_userid(String(id).to_int())
		return String(stats_feed.key_for(session)) if session != null and stats_feed != null else ""
	# The progress tracker opens its own stats sessions.
	if stats_feed != null:
		stats_feed.open_sessions = false
	var _cvar := bind_stats_report(progress.set_reporting)
	(game as TplGame).scored.connect(_on_scored)
	progress.earned.connect(_on_title_earned)


func _on_scored(player_id: int, score: int) -> void:
	var before := int(_counted.get(player_id, 0))
	_counted[player_id] = score
	# A new arena puts every score back to 0.
	progress.collected(StringName(str(player_id)), score - before if score >= before else score, score)


func _on_title_earned(player_id: StringName, title: String, _points: int) -> void:
	var session := server.session_by_userid(String(player_id).to_int())
	if session == null:
		return
	server.broadcast_message("%s earned %s" % [session.display_name, title])
	# App points, while the server has them configured. Older gs-game tags have no reporter.
	if has_method(&"report_points"):
		call(&"report_points", session, "tpl_achievement")


## Every config field as a `tpl_<field>` cvar, the cfg/ diff commands, and GameSpice Workbench over the same fields:
## the F9 panel off a dedicated server, the HTTP page only with `workbench.enabled`.
func _bind_config(binder: GSGameConfigBinder) -> void:
	if binder == null:
		return
	workbench = GSGameWorkbench.new()
	workbench.name = "Workbench"
	workbench.dedicated = DisplayServer.get_name() == "headless"
	workbench.listen_host_fn = func() -> bool: return DisplayServer.get_name() != "headless"
	workbench.permit_fn = func(actor: Variant, flag: String) -> bool:  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		return server != null and server.admins != null and actor is String \
			and bool(server.admins.uid_has_permission(actor, flag))
	for set: GSProfileSet in binder.profile_sets():
		workbench.add_set(set, "Game settings: %s" % set.rel_path.trim_prefix("config_"))
	add_child(workbench)
	var started := workbench.start()
	if not started.ok:
		log_warn("the workbench did not start", {"why": started.error.message})
	else:
		# Off until the owner sets sv_workbench_remote 1; then flagged admins edit from a client.
		if net != null:
			var _served := workbench.serve_remote(net)
		if workbench.api != null:
			binder.attach(workbench.api.runtime)
	binder.bind_cvars(add_cvar, GSConVar.FLAG_ARCHIVE, console.has_name)
	binder.bind_commands(add_command)


## M on a server: GameSpice Vote's map menu, over a vote of the arenas.
## [b]Who may change the arena is `sv_map_menu_flag`[/b] (`generic` staff by default, `changemap`, `anyone`; `sv_map_menu_alone`
## for a lone player); anybody else nominates and rocks the vote (`!rtv`, `!vote 2`). The client half is [method GSMenu.use_maps].
func _build_map_menu() -> void:
	var world := game as TplGame
	var source := GSVoteListSource.new()
	source.label = "arenas"
	# LIST and not TplArenas.rows(): a server never follows the Workshop (tpl_workshop.gd), and
	# an arena id is the wire, so a ballot may only name arenas every client has.
	for arena: Dictionary in TplArenas.LIST:
		var choice := GSVoteChoice.of(arena["id"], arena["name"])
		choice.description = arena["about"]
		var _added := source.add(choice)
	source.current = world.arena["id"]
	source.apply_fn = world.change_arena

	var rules := GSVoteRules.new()
	rules.trigger = GSVoteRules.Trigger.RTV_ONLY
	rules.duration_sec = 0.0
	rules.apply = GSVoteRules.Apply.IMMEDIATE
	rules.rtv_apply = GSVoteRules.Apply.IMMEDIATE
	# The ballot's "Don't change" already stands for the arena being played.
	rules.include_current = false
	rules.include_extend = false
	rules.cooldown = 0
	rules.vote_duration_sec = 20.0

	director = GSVoteDirector.new()
	director.name = "ArenaVote"
	director.rules = rules
	director.source = source
	# The arena_changed signal below calls begin() for every change, the menu's and the vote's
	# alike, so the director must not call it a second time for its own.
	director.begin_on_apply = false
	director.player_count_fn = GSSimStatic.of(&"GSSimVoteTick", &"playing_of").bind(server.get_instance_id())
	# What the vote says goes to everybody's chat box as the server's own line.
	director.announce_fn = func(line: String) -> void: server.broadcast_message(line)
	# A voter is `u<userid>` (GameSpice Vote's commands' spelling); the lines name them properly.
	director.people_fn = func(voter: StringName) -> Dictionary:  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		var session := server.session_by_userid(String(voter).trim_prefix("u").to_int())
		return {"name": session.display_name} if session != null else {}
	add_child(director)
	# How to vote, when a ballot opens: the chat box is this game's only ballot.
	director.vote_opened.connect(func(options: Array, _seconds: float) -> void:
		var numbered := PackedStringArray()
		for i in range(options.size()):
			numbered.append("%d. %s" % [i + 1, director.option_label(StringName(str(options[i])))])
		server.broadcast_message("Type !vote and a number: %s" % "   ".join(numbered)))

	vote_commands = GSVoteCommands.new()
	vote_commands.director = director
	# `!vote 2` rather than GameSpice Vote's default `!votefor 2`: nothing else here is called vote.
	vote_commands.names = {"vote": "vote"}
	var _bound := vote_commands.bind(self)
	# The menu changes the arena now, through the same function a vote's winner goes through.
	vote_commands.map_menu.change_fn = world.change_arena
	vote_commands.map_menu.rows_fn = func(_rows: Array) -> Array: return TplArenas.rows(world.arena["id"])

	director.begin(world.arena["id"])
	var _reported := report_map(String(world.arena["id"]))
	world.arena_changed.connect(func(id: StringName) -> void:
		source.current = id
		director.begin(id)
		var _told := report_map(String(id)))
	# A player who leaves takes their rock-the-vote with them. GameSpice Vote's commands name a voter
	# `u<userid>`.
	_on_left = func(session: GSClientSession, _reason: String) -> void:
		director.forget_voter(StringName("u%d" % session.userid))
		_counted.erase(session.userid)
		if progress != null:
			progress.leave(StringName(str(session.userid)))
	server.client_disconnected.connect(_on_left)


func _game_unload() -> void:
	if workbench != null:
		workbench.queue_free()
		workbench = null
	if game != null:
		(game as TplGame).harm_gate = Callable()
		if (game as TplGame).scored.is_connected(_on_scored):
			(game as TplGame).scored.disconnect(_on_scored)
	if progress != null:
		progress.queue_free()
		progress = null
	if _on_left.is_valid() and server.client_disconnected.is_connected(_on_left):
		server.client_disconnected.disconnect(_on_left)


## This game's column on the Tab board. GameSpice Server already sends every player's name, ping
## and time connected; this adds the one thing only the game knows, per player.
func _game_board_fields(session: Object) -> Dictionary:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	var who: TplGame.Player = (game as TplGame).player(int(session.get("userid"))) if game != null else null
	return {"coins": who.score} if who != null else {}


func _cmd_status(ctx: GSCmdContext) -> void:
	ctx.reply_lines((game as TplGame).describe_lines())
	ctx.reply_lines((bridge as TplBridge).describe_lines())
