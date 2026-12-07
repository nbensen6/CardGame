## tools/card_shot.gd — one card, rendered alone, to hold against Card Lab.
##   Godot --path game --script res://tools/card_shot.gd -- id=hop char=frog kw=height,rhythm scale=2.6 out=C:/x.png
## borderless=1 renders the full-bleed pull instead of the framed card.
## kw= the keyword ids to mark up (the host sends these; a bare card has none).
## Windowed: run it only while game/override.cfg is in place (off the main screen).
extends SceneTree
func _init() -> void:
	var id := "tongue_snap"; var ch := "frog"; var out := "user://card.png"; var sc := 2.1; var kws: Array = []; var bl := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("id="): id = a.substr(3)
		if a.begins_with("char="): ch = a.substr(5)
		if a.begins_with("out="): out = a.substr(4)
		if a.begins_with("scale="): sc = float(a.substr(6))
		if a == "borderless=1": bl = true
		if a.begins_with("kw="):
			for k in a.substr(3).split(","): kws.append({"id": k})
	root.size = Vector2i(1000, 640)
	var bg := ColorRect.new(); bg.color = Color("111111"); bg.size = Vector2(1000, 640); root.add_child(bg)
	await process_frame
	var d: Dictionary = Content.make_card(id).to_dict()
	d["character"] = ch
	d["index"] = 0
	d["playable"] = true
	d["borderless"] = bl
	if not kws.is_empty(): d["keywords"] = kws
	var cv := CardView.new()
	var holder := Control.new(); holder.position = Vector2(10, 5); holder.scale = Vector2(sc, sc)
	root.add_child(holder)
	holder.add_child(cv)
	cv.setup(d, true, false)
	for _i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("CARDSHOT ", out, " size ", cv.size)
	quit()
