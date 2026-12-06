shader_type spatial;
// A molten drop (lava_drips.tscn): unlit, its particle colour pushed past 1 so
// the arena's glow blooms it like the lava seams it fell from.
render_mode unshaded, cull_back, fog_disabled;

uniform float heat = 1.7;

void fragment() {
	ALBEDO = COLOR.rgb * heat;
}
