## Playing over the internet through our own room server on fly.io (Nick,
## 2026-12-10: "is there a way to do this on our own? we can use a server if
## needed on fly.io").
##
## Both players run the game on their own PC and connect OUT to the server, so
## no router has to let anyone in. One clicks "Create online game" and gets a
## short room code; the other types it into Join. The server runs the real
## GameHost for the room (net/room_server.gd); both PCs are plain clients.
##
## WebSocket rather than ENet because fly.io proxies WebSockets (with TLS, so
## wss://) out of the box, where raw UDP needs a paid dedicated address.
class_name Online
extends RefCounted

## The room server. `server=ws://127.0.0.1:8080` on the command line (after
## `--`) points a copy of the game at a local server for testing.
const DEFAULT_URL := "wss://titanslayers-rooms.fly.dev"
## The port the server listens on inside its machine (fly.toml internal_port).
const SERVER_PORT := 8080
## No 0/O or 1/I: a code is read aloud and typed by hand.
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LEN := 4
## A snapshot carries both hunters, hands and the log, and outgrows
## WebSocketPeer's 64 KB default. 4 MB is far past anything the game sends.
const BUFFER := 1 << 22


static func server_url() -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("server="):
			return String(a).substr(7)
	var env := OS.get_environment("TITAN_SERVER")
	return env if env != "" else DEFAULT_URL


## Upper-case it and drop spaces and dashes, so "kj4f", "KJ 4F" and "KJ-4F"
## are all the same room.
static func normalize_code(text: String) -> String:
	return text.strip_edges().to_upper().replace(" ", "").replace("-", "")


## Whether what was typed into Join is a room code rather than an address.
## An address has dots (192.168.1.5) or colons (IPv6); a code is CODE_LEN of
## CODE_CHARS.
static func is_room_code(text: String) -> bool:
	var c := normalize_code(text)
	if c.length() != CODE_LEN:
		return false
	for ch in c:
		if not CODE_CHARS.contains(ch):
			return false
	return true


## A fresh code no room in `taken` already uses.
static func new_code(rng: RandomNumberGenerator, taken: Dictionary) -> String:
	while true:
		var c := ""
		for i in CODE_LEN:
			c += CODE_CHARS[rng.randi_range(0, CODE_CHARS.length() - 1)]
		if not taken.has(c):
			return c
	return ""


static func _sized(peer: WebSocketMultiplayerPeer) -> WebSocketMultiplayerPeer:
	peer.inbound_buffer_size = BUFFER
	peer.outbound_buffer_size = BUFFER
	peer.max_queued_packets = 4096
	return peer


static func client_peer() -> WebSocketMultiplayerPeer:
	return _sized(WebSocketMultiplayerPeer.new())


static func server_peer() -> WebSocketMultiplayerPeer:
	return _sized(WebSocketMultiplayerPeer.new())
