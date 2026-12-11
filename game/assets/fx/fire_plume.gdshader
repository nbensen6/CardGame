shader_type spatial;
// One billow of the jackal's fire (Nick, 2026-12-11: "a lot of 2d effects ...
// i want it to look like a plume of fire coming at you"). A real sphere,
// swollen out of shape by moving noise, so the fire has depth and turns as
// you look at it: white-hot where you look into it, red at its rim, and,
// as it ages, cooling from yellow through red to a wisp of dark smoke.
//
// On particles (combat_3d._flames) the age is the particle's own;
// age_override >= 0 fixes it for a single puff.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float age_override = -1.0;
uniform float seed = 0.0;
uniform float strength = 1.0;
uniform float hot = 0.0;          // added heat: the charge in the jaw burns hotter
uniform float cool = 0.8;         // heat lost over a life
uniform float fade_start = 0.7;   // the age it starts to vanish at

varying float v_age;
varying float v_seed;
varying vec3 v_obj;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

vec3 fire_ramp(float h) {
	vec3 c = mix(vec3(0.3, 0.03, 0.0), vec3(0.9, 0.14, 0.01), smoothstep(0.0, 0.3, h));
	c = mix(c, vec3(1.0, 0.45, 0.04), smoothstep(0.25, 0.55, h));
	c = mix(c, vec3(1.0, 0.8, 0.25), smoothstep(0.5, 0.8, h));
	c = mix(c, vec3(1.0, 0.97, 0.85), smoothstep(0.8, 1.05, h));
	return c;
}

void vertex() {
	v_age = age_override >= 0.0 ? age_override : INSTANCE_CUSTOM.y;
	v_seed = seed + float(INSTANCE_ID) * 0.6180339;
	vec3 dir = normalize(VERTEX);
	// Lumpy, boiling: the surface pushed in and out by noise that rolls
	// through it, more as the billow grows loose with age.
	float n = fbm(dir * 2.3 + vec3(v_seed * 11.0, -TIME * 1.6, v_seed * 5.0));
	VERTEX += NORMAL * (n - 0.45) * length(VERTEX) * (0.9 + v_age * 0.8);
	v_obj = VERTEX / max(length(VERTEX), 1e-4);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = fbm(v_obj * 3.4 + vec3(v_seed * 3.0, -TIME * 2.4, 0.0));
	float heat = 0.25 + facing * 0.85 + (n - 0.5) * 1.1 - v_age * cool + hot;
	vec3 col = fire_ramp(heat);
	// Burned out, it is smoke.
	col = mix(col, vec3(0.13, 0.07, 0.06), smoothstep(0.2, -0.15, heat));
	ALBEDO = col * (1.0 + smoothstep(0.8, 1.15, heat) * 0.7);
	// Soft at the rim, so the billows melt into each other; thinning as it goes.
	float a = smoothstep(0.0, 0.5, facing) * smoothstep(-0.6, -0.05, heat);
	a *= 1.0 - smoothstep(fade_start, 1.0, v_age);
	a *= smoothstep(0.0, 0.06, v_age) * 0.6 + 0.4;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
