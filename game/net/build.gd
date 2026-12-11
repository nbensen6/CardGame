## Which build this is. tools\export.cmd writes res://build.txt (date and
## commit) into every copy it makes; a copy run from the editor has none and
## calls itself "dev". Two players must run the same build: the host turns a
## joiner away when the stamps differ (NetLink.say_hello), because two
## different rule sets on one board drift apart without any error.
class_name Build
extends RefCounted

const PATH := "res://build.txt"

static var _stamp := ""


static func stamp() -> String:
	if _stamp == "":
		var f := FileAccess.open(PATH, FileAccess.READ)
		_stamp = f.get_as_text().strip_edges() if f != null else ""
		if _stamp == "":
			_stamp = "dev"
	return _stamp


## Whether two stamps are the same game. The commit decides, not the date: the
## room server is deployed and the zip exported minutes apart from the same
## commit, and their stamps differ only in the time they were made.
static func same_game(a: String, b: String) -> bool:
	if a == b:
		return true
	var ca := commit(a)
	return ca != "" and ca == commit(b)


## The commit hash inside a stamp ("2026-12-10.2011-2cac50f9-local" -> "2cac50f9"),
## or "" for one with none ("dev").
static func commit(s: String) -> String:
	var re := RegEx.create_from_string("(?:^|-)([0-9a-f]{7,40})(?:-|$)")
	var m := re.search(s)
	return m.get_string(1) if m != null else ""
