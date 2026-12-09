shader_type spatial;
// The lava lake (Nick, 2026-12-05, after an AI reference video: "I do like how
// the environment looks. specifically mountain/stones/lava/sky"). It glows by
// itself, and its open melt is a near-mirror, so the pillars and the dusk sky
// reflect in it (screen-space reflections in the arena's Environment).
//
// It is open melt only: swirling bands drifting toward the camera on slow
// swells (lava_swell.gdshaderinc). The crust slabs are real meshes on top
// (lava_slabs.gd), painted where wanted with the prop brush. The slabs this
// shader used to paint on the sheet were removed (Nick, 2026-12-09: "remove
// the old lava rocks we had beneath the new ones").
render_mode diffuse_burley, specular_schlick_ggx, cull_back, shadows_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"
#include "res://arenas/props/ember/lava_swell.gdshaderinc"

uniform vec4 hot_color : source_color = vec4(1.0, 0.38, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float glow = 1.6;
// How much of the melt's glow gives way to the mirror at a grazing angle.
uniform float mirror = 0.6;
// Drift in metres per second, and its direction.
uniform float flow = 0.35;
uniform vec2 flow_dir = vec2(0.3, 1.0);
uniform float ripple = 0.25;
uniform float ripple_scale = 0.45;
// The swells (lava_swell.gdshaderinc): 1 is full height, 0 a flat sheet.
uniform float swell = 1.0;

varying vec3 wpos;
varying vec2 swell_grad;
varying float swell_h;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 g;
	float h = lava_swell(w.xz, TIME, flow_dir, swell, g);
	VERTEX.y += h;
	swell_grad = g;
	swell_h = h;
	wpos = w + vec3(0.0, h, 0.0);
}

// The open melt: bright bands swirling round slowly, carried by the flow.
float melt_at(vec2 xz, float t) {
	xz -= normalize(flow_dir) * t * flow;
	vec2 q = xz * 0.18;
	vec2 warp = vec2(lm_fbm(q + vec2(t * 0.03, 0.0)), lm_fbm(q + vec2(5.2, -t * 0.025))) - 0.5;
	float swirl = lm_fbm(q * 1.3 + warp * 2.5);
	float bands = sin(swirl * 22.0 + t * 0.4) * 0.5 + 0.5;
	return 0.48 + 0.2 * swirl + 0.2 * smoothstep(0.6, 0.95, bands);
}

void fragment() {
	float t = TIME;
	// Swell crests skin over and cool; the troughs between them run hot.
	float m = clamp(melt_at(wpos.xz, t) - swell_h * 0.35, 0.0, 1.0);
	vec3 melt_c = lava_ramp(m, hot_color.rgb, core_color.rgb);
	vec2 r = wpos.xz * ripple_scale;
	float e = 0.15;
	float h0 = lm_noise(r + vec2(t * 0.3, 0.0)) + lm_noise(r * 1.7 - vec2(0.0, t * 0.25));
	float hx = lm_noise(r + vec2(e, 0.0) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(e, 0.0)) * 1.7 - vec2(0.0, t * 0.25));
	float hz = lm_noise(r + vec2(0.0, e) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(0.0, e)) * 1.7 - vec2(0.0, t * 0.25));
	float rp = ripple * 0.1;
	vec3 n = normalize(vec3(-(hx - h0) / e * rp - swell_grad.x, 1.0, -(hz - h0) / e * rp - swell_grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = melt_c * 0.15;
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	EMISSION = melt_c * lava_glow(m) * glow * (1.0 - fres * mirror);
}
