shader_type spatial;
// The lava lake (Nick, 2026-12-05, after an AI reference video: "I do like how
// the environment looks. specifically mountain/stones/lava/sky"). Unlike
// lava_flow (a flat unlit sheet with a dark crust), this is a smooth, bright,
// glossy lake: it glows by itself, and its surface is a near-mirror, so the
// pillars and the dusk sky reflect in it (screen-space reflections in the
// arena's Environment, the sky's radiance where SSR has nothing).
render_mode diffuse_burley, specular_schlick_ggx, cull_back, shadows_disabled;

uniform vec4 deep_color : source_color = vec4(0.62, 0.12, 0.02, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.46, 0.08, 1.0);
uniform vec4 bright_color : source_color = vec4(1.0, 0.68, 0.25, 1.0);
uniform vec4 vein_color : source_color = vec4(0.45, 0.08, 0.02, 1.0);
uniform float glow = 1.15;
// How much of the glow gives way to the mirror at a grazing angle.
uniform float mirror = 0.8;
uniform float roughness_amt = 0.06;
// The slow churn: world units per second, noise cells per world unit.
uniform float flow = 0.25;
uniform vec2 flow_dir = vec2(0.3, 1.0);
uniform float scale = 0.035;
// Thin dark veins of cooling skin, how many.
uniform float veins = 0.5;
// Ripples that wobble the reflections.
uniform float ripple = 0.25;
uniform float ripple_scale = 0.45;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// An integer hash of the noise cell. The old fract(sin(dot(p, ..)) * 43758)
// lost precision once p grew (far clouds near the horizon, far lava), and
// whole runs of cells came out alike: blocky, stair-stepped noise (Nick,
// 2026-12-06: "why is the lava and sky so blocky?").
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h) * (1.0 / 4294967295.0);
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
	for (int k = 0; k < 4; k++) {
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
	vec2 warp = vec2(fbm(q * 0.7 + vec2(t * 0.02, 0.0)), fbm(q * 0.7 + vec2(4.3, t * 0.017)));
	float body = fbm((q - along) + warp * 1.6);
	// Soft bands: deep red-orange, hot orange, pale yellow where it is hottest.
	vec3 c = mix(deep_color.rgb, hot_color.rgb, smoothstep(0.32, 0.6, body));
	c = mix(c, bright_color.rgb, smoothstep(0.62, 0.85, body));
	// Veins: thin lines where a second, slower field crosses a level.
	float skin = fbm((q - along * 0.4) * 2.2 + warp * 0.8 + vec2(9.0, 2.0));
	float vein = 1.0 - smoothstep(0.0, 0.035, abs(skin - 0.5));
	c = mix(c, vein_color.rgb, vein * veins);
	// Ripples: a small slope from two drifting noise fields.
	vec2 r = wpos.xz * ripple_scale;
	float e = 0.15;
	float h0 = vnoise(r + vec2(t * 0.3, 0.0)) + vnoise(r * 1.7 - vec2(0.0, t * 0.25));
	float hx = vnoise(r + vec2(e, 0.0) + vec2(t * 0.3, 0.0)) + vnoise((r + vec2(e, 0.0)) * 1.7 - vec2(0.0, t * 0.25));
	float hz = vnoise(r + vec2(0.0, e) + vec2(t * 0.3, 0.0)) + vnoise((r + vec2(0.0, e)) * 1.7 - vec2(0.0, t * 0.25));
	vec3 n = normalize(vec3(-(hx - h0) / e * ripple * 0.1, 1.0, -(hz - h0) / e * ripple * 0.1));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = c * 0.15;
	ROUGHNESS = roughness_amt;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	EMISSION = c * glow * (1.0 - fres * mirror);
}
