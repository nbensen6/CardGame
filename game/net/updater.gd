## The game updates itself (Nick, 2026-12-10: "is it possible to have someone
## download the latest version from the server and update their game?" —
## "Game updates itself").
##
## tools\export.cmd uploads each new game file (TitanSlayers.pck) to the room
## server's update store, with a small description at /version:
##     {"stamp": "...", "file": "files/TitanSlayers-<stamp>.pck", "size": N, "sha256": "..."}
## The menu asks for it on launch. When the stamp is not this copy's, it offers
## an update: the new file downloads next to the game, is checked against its
## size and hash, and a small script swaps it in once the game has closed and
## starts the game again. Windows will not replace a file the game has open,
## which is why the swap waits for the game to quit.
##
## Only the .pck changes between versions. The .exe is Godot itself and stays
## the same until the project moves to a new Godot.
class_name Updater
extends Node

signal checked(available: bool, stamp: String)
signal progress(fraction: float)
signal failed(why: String)

var latest: Dictionary = {}
var _http: HTTPRequest


## The update server: the room server's own address over https.
static func base_url() -> String:
	var u := Online.server_url()
	return u.replace("wss://", "https://").replace("ws://", "http://")


## The .pck this copy runs from, or "" when it runs from the editor or a folder
## without one (nothing to update then).
static func pack_path() -> String:
	if Build.stamp() == "dev":
		return ""
	var exe := OS.get_executable_path()
	var pck := exe.get_basename() + ".pck"
	return pck if FileAccess.file_exists(pck) else ""


## Whether `info` (the /version answer) is a different build from `mine`.
static func is_newer(info: Dictionary, mine: String) -> bool:
	var s := String(info.get("stamp", ""))
	return s != "" and s != mine and String(info.get("file", "")) != "" \
		and int(info.get("size", 0)) > 0


## The swap script: wait for the game to let go of its .pck, move the new one
## over it, start the game again, delete itself. Gives up waiting after a
## minute and starts the game either way.
static func swap_script(exe_name: String, pck_name: String) -> String:
	return "\r\n".join([
		"@echo off",
		"cd /d \"%~dp0\"",
		"set /a tries=0",
		":wait",
		"\"%SystemRoot%\\System32\\timeout.exe\" /t 1 /nobreak >nul",
		"move /y \"%s.download\" \"%s\" >nul 2>&1" % [pck_name, pck_name],
		"if not exist \"%s.download\" goto done" % pck_name,
		"set /a tries+=1",
		"if %tries% lss 60 goto wait",
		":done",
		"start \"\" \"%s\"" % exe_name,
		"del \"%~f0\"",
		""])


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)


## Ask the server what the newest version is. Emits `checked`.
func check() -> void:
	if pack_path() == "":
		checked.emit(false, "")
		return
	_http.request_completed.connect(_on_version, CONNECT_ONE_SHOT)
	if _http.request(base_url() + "/version") != OK:
		checked.emit(false, "")


func _on_version(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		checked.emit(false, "")
		return
	var info: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (info is Dictionary):
		checked.emit(false, "")
		return
	latest = info
	var yes := is_newer(latest, Build.stamp())
	checked.emit(yes, String(latest.get("stamp", "")))


## Download the new version, check it, then hand over to the swap script and
## quit. Emits `progress` while downloading and `failed` if anything is off.
func install(restart: bool = true) -> void:
	var pck := pack_path()
	if pck == "" or latest.is_empty():
		failed.emit("Nothing to update.")
		return
	var part := pck + ".download"
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(part)
	_http.timeout = 0.0          # a big file on a slow line can take a while
	_http.download_chunk_size = 1 << 20
	_http.download_file = part
	_http.request_completed.connect(_on_downloaded.bind(pck, part, restart), CONNECT_ONE_SHOT)
	if _http.request(base_url() + "/" + String(latest["file"])) != OK:
		failed.emit("Could not start the download.")
		return
	set_process(true)


func _process(_delta: float) -> void:
	var total := int(latest.get("size", 0))
	if _http != null and total > 0 and _http.get_http_client_status() == HTTPClient.STATUS_BODY:
		progress.emit(clampf(float(_http.get_downloaded_bytes()) / float(total), 0.0, 1.0))


func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray,
		pck: String, part: String, restart: bool) -> void:
	set_process(false)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(part)
		failed.emit("The download did not finish. Check your internet and try again.")
		return
	var got := _file_size(part)
	if got != int(latest.get("size", -1)):
		DirAccess.remove_absolute(part)
		failed.emit("The download came out the wrong size. Try again.")
		return
	var want := String(latest.get("sha256", "")).to_lower()
	if want != "" and FileAccess.get_sha256(part).to_lower() != want:
		DirAccess.remove_absolute(part)
		failed.emit("The download was damaged. Try again.")
		return
	var dir := pck.get_base_dir()
	var script := dir.path_join("finish_update.cmd")
	var f := FileAccess.open(script, FileAccess.WRITE)
	if f == null:
		failed.emit("Could not write next to the game (is it in a read-only folder?).")
		return
	f.store_string(swap_script(OS.get_executable_path().get_file(), pck.get_file()))
	f.close()
	progress.emit(1.0)
	if not restart:
		return    # tests: downloaded, checked and ready to swap; leave it there
	OS.create_process("cmd.exe", ["/c", script.replace("/", "\\")])
	get_tree().quit()


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else -1
