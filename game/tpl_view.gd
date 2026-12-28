extends Node2D

const TplGame := preload("tpl_game.gd")

## Draws a [TplGame]: the arena, the coins, the players. Reads the game and changes nothing.
## Drawn in code so the template ships no assets; replace [method _draw] with sprites loaded
## through TplPaths.rebase().

var game: TplGame = null

## Which player to ring in white. 0 until the client knows who it is.
var local_id: int = 0

## A connected client's GameSpice Net clock, which says how far through its tick a frame is; null
## offline. Set by the client every frame. See [method frame_alpha].
var render_clock: Object = null

## Site emotes being shown, by player id: [code][text, ends_at_msec][/code].
var _gestures: Dictionary = {}

## The fit and the drawing, natively (gs-sim), one call each a frame.
var _native: Object = ClassDB.instantiate(&"GSSimCoinClient")


## Names the emote over a player's disc for [param seconds]; an empty id clears it. A 2D disc
## has no skeleton: a game with avatars plays the clip here instead.
func gesture(player_id: int, id: StringName, seconds: float) -> void:
	if id == &"" or seconds <= 0.0:
		_gestures.erase(player_id)
		return
	_gestures[player_id] = [String(id).replace("_", " "), Time.get_ticks_msec() + int(seconds * 1000.0)]


func _process(_delta: float) -> void:
	# Scales the largest arena to the window, letterboxed, and centres the one being played in
	# it: a smaller arena looks smaller, rather than the same size with bigger players.
	_native.call("frame_view", self, TplGame.ARENA)


## Where a point on the screen is in the arena. For touch.
func to_arena(screen: Vector2) -> Vector2:
	return (screen - position) / scale.x


## The arena, the coins and the players, drawn natively: each player between its last two ticks at [method frame_alpha],
## yours ringed, with its name and any emote. Replace this with your sprites.
func _draw() -> void:
	_native.call("draw_view", self, TplGame.PLAYER_RADIUS, TplGame.COIN_RADIUS)


## How far through its tick a frame drawn now is.
## Connected, the clock's `render_alpha()`, not the engine's fraction: the clock stretches its ticks while settling, so a
## physics frame can run none or two. Asked by name for older GameSpice Net. Offline the engine's fraction is exact.
func frame_alpha() -> float:
	return _native.call("frame_alpha", render_clock)
