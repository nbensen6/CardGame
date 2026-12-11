## The online room server (net/online.gd). Run headless:
##
##     godot --headless --path <game> --script res://net/room_server.gd
##
## One WebSocket server, any number of rooms. Each room is a real GameHost with
## a RoomTransport in front of it, so the rules, snapshots, private hands and
## reconnects are the exact code a home-hosted game runs; this file only decides
## which room a peer's messages belong to.
##
## The server has no player of its own: both hunters are remote clients.
extends SceneTree

## A room with nobody connected is kept this long, so a friend who drops (or a
## creator whose friend has not arrived yet and who refreshes) can come back.
const EMPTY_ROOM_SECONDS := 600.0
const PLAYERS := 2

var rooms := RoomRegistry.new()
var _link: NetLink
var _sweep := 0.0
var _quit_after := -1.0   # `quit_after=<seconds>`: for tests, stop on its own
var _age := 0.0


func _initialize() -> void:
	var port := Online.SERVER_PORT
	var env := OS.get_environment("PORT")
	if env.is_valid_int():
		port = int(env)
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("port="):
			port = int(String(a).substr(5))
		if String(a).begins_with("quit_after="):
			_quit_after = float(String(a).substr(11))
	var peer := Online.server_peer()
	var err := peer.create_server(port, "*")
	if err != OK:
		printerr("ROOMS could not listen on port %d (error %d)" % [port, err])
		quit(1)
		return
	get_multiplayer().multiplayer_peer = peer
	_link = NetLink.new()
	_link.name = "NetLink"
	root.add_child(_link)
	rooms.link = _link
	_link.room_requested.connect(_on_room_requested)
	_link.command_arrived.connect(rooms.route_command)
	_link.peer_dropped.connect(rooms.drop)
	get_multiplayer().peer_connected.connect(func(id: int) -> void:
		print("ROOMS peer %d connected" % id))
	print("ROOMS listening on %d, build %s" % [port, Build.stamp()])


func _process(delta: float) -> bool:
	_sweep += delta
	_age += delta
	if _quit_after > 0.0 and _age >= _quit_after:
		quit()
	if _sweep >= 30.0:
		_sweep = 0.0
		rooms.sweep(Time.get_unix_time_from_system(), EMPTY_ROOM_SECONDS)
	return false


func _on_room_requested(peer_id: int, action: String, code: String, options: Dictionary) -> void:
	var r := rooms.request(peer_id, action, code, options, Time.get_unix_time_from_system())
	_link.answer_room(peer_id, bool(r["ok"]), String(r["code"]), String(r["error"]))
	print("ROOMS peer %d %s %s -> %s %s" % [peer_id, action, code,
		"ok" if r["ok"] else "refused", String(r["code"]) if r["ok"] else String(r["error"])])
