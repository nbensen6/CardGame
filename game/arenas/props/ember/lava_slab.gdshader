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

uniform vec4 top_color : source_color = vec4(0.5, 0.4, 0.33, 1.0);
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
	float h = UV.y;
	float grit = noise(wpos.xz * 2.5) * 0.6 + noise(wpos.xz * 7.0) * 0.4;
	vec3 c = mix(side_color.rgb, top_color.rgb, smoothstep(0.75, 0.95, h));
	c *= 0.8 + 0.35 * grit;
	// Hairline cracks across the top, faintly hot.
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(noise(wpos.xz * 0.9) - 0.5));
	float top = step(0.97, h);
	// Glow: strong at the foot, where it meets the melt, fading up the side.
	float foot = pow(1.0 - h, 3.0);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	// A little warm light on the tops, as the lake's glow would give them.
	float upward = smoothstep(0.85, 1.0, h);
	EMISSION = glow_color.rgb * glow * (foot * 0.9 + crack * top * 0.25)
		+ top_color.rgb * vec3(0.55, 0.4, 0.3) * upward * 0.5;
}
