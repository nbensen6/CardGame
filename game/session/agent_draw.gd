extends Node
## Keeps an agent's Godot run drawing while its window is minimized.
##
## game/override.cfg starts every agent-driven run minimized, so it takes up
## neither of Nick's screens (2026-12-11: "make sure anytime an agent opens
## godot to test it opens it up in the background"). A minimized window is
## never drawn on its own, and every capture tool waits for a drawn frame
## (RenderingServer.frame_post_draw), so they would hang. This draws each
## frame by hand instead, and only for a tool run (--script) that is
## minimized: a player's game is never touched.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(is_tool_run(OS.get_cmdline_args()))


## The size a capture asked for. A minimized window cannot be resized, so the
## root viewport is held at this size instead, every frame, while minimized.
var _hold := Vector2i.ZERO


func hold_size(size: Vector2i) -> void:
	_hold = size


static func is_tool_run(args: PackedStringArray) -> bool:
	return args.has("--script") or args.has("-s")


func _process(_delta: float) -> void:
	if DisplayServer.get_name() != "headless" \
			and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		if _hold != Vector2i.ZERO and get_tree().root.size != _hold:
			get_tree().root.size = _hold
		RenderingServer.force_draw(true)
