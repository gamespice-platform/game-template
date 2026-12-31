extends GSNetBehaviour

const TplCommand := preload("tpl_command.gd")
const TplGame := preload("../tpl_game.gd")

## One player, as the netcode sees them, the same script everywhere: the server moves them and
## collects coins; the owning client predicts ahead (GameSpice Net rewinds and replays); every other
## client only receives and interpolates.

var game: TplGame = null
var player: TplGame.Player = null

# Replicated. GameSpice Net sends only what changed since what each client confirmed.
var net_x: float = 0.0
var net_y: float = 0.0
var net_score: int = 0


## What replicates, and how precisely: sixteen bits over 1280 units is two hundredths of a
## unit, far below a pixel. A server and its clients always mount the same version of this
## file, so a field can be added anywhere; declare it, and copy it in the three methods below.
@warning_ignore("native_method_override")
func _register_net_vars() -> void:
	replicate(&"net_x", GSNetVar.Type.FLOAT_RANGE).range_of(0.0, TplGame.ARENA.x).bits(16).interpolated()
	replicate(&"net_y", GSNetVar.Type.FLOAT_RANGE).range_of(0.0, TplGame.ARENA.y).bits(16).interpolated()
	replicate(&"net_score", GSNetVar.Type.UINT).bits(16)
