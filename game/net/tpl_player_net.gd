extends GSNetBehaviour

const TplGame := preload("../tpl_game.gd")

## One player, as the netcode sees them, the same script everywhere: the server moves them and
## collects coins; the owning client predicts ahead (GameSpice Net rewinds and replays); every other
## client only receives and interpolates.
## [b]None of it runs in script[/b]: GameSpice Net calls its [code]GSSimNetPlayerWork[/code] natively ([member work]),
## which hands the input and the tick to GameSpice Sim's [code]GSSimCoinGrab[/code]. The two methods below are what a
## subclass overrides; one that does is called instead.

var game: TplGame = null
var player: TplGame.Player = null

## The bridge's [code]GSSimNetPlayerWork[/code], set before this enters the tree.
var work: Object = null

# Replicated. GameSpice Net sends only what changed since what each client confirmed.
var net_x: float = 0.0
var net_y: float = 0.0
var net_score: int = 0


## What replicates, and how precisely: sixteen bits over 1280 units is two hundredths of a
## unit, far below a pixel. A server and its clients always mount the same version of this
## file, so a field can be added anywhere; declare it here, and copy it in `GSSimCoinGrab`
## (`simulate` and `present`).
func _register_net_vars() -> void:
	replicate(&"net_x", GSNetVar.Type.FLOAT_RANGE).range_of(0.0, TplGame.ARENA.x).bits(16).interpolated()
	replicate(&"net_y", GSNetVar.Type.FLOAT_RANGE).range_of(0.0, TplGame.ARENA.y).bits(16).interpolated()
	replicate(&"net_score", GSNetVar.Type.UINT).bits(16)
	use_net_work(work, "tpl_player_net.gd")


## One tick of the owner's intent. On the server it has already been sanitised.
func _net_apply_input(input: GSNetInput, _tick: int) -> void:
	work.call("apply_input", self, input)


## One tick, on whichever machine may simulate this player.
func _net_simulate(tick: int, delta: float) -> void:
	work.call("simulate", self, tick, delta)
