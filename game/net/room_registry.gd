## The rooms on the online server, and which peer is in which (net/room_server.gd).
## Kept apart from the server's socket so tests can drive it with no network:
## with `link` left null nothing is sent anywhere, and a room's GameHost can be
## read straight off `rooms`.
class_name RoomRegistry
extends RefCounted

## Server -> one client for a single room's GameHost. The server has no local
## player, so every message goes over the wire.
class RoomTransport extends Transport:
	var link: NetLink
	var sent: Array = []   # with no link (tests): every message, as [peer, message]

	func send_command(_peer_id: int, _command: Dictionary) -> void:
		pass   # nothing plays on the server itself

	func send_to(peer_id: int, message: Dictionary) -> void:
		if link != null:
			# A peer that has just left still gets the host's goodbye broadcast;
			# there is nobody to send it to.
			if peer_id in link.multiplayer.get_peers():
				link.to_peer(peer_id, message)
		else:
			sent.append([peer_id, message])


const PLAYERS := 2

var link: NetLink
## code -> {"host": GameHost, "transport": RoomTransport, "peers": Array, "empty_since": float}
var rooms: Dictionary = {}
var _room_of: Dictionary = {}   # peer_id -> code
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## A create or join request. Returns {ok, code, error}.
func request(peer_id: int, action: String, code: String, options: Dictionary, now: float) -> Dictionary:
	if _room_of.has(peer_id):
		return {"ok": false, "code": "", "error": "You are already in a game."}
	if action == "create":
		var c := Online.new_code(_rng, rooms)
		var t := RoomTransport.new()
		t.link = link
		var host := GameHost.new(t, _rng.randi(), PLAYERS, false,
			int(options.get("ascension", 0)), int(options.get("wins", Content.UNLOCKED_ALL)))
		rooms[c] = {"host": host, "transport": t, "peers": [], "empty_since": now}
		_enter(peer_id, c)
		return {"ok": true, "code": c, "error": ""}
	if action == "join":
		var c := Online.normalize_code(code)
		if not rooms.has(c):
			return {"ok": false, "code": c, "error": "No game with the code %s. Check the code with your friend." % c}
		if (rooms[c]["peers"] as Array).size() >= PLAYERS:
			return {"ok": false, "code": c, "error": "Game %s already has two hunters." % c}
		_enter(peer_id, c)
		return {"ok": true, "code": c, "error": ""}
	return {"ok": false, "code": "", "error": "Unknown request."}


func _enter(peer_id: int, code: String) -> void:
	(rooms[code]["peers"] as Array).append(peer_id)
	rooms[code]["empty_since"] = -1.0
	_room_of[peer_id] = code


func room_of(peer_id: int) -> String:
	return String(_room_of.get(peer_id, ""))


## A client's game command: to its own room's host, and nowhere else.
func route_command(peer_id: int, command: Dictionary) -> void:
	var c := room_of(peer_id)
	if c == "" or not rooms.has(c):
		return
	(rooms[c]["transport"] as RoomTransport).command_received.emit(peer_id, command)


## A client went away. Its room's host pauses a run in progress; the seat is
## kept, so rejoining with the same code picks it back up.
func drop(peer_id: int, now: float = Time.get_unix_time_from_system()) -> void:
	var c := room_of(peer_id)
	_room_of.erase(peer_id)
	if c == "" or not rooms.has(c):
		return
	var room: Dictionary = rooms[c]
	(room["peers"] as Array).erase(peer_id)
	(room["transport"] as RoomTransport).peer_left.emit(peer_id)
	if (room["peers"] as Array).is_empty():
		room["empty_since"] = now


## Close rooms that have had nobody in them for `max_empty` seconds.
func sweep(now: float, max_empty: float) -> void:
	for c in rooms.keys():
		var since := float(rooms[c]["empty_since"])
		if since >= 0.0 and now - since >= max_empty:
			rooms.erase(c)
			print("ROOMS closed %s (empty)" % c)
