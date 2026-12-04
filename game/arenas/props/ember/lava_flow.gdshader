shader_type spatial;
render_mode unshaded, cull_disabled;

// A flat sheet of lava for the Cinder Jackal's set (arenas/props/ember/):
// the river the jackal stands in, and the melt that shows through the floor's
// cracks. Same look as assets/3d/lava.gdshader (a hot body under a slower dark
// crust) but measured in world x/z and flowing along `flow_dir`, so the sheet
// can be any size and moved or scaled freely.

uniform vec4 crust_color : source_color = vec4(0.16, 0.025, 0.01, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.36, 0.04, 1.0);
uniform vec4 white_color : source_color = vec4(1.0, 0.82, 0.38, 1.0);
uniform float gain : hint_range(0.5, 4.0) = 1.35;
// World units per second, and which way (x, z).
uniform float flow = 0.35;
uniform vec2 flow_dir = vec2(1.0, 0.15);
// Noise cells per world unit.
uniform float scale = 0.07;
uniform float crust : hint_range(0.0, 1.0) = 0.5;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float w = 0.5;
	for (int k = 0; k < 3; k++) {
		v += w * vnoise(p);
		p = p * 2.03 + vec2(17.0, 5.0);
		w *= 0.5;
	}
	return v;
}

void fragment() {
	float t = TIME;
	vec2 q = wpos.xz * scale;
	vec2 along = normalize(flow_dir) * t * flow * scale;
	vec2 warp = vec2(fbm(q + vec2(t * 0.05, 0.0)), fbm(q + vec2(3.1, t * 0.04)));
	float body = fbm((q - along) * 1.3 + warp * 1.4);
	float skin = fbm((q - along * 0.5) * 0.9 + vec2(0.0, 9.0));
	vec3 c = mix(hot_color.rgb, white_color.rgb, smoothstep(0.55, 0.8, body));
	float crusted = smoothstep(crust - 0.06, crust + 0.10, skin) * (1.0 - smoothstep(0.62, 0.78, body));
	c = mix(c, crust_color.rgb, crusted * 0.9);
	ALBEDO = c * gain;
}
