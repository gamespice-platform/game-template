extends GSSimTplLink

const TplBridge := preload("tpl_bridge.gd")

## The four remote calls this game makes, on one node that exists on both ends.
## [b]Godot routes an RPC by NODE PATH and refuses it unless both ends declare the same @rpc methods[/b],
## so one script runs on both, named [constant NODE_NAME], under `Server`. Add a TplEvent kind, not an @rpc.

const NODE_NAME := &"Tpl"
const CHANNEL_STATE := 1

var bridge: TplBridge = null


@rpc("authority", "unreliable", "call_remote", CHANNEL_STATE)
func _rpc_snapshot(payload: PackedByteArray) -> void:
	deliver(&"snapshot", 1, payload)


@rpc("authority", "reliable", "call_remote", CHANNEL_STATE)
func _rpc_event(payload: PackedByteArray) -> void:
	deliver(&"event", 1, payload)


## The sender comes from the transport, never from the payload: a peer id inside a body is a
## claim, and this is a fact.
@rpc("any_peer", "unreliable", "call_remote", CHANNEL_STATE)
func _rpc_input(payload: PackedByteArray) -> void:
	deliver(&"input", multiplayer.get_remote_sender_id(), payload)


@rpc("any_peer", "reliable", "call_remote", CHANNEL_STATE)
func _rpc_request(payload: PackedByteArray) -> void:
	deliver(&"request", multiplayer.get_remote_sender_id(), payload)
