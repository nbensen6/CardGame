shader_type spatial;
// A lava fall pouring down a cliff channel (basalt_cliff.tscn, 2026-12-09):
// a strip of melt streaming down, streaked along its fall, crusting a little
// at its edges, glowing; it fades in at the lip and widens into a bright
// foot where it lands. The mesh is a quad: UV.x across, UV.y top (0) to
// bottom (1). `size` is the quad's size in metres, so the streaks keep their
// scale on any strip.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"

uniform vec2 size = vec2(3.0, 30.0);
uniform float speed = 2.2;
uniform vec4 hot_color : source_color = vec4(1.0, 0.42, 0.06, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.8, 0.35, 1.0);
uniform float glow = 2.6;
uniform float seed = 0.0;

void fragment() {
	vec2 p = vec2(UV.x * size.x, UV.y * size.y);
	float h;
	float t = lava_temp(vec2(p.x * 1.6, p.y * 0.25), TIME, speed * 0.25, 0.25, 0.35, seed, h);
	// Edges ragged and wandering; the strip narrows at its lip.
	float wob = (lm_noise(vec2(p.y * 0.4 - TIME * speed * 0.3, seed * 7.0)) - 0.5) * 0.25;
	float across = abs(UV.x - 0.5 + wob) * 2.0;
	float width = mix(0.55, 0.95, smoothstep(0.0, 0.25, UV.y));
	float edge = 1.0 - smoothstep(width - 0.25, width, across);
	// The edges cool a little.
	t = mix(t * 0.75, t, 1.0 - smoothstep(width - 0.45, width, across));
	// A bright foot where it lands.
	float foot = smoothstep(0.85, 1.0, UV.y);
	t = max(t, foot * 0.85);
	float lip = smoothstep(0.0, 0.04, UV.y);
	vec3 c = lava_ramp(t, hot_color.rgb, core_color.rgb);
	ALBEDO = c * (lava_glow(t) * glow + 0.15);
	ALPHA = edge * lip * smoothstep(0.15, 0.35, t);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
