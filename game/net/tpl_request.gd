extends "tpl_event.gd"

## Everything a client asks the server for: the shape of [TplEvent], the other way.
## Today that is READY, "my scene is built, you may send me things now"; wants, never state.
## A separate type because direction is fixed per type, which stops a client sending an event.

const REQUEST := &"tpl.request"

## Append only, for the reason TplEvent.Kind is.
enum Ask { READY }



func _init(p_kind: int = 0, p_body: PackedByteArray = PackedByteArray()) -> void:
	super(p_kind, p_body)
	_kind_limit = 1


## Whether every [enum Ask] fits in the [constant KIND_BITS] this shares with [TplEvent].
static func asks_fit() -> bool:
	return int(Ask.values().max()) < (1 << KIND_BITS)


@warning_ignore("native_method_override")
func _type_name() -> StringName:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	return REQUEST
