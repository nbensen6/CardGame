## Getting a friend's game to reach yours (Nick, 2026-12-10: "get 2 player
## connection ready somehow").
##
## Hosting listens on UDP PORT. A friend on the same Wi-Fi reaches it at this
## PC's local address. A friend over the internet needs the router to pass
## that port through: open() asks the router to do it with UPnP, which most
## home routers allow, and asks it for the public address to hand out. When the
## router says no (UPnP off, or the internet provider shares one address among
## many homes), Tailscale is the fallback: both players install it, and the
## host's 100.x address works like a local one. invite() says which to use.
class_name PortOpener
extends RefCounted

const PORT := 9999
const NAME := "Titan-Slayers"

## The router that opened the port, so close() can shut it again.
static var _upnp: UPNP = null


## Blocking, a few seconds: run it on a Thread. {ok, external, error}.
static func open(port: int = PORT) -> Dictionary:
	var u := UPNP.new()
	var err := u.discover(1000, 2, "InternetGatewayDevice")  # ~4x this in all
	if err != UPNP.UPNP_RESULT_SUCCESS:
		return {"ok": false, "external": "", "error": "no router answered (%d)" % err}
	var gw := u.get_gateway()
	if gw == null or not gw.is_valid_gateway():
		return {"ok": false, "external": "", "error": "no router that can open ports"}
	var m := u.add_port_mapping(port, port, NAME, "UDP", 0)
	if m != UPNP.UPNP_RESULT_SUCCESS:
		return {"ok": false, "external": "", "error": "the router refused (%d)" % m}
	_upnp = u
	return {"ok": true, "external": u.query_external_address(), "error": ""}


## Take the port back off the router. Safe to call when nothing is open.
static func close(port: int = PORT) -> void:
	if _upnp == null:
		return
	_upnp.delete_port_mapping(port, "UDP")
	_upnp = null


## This PC's address on the home network (192.168.x.x and the like), "" if none.
static func lan_address() -> String:
	return pick_lan(IP.get_local_addresses())


## This PC's Tailscale address (100.64.0.0/10), "" when Tailscale is not running.
static func tailscale_address() -> String:
	for a in IP.get_local_addresses():
		if is_tailscale(String(a)):
			return String(a)
	return ""


static func is_tailscale(a: String) -> bool:
	var p := a.split(".")
	if p.size() != 4 or p[0] != "100":
		return false
	var b := int(p[1])
	return b >= 64 and b <= 127


static func is_private(a: String) -> bool:
	var p := a.split(".")
	if p.size() != 4:
		return false
	if p[0] == "192" and p[1] == "168":
		return true
	if p[0] == "10":
		return true
	return p[0] == "172" and int(p[1]) >= 16 and int(p[1]) <= 31


## Pure: the best home-network address in a list, 192.168 first (the usual
## Wi-Fi), then 10.x and 172.16-31 (often a VPN or a virtual adapter).
static func pick_lan(addresses: Array) -> String:
	var best := ""
	for a in addresses:
		var s := String(a)
		if not is_private(s):
			continue
		if s.begins_with("192.168."):
			return s
		if best == "":
			best = s
	return best


## Pure: whether a router's public address can really be reached from
## outside. An internet provider that shares one address among many homes
## (carrier-grade NAT) hands the router a 100.64-127.x or private address, and
## an opened port on it still leads nowhere.
static func reachable(external: String) -> bool:
	return external.split(".").size() == 4 and not is_private(external) and not is_tailscale(external)


## Pure: what the host is told while waiting, and the address to copy.
## {text, copy}. `opened` is open()'s result.
static func invite(opened: Dictionary, lan: String, tailscale: String) -> Dictionary:
	var lines: Array[String] = []
	var ext := String(opened.get("external", ""))
	var public := bool(opened.get("ok", false)) and reachable(ext)
	var copy := ext if public else (tailscale if tailscale != "" else lan)
	if public:
		lines.append("Your friend joins:  %s" % ext)
	if tailscale != "":
		lines.append("With Tailscale:  %s" % tailscale)
	if lan != "":
		lines.append("On the same Wi-Fi:  %s" % lan)
	if not public and tailscale == "":
		lines.append("Your router would not open port %d, so only the same Wi-Fi works. " % PORT
			+ "To play over the internet, both install Tailscale.")
	if copy != "":
		lines.append("%s is copied. Paste it to your friend." % copy)
	return {"text": "\n".join(lines), "copy": copy}
