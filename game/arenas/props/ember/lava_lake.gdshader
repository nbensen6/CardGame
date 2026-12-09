shader_type spatial;
// The lava lake (Nick, 2026-12-05, after an AI reference video: "I do like how
// the environment looks. specifically mountain/stones/lava/sky"). Unlike
// lava_flow (a flat unlit sheet with a dark crust), this is a smooth, bright,
// glossy lake: it glows by itself, and its surface is a near-mirror, so the
// pillars and the dusk sky reflect in it (screen-space reflections in the
// arena's Environment, the sky's radiance where SSR has nothing).
//
// Then (Nick, 2026-12-08: "work on the lava to make it higher quality"): the
// lake was one soft orange haze from shore to cliffs. It now wears the same
// melt as the pillars (lava_melt.gdshaderinc): crust plates drifting on it,
// cracked apart, the cracks glowing hottest; big slow patches where the skin
// has torn open to bare melt; the crust rough and dark, the melt the mirror.
render_mode diffuse_burley, specular_schlick_ggx, cull_back, shadows_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"

uniform vec4 hot_color : source_color = vec4(1.0, 0.4, 0.06, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform float glow = 1.6;
// How much of the glow gives way to the mirror at a grazing angle.
uniform float mirror = 0.7;
// Plates per metre is lava_melt's 3.8 times this.
uniform float plate_scale = 0.32;
// Drift, metres per second, along flow_dir.
uniform float flow = 0.06;
uniform vec2 flow_dir = vec2(0.3, 1.0);
// How much skin the lake carries (0 bare melt .. 1 crusted over) and how
// cooled that skin is; `patch_scale` the size of the open patches.
uniform float crust = 0.95;
uniform float cool = 0.9;
uniform float patch_scale = 0.03;
uniform float relief = 0.6;
// Where, in metres from the camera, the plates start and finish fading.
uniform float fade_near = 6.0;
uniform float fade_far = 26.0;
// Ripples that wobble the reflections on the melt.
uniform float ripple = 0.25;
uniform float ripple_scale = 0.45;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	// Rotate the world so lava_temp's "down the flow" (+y) runs along flow_dir.
	vec2 d = normalize(flow_dir);
	vec2 w = vec2(d.y * wpos.x - d.x * wpos.z, d.x * wpos.x + d.y * wpos.z);
	// Bend the plate grid so the cells tear in ragged shapes, not tiles.
	w += (vec2(lm_fbm(w * 0.22), lm_fbm(w * 0.22 + 7.1)) - 0.5) * 4.0;
	// Open patches: where a big slow field is high the skin has torn away.
	float open = smoothstep(0.55, 0.78, lm_fbm(w * patch_scale + vec2(t * 0.004, 0.0)));
	float h;
	// The plates fade to their average glow going away, by distance: past
	// fade_far metres a plate is a few pixels and its edges only shimmer and
	// alias into steps. lava_temp_px fades over 0.035..0.12 of `px * 3.8`.
	float px = mix(0.0092, 0.031, smoothstep(fade_near, fade_far, length(VERTEX)));
	float temp = lava_temp_px(w * plate_scale, t, flow * plate_scale, cool * (1.0 - open * 0.7),
		crust * (1.0 - open), 0.37, px, h);
	// Rafts: big sheets of set crust, dark with glowing rims, so the far lake
	// (where the plates average away) still has shape and is not one band.
	float raft_f = lm_fbm(w * patch_scale * 1.7 + vec2(3.1, t * 0.003));
	float raft = smoothstep(0.42, 0.3, raft_f) * (1.0 - open);
	float raft_rim = smoothstep(0.3, 0.42, raft_f) * smoothstep(0.5, 0.42, raft_f);
	temp = mix(temp, 0.16 + 0.1 * lm_noise(w * 1.3), raft);
	temp = max(temp, raft_rim * 0.7 * (1.0 - open));
	h *= 1.0 - raft;
	vec3 c = lava_ramp(temp, hot_color.rgb, core_color.rgb);
	float hot = lava_glow(temp);
	// Ripples on the melt only; the crust is solid.
	vec2 r = wpos.xz * ripple_scale;
	float e = 0.15;
	float h0 = lm_noise(r + vec2(t * 0.3, 0.0)) + lm_noise(r * 1.7 - vec2(0.0, t * 0.25));
	float hx = lm_noise(r + vec2(e, 0.0) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(e, 0.0)) * 1.7 - vec2(0.0, t * 0.25));
	float hz = lm_noise(r + vec2(0.0, e) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(0.0, e)) * 1.7 - vec2(0.0, t * 0.25));
	float melt = smoothstep(0.35, 0.6, temp);
	float rp = ripple * 0.1 * melt;
	vec3 n = normalize(vec3(-(hx - h0) / e * rp, 1.0, -(hz - h0) / e * rp));
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// The bump comes from screen-space slopes, which go blocky (2x2 pixel
	// steps) once a plate is a few pixels across: near the shore only.
	float near = 1.0 - smoothstep(8.0, 30.0, length(VERTEX));
	NORMAL = near > 0.001 ? lava_bump(nv, VERTEX, h, relief * near) : nv;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// Crust: dark, rough rock that catches the light. Melt: a glossy mirror.
	ALBEDO = mix(vec3(0.07, 0.04, 0.035), c * 0.15, melt);
	ROUGHNESS = mix(0.7, 0.06, melt);
	METALLIC = 0.0;
	SPECULAR = mix(0.3, 0.9, melt);
	EMISSION = c * hot * glow * (1.0 - fres * mirror * melt);
}
