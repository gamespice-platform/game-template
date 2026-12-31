extends GSNetInput

## One tick of a player's intent: the ONLY thing a client sends about itself.
## Clients send inputs, never state: one that says "pushing up-left" can only move as fast as
## the rules let it, because the server runs the rules.

## Where they are trying to go, length 0..1.
var move: Vector2 = Vector2.ZERO


func _equals(other: GSNetInput) -> bool:
	return other != null and other.get_script() == get_script() \
		and (other.get("move") as Vector2).is_equal_approx(move)
