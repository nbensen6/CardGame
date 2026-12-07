class_name LiveWindow
extends SubViewport
## A rare's 3D window drawn live from its layers, for the big inspected card
## (Nick, 2026-12-07: "if possible give the 3d effect all the way while you are
## rotating"). The pre-rendered sheet stops at its last view; this keeps going
## to edge-on, tips with the card up and down too, and uses the full-size layers.
##
## It is tools/blender/rare3d.py's construction done in 2D. Under that script's
## orthographic camera a turn is exactly a sideways slide of each plane in
## proportion to its depth, so the same numbers give the same picture: each
## layer `<id>_N.png` (1 farthest) is drawn `span` times the window's size,
## centred, darkened by `dim`, and slid by `t * throw` window-widths. The depth
## settings come from the sheet's sidecar json, so live and sheet agree.

const CARD_ART := "res://assets/cardart/"
const CARD_ART_3D := "res://assets/cardart3d/"
## rare3d.py's constants, for sidecars written before it recorded them.
const DEPTH := 0.38
const FG_DEPTH := 0.10
## Drawn at twice the painting's size, so the big card stays sharp.
const RES := 2.0
## How far turn() goes: twice and a bit the sheet's last view. The layers keep
## the sheet's size, so head-on the two match; past the sheet each layer
## carries on as its own mirror image, which only the far forest ever shows,
## and only at the side the card is turning away from.
const T_MAX := 2.2

var _layers: Array[Sprite2D] = []
var _throws: PackedFloat32Array = []
var _w := 620.0


## The card's live window, or null if it has no layers (most rares are one flat
## painting, and the sheet already does those justice).
static func make(id: String) -> LiveWindow:
	var paths: PackedStringArray = []
	var i := 1
	while ResourceLoader.exists("%s%s_%d.png" % [CARD_ART, id, i]):
		paths.append("%s%s_%d.png" % [CARD_ART, id, i])
		i += 1
	if paths.is_empty():
		return null
	var grid := _sidecar(CARD_ART_3D + id + ".json")
	var shift := float(grid.get("parallax", 0.30))
	var far := float(grid.get("far", DEPTH))
	var near := float(grid.get("near", FG_DEPTH))
	var lw := LiveWindow.new()
	lw.name = "LiveWindow"
	lw.transparent_bg = false
	lw.disable_3d = true
	lw.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var first := load(paths[0]) as Texture2D
	var art := first.get_size() if first != null else Vector2(620, 870)
	lw._w = art.x * RES
	lw.size = Vector2i((art * RES).round())
	var n := paths.size()
	for k in n:
		var f: float = 1.0 if n == 1 else 1.0 - float(k) / float(n - 1)
		var depth := near + (far - near) * f
		var throw := shift * 0.5 * (depth / DEPTH)
		var span := 1.0 + 2.0 * absf(throw) + 0.04
		var dim := 0.84 + 0.16 * (1.0 - f)
		var s := Sprite2D.new()
		s.texture = load(paths[k])
		s.centered = true
		s.position = Vector2(lw.size) * 0.5
		s.scale = Vector2.ONE * span * RES * art.x / maxf(float(s.texture.get_width()), 1.0)
		s.modulate = Color(dim, dim, dim)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		s.texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
		var ts := s.texture.get_size()
		s.region_enabled = true
		s.region_rect = Rect2(-ts * 0.25, ts * 1.5)
		lw.add_child(s)
		lw._layers.append(s)
		lw._throws.append(throw)
	return lw


## Slide the layers for a turn of `t` (-1 seen from the left .. +1 from the
## right, the sheet's convention) and a tip of `v` (-1 seen from above .. +1
## from below). Past +-1 is past the sheet's last view; both stop at T_MAX.
func turn(t: float, v: float = 0.0) -> void:
	var c := Vector2(size) * 0.5
	t = clampf(t, -T_MAX, T_MAX)
	v = clampf(v, -T_MAX, T_MAX)
	for k in _layers.size():
		_layers[k].position = c + Vector2(t, v) * _throws[k] * _w


static func _sidecar(path: String) -> Dictionary:
	var d: Variant = null
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is JSON:
			d = (res as JSON).data
	if typeof(d) != TYPE_DICTIONARY and FileAccess.file_exists(path):
		d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if typeof(d) == TYPE_DICTIONARY else {}
