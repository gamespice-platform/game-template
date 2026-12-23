extends GSNetInput

## One tick of a player's intent: the ONLY thing a client sends about itself.
## Clients send inputs, never state: one that says "pushing up-left" can only move as fast as
## the rules let it, because the server runs the rules.

## Where they are trying to go, length 0..1.
var move: Vector2 = Vector2.ZERO


## Eight bits per axis. The client predicts with the DECODED value (see TplBridge.client_tick),
## so the server and the client simulate the same number and never disagree about it.
func _write(writer: GSNetWriter) -> void:
	writer.write_float_range(move.x, -1.0, 1.0, 8)
	writer.write_float_range(move.y, -1.0, 1.0, 8)


## [method _read] as a row of kind, bits, min and max ([code]GSNetReader.Field[/code]), so gs-sim reads a packet's commands in one call.
## Change it with [method _write]: a debug build says so when the two differ.
func _wire_layout() -> PackedFloat64Array:
	return [15, 8, -1, 1]


func _wire_names() -> PackedStringArray:
	return ["move"]


func _read(reader: GSNetReader) -> void:
	move = Vector2(reader.read_float_range(-1.0, 1.0, 8), reader.read_float_range(-1.0, 1.0, 8))


## Runs on the server after decoding. Each axis is bounded by the quantisation; their
## LENGTH is not -- (1, 1) is two legal values and 41% more speed than anybody else.
func _sanitise() -> void:
	move = move.limit_length(1.0)


## Given to a silent player: stop moving. GSNetInput calls this in place of a held move.
func _neutralise() -> void:
	move = Vector2.ZERO


func _equals(other: GSNetInput) -> bool:
	return other != null and other.get_script() == get_script() \
		and (other.get("move") as Vector2).is_equal_approx(move)
