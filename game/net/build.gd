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
