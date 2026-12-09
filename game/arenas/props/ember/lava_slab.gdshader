shader_type spatial;
// A crust slab in the lava lake (lava_slabs.gd): warm grey-brown basalt on
// top, darker down its sides, glowing orange where it sits in the melt and
// along its upper edge where the melt's light catches it. UV.y is height:
// 1 the top, 0 the foot (lava_slabs.gd writes it).
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://arenas/props/ember/lava_swell.gdshaderinc"

// The same swells as the lake (lava_lake.gdshader), so the slabs ride them.
uniform vec2 flow_dir = vec2(0.3, 1.0);
uniform float swell = 1.0;

uniform vec4 top_color : source_color = vec4(0.3, 0.24, 0.21, 1.0);
uniform vec4 side_color : source_color = vec4(0.1, 0.085, 0.08, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.42, 0.08, 1.0);
uniform float glow = 2.4;

varying vec3 wpos;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 g;
	float h = lava_swell(w.xz, TIME, flow_dir, swell, g);
	VERTEX.y += h;
	wpos = w + vec3(0.0, h, 0.0);
}

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + 32768);
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = h * 1597334677u;
	return float(h >> 8u) / 16777216.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// UV.y: 1 the top, 0.9 the bevel, 0.85..0 down the wall (lava_slabs.gd).
	// UV.x: metres above the melt.
	float h = UV.y;
	float above = UV.x;
	float on_top = step(0.97, h);
	float on_bevel = step(0.88, h) * (1.0 - on_top);
	float grit = noise(wpos.xz * 2.5) * 0.6 + noise(wpos.xz * 7.0) * 0.4;
	// Columnar grain down the walls.
	float grain = noise(vec2((wpos.x + wpos.z) * 4.0, wpos.y * 0.6));
	vec3 c = mix(side_color.rgb * (0.75 + 0.5 * grain), top_color.rgb, smoothstep(0.85, 0.97, h));
	c *= 0.8 + 0.35 * grit;
	// The bevel catches the light: a pale chipped edge round each top.
	c = mix(c, top_color.rgb * 1.35, on_bevel * 0.6);
	// Cracks across the top: dark seams with a faint hot line in some.
	float seam = abs(noise(wpos.xz * 0.7) - 0.5) + 0.35 * abs(noise(wpos.xz * 1.9 + 4.0) - 0.5);
	float crack = 1.0 - smoothstep(0.0, 0.035, seam);
	c *= 1.0 - crack * on_top * 0.55;
	// Glow: strongest right at the melt line, gone a metre up the wall.
	float foot = exp(-max(above, 0.0) * 6.0) * (1.0 - on_top);
	// Rough facets on the tops: a bumpy height tilts the normal.
	vec2 q = wpos.xz * 1.3;
	float e = 0.08;
	float b0 = noise(q) + 0.5 * noise(q * 2.7);
	float bx = noise(q + vec2(e, 0.0)) + 0.5 * noise((q + vec2(e, 0.0)) * 2.7);
	float bz = noise(q + vec2(0.0, e)) + 0.5 * noise((q + vec2(0.0, e)) * 2.7);
	vec3 nw = normalize(vec3(-(bx - b0) / e * 0.35, 1.0, -(bz - b0) / e * 0.35));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(nw, 0.0)).xyz, on_top));
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	// Warm fill on tops and bevels, as the lake's glow would give them.
	float upward = smoothstep(0.85, 1.0, h);
	EMISSION = glow_color.rgb * glow * (foot * 0.9 + crack * on_top * 0.12)
		+ top_color.rgb * vec3(0.55, 0.4, 0.3) * upward * 0.3;
}
