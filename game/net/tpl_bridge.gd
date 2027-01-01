extends GSSimTplBridge

var _io_result: Variant = GSResult

const TplCommand := preload("tpl_command.gd")
const TplEvent := preload("tpl_event.gd")
const TplGame := preload("../tpl_game.gd")
const TplLink := preload("tpl_link.gd")
const TplPlayerNet := preload("tpl_player_net.gd")
const TplRequest := preload("tpl_request.gd")

## The only file that names both the game and GameSpice Net; everything on the wire starts or ends here.
## Four things travel through [TplLink]: snapshots, inputs (the last few intents, every tick),
## events (hello, arena, coins, spawn, despawn) and requests (ready).

## The acknowledgement GameSpice Net puts in front of every input. Fixed width, so it goes first.
const ACK_BYTES := 4

## Commands in every input packet: this tick's and the four before it.
## Inputs are unreliable, so a lost packet means the server runs a tick on the previous command
## and the client's prediction is corrected. Repeating the last few costs a few bytes.
const INPUT_COPIES := 5

## Client side: the server said which player this client is.
signal hello_received(player_id: int)

var game: TplGame = null
var net: GSNetManager = null
var link: TplLink = null

## Client side: the round trip in ms. GameSpice Net owns no socket, so it cannot measure one.
var rtt_source: Callable = Callable()

## Client side: which player is ours. 0 until the hello.
var local_id: int = 0

var _tick: int = 0
var _player_of_peer: Dictionary = {}

## Server side: peers whose scene exists. An event sent to any other lands on nothing.
var _ready_peers: Dictionary = {}

## player id -> TplPlayerNet, on both ends.
var _nets: Dictionary = {}


## The netcode's numbers. One function for both ends, so they cannot disagree.
static func net_config(tick_rate: int) -> GSNetConfig:
	var config := GSNetConfig.new()
	config.tick_rate = tick_rate
	# About twenty snapshots a second, and the rate has to divide the tick rate exactly.
	config.snapshot_rate = 20
	while tick_rate % config.snapshot_rate != 0:
		config.snapshot_rate -= 1
	config.enable_prediction = true
	# Rewinding is for resolving a shot against what the shooter saw. Nobody shoots here.
	config.enable_lag_compensation = false
	return config


func attach(p_game: TplGame, p_net: GSNetManager) -> GSResult:
	game = p_game
	net = p_net
	net.send_fn = _send

	# The direction is enforced on receipt, against the transport's idea of the sender.
	var event := net.messages.register(TplEvent.NAME, TplEvent,
		GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_CLIENT)
	var request := net.messages.register(TplRequest.REQUEST, TplRequest,
		GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_SERVER)
	if not event.ok or not request.ok:
		return event if not event.ok else request
	# Site emotes. GameSpice Game's netcode serves them on a server; a client registers the message.
	if not net.is_server:
		var gestures: GSResult = GSGameAvatarActionMessage.register(net)
		if not gestures.ok:
			return gestures
	net.messages.on(TplEvent.NAME, _on_event)
	net.messages.on(TplRequest.REQUEST, _on_request)
	if net.is_server:
		game.coin_moved.connect(_on_coin_moved)
		game.arena_changed.connect(_on_arena_changed)
	return GSResult.success(self)


## Client side: which player [param peer_id] is, or 0.
func player_of_peer(peer_id: int) -> int:
	for player_id: int in _nets:
		if (_nets[player_id] as TplPlayerNet).identity.owner_peer_id == peer_id:
			return player_id
	return 0


## Puts the link under the node named `Server` on this end. See [TplLink].
func open_link(parent: Node) -> void:
	link = TplLink.new()
	link.bridge = self
	# Not parent.add_child: the link sits under `Server` (RPCs route by path) but must die with
	# this bridge, or a module reload leaves a second one and real clients' RPCs are lost.
	# GSGameLink frees it with the bridge, without remove_child (which errors on teardown).
	GSGameLink.attach(link, parent, self, TplLink.NODE_NAME)


## Somebody finished joining. [param player_id] is their session's userid, which survives a
## reconnect where a peer id does not.
func add_player(peer_id: int, player_id: int, display_name: String) -> GSResult:
	_player_of_peer[peer_id] = player_id
	var who: TplGame.Player = game.add_player(player_id, display_name)
	var registered: GSResult = net.registry.register(_spawn(who, peer_id), 0, _tick, net.config)
	if not registered.ok:
		return registered
	for peer: int in _ready_peers:
		_tell(peer, TplEvent.Kind.SPAWN, _spawn_body(player_id))

	# Their READY can arrive before this: the two race on a fast connection.
	if _ready_peers.has(peer_id):
		_admit(peer_id)
	return GSResult.success(who)


func remove_peer(peer_id: int) -> void:
	var player_id := int(_player_of_peer.get(peer_id, 0))
	# Off the list first: everything below tells everybody ELSE, and this peer has gone.
	_ready_peers.erase(peer_id)
	_player_of_peer.erase(peer_id)
	if player_id != 0:
		var body := GSNetWriter.new()
		body.write_varint(_despawn(player_id))
		game.remove_player(player_id)
		for peer: int in _ready_peers:
			_tell(peer, TplEvent.Kind.DESPAWN, body.to_bytes())
	if net.peers().has(peer_id):
		net.remove_peer(peer_id)


## The peer can receive now: who it is, where the coins are, and who is here.
func _admit(peer_id: int) -> void:
	if not net.peers().has(peer_id):
		net.add_peer(peer_id)
	var hello := GSNetWriter.new()
	hello.write_varint(int(_player_of_peer[peer_id]))
	hello.write_uint(_tick, 32)
	hello.write_uint(net.config.tick_rate, 8)
	hello.write_uint(net.config.snapshot_rate, 8)
	_tell(peer_id, TplEvent.Kind.HELLO, hello.to_bytes())
	_tell_arena(peer_id)
	for player_id: int in _nets:
		_tell(peer_id, TplEvent.Kind.SPAWN, _spawn_body(player_id))


## The arena, then its coins: the client takes the walls first, so no coin is ever outside them.
func _tell_arena(peer_id: int) -> void:
	var arena := GSNetWriter.new()
	arena.write_string(String(game.arena["id"]), 64)
	_tell(peer_id, TplEvent.Kind.ARENA, arena.to_bytes())
	var coins := GSNetWriter.new()
	coins.write_uint(game.coins.size(), 8)
	for spot in game.coins:
		_write_spot(coins, spot)
	_tell(peer_id, TplEvent.Kind.COINS, coins.to_bytes())


## The map menu, a vote or the console changed the arena: everybody gets the new one. The
## scores went back to 0 with it and reach clients in the next snapshot.
func _on_arena_changed(_id: StringName) -> void:
	for peer: int in _ready_peers:
		_tell_arena(peer)


func _spawn_body(player_id: int) -> PackedByteArray:
	var behaviour: TplPlayerNet = _nets[player_id]
	var body := GSNetWriter.new()
	body.write_varint(behaviour.identity.net_id)
	body.write_varint(behaviour.identity.owner_peer_id)
	body.write_varint(player_id)
	body.write_string(behaviour.player.name, 64)
	return body.to_bytes()


## The server's rates, which are its operator's (`sv_tickrate`). The engine's physics rate
## too: interpolation draws at a fraction through a physics frame, which is only a fraction
## through a tick while the two are the same.
func _adopt_rates(tick_rate: int, snapshot_rate: int) -> void:
	if tick_rate > 0 and snapshot_rate > 0:
		net.config.tick_rate = tick_rate
		net.config.snapshot_rate = snapshot_rate
		net.clock.tick_rate = tick_rate
		Engine.physics_ticks_per_second = tick_rate


## A node, a behaviour and an identity: what makes a player replicate.
func _spawn(who: TplGame.Player, owner_peer: int) -> GSNetIdentity:
	var root := Node2D.new()
	root.name = "Player%d" % who.id
	root.position = who.position
	add_child(root)
	var behaviour := TplPlayerNet.new()
	behaviour.game = game
	behaviour.player = who
	root.add_child(behaviour)

	# After the behaviour: an identity collects its behaviours when it enters the tree.
	var identity := GSNetIdentity.new()
	identity.owner_peer_id = owner_peer
	# SHARED: the server decides and corrects, the owner predicts. SERVER would put the local
	# player a whole round trip behind their own keyboard.
	identity.authority = GSNetIdentity.Authority.SHARED
	# Everybody sees everybody; the arena is one screen. A bigger world wants interest
	# management here -- which is also the only anti-cheat that stops a wallhack.
	identity.always_relevant = true
	root.add_child(identity)
	_nets[who.id] = behaviour
	return identity


## Takes a player's entity out of the netcode and the tree. Returns its net id.
func _despawn(player_id: int) -> int:
	var behaviour: TplPlayerNet = _nets.get(player_id)
	_nets.erase(player_id)
	if behaviour == null:
		return 0
	var net_id: int = behaviour.identity.net_id
	net.registry.unregister(net_id)
	behaviour.get_parent().queue_free()
	return net_id


static func _write_spot(writer: GSNetWriter, spot: Vector2) -> void:
	writer.write_float_range(spot.x, 0.0, TplGame.ARENA.x, 16)
	writer.write_float_range(spot.y, 0.0, TplGame.ARENA.y, 16)


func describe_lines() -> PackedStringArray:
	return PackedStringArray([
		"netcode    %s at %d Hz, snapshots at %d Hz" % [
			"server" if net.is_server else "client", net.config.tick_rate, net.config.snapshot_rate],
		"players    %d, %d peer(s) ready" % [_nets.size(), _ready_peers.size()],
	])
