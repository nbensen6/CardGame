## RPC endpoint node for networked play (CLAUDE.md §5, build step 3B). Godot's
## high-level multiplayer routes RPCs by node path, so this must be a Node in the
## tree at the SAME path on every peer. The menu (and the net smoke test) add it
## as "/root/NetLink" on both host and client, then hand it to an EnetTransport.
##
## It only marshals dictionaries on/off the wire and re-emits them as signals;
## all game logic stays above, behind the Transport interface.
class_name NetLink
extends Node

## A client's command reached the server (peer_id = the sender).
signal command_arrived(peer_id: int, command: Dictionary)
## The server's message reached this client.
signal message_arrived(message: Dictionary)
## A remote peer dropped (server side).
signal peer_dropped(peer_id: int)
## The host went away (client side).
signal host_dropped()

func _ready() -> void:
	# multiplayer_peer is set before this node is added, so these are safe here.
	multiplayer.peer_disconnected.connect(func(id: int) -> void: peer_dropped.emit(id))
	multiplayer.server_disconnected.connect(func() -> void: host_dropped.emit())

## Client -> server.
func to_server(command: Dictionary) -> void:
	_recv_command.rpc_id(1, command)

## Server -> one specific client.
func to_peer(peer_id: int, message: Dictionary) -> void:
	_recv_message.rpc_id(peer_id, message)

@rpc("any_peer", "call_remote", "reliable")
func _recv_command(command: Dictionary) -> void:
	command_arrived.emit(multiplayer.get_remote_sender_id(), command)

@rpc("authority", "call_remote", "reliable")
func _recv_message(message: Dictionary) -> void:
	message_arrived.emit(message)


# --- same build check (Nick, 2026-12-10: playing with a friend) ------------

## The host's answer to say_hello: whether the builds match, and its stamp.
signal hello_answered(ok: bool, host_build: String)

## Client, right after connecting: tell the host which build this is. The game
## only joins once the host says the builds match.
func say_hello(build: String) -> void:
	_hello.rpc_id(1, build)

@rpc("any_peer", "call_remote", "reliable")
func _hello(build: String) -> void:
	var who := multiplayer.get_remote_sender_id()
	var ok := build == Build.stamp()
	_welcome.rpc_id(who, ok, Build.stamp())
	if not ok:
		# Give the answer a moment to leave before the line is cut.
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer != null and who in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(who))

@rpc("authority", "call_remote", "reliable")
func _welcome(ok: bool, host_build: String) -> void:
	hello_answered.emit(ok, host_build)
