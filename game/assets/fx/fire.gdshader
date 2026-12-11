shader_type spatial;
// The jackal's fire (Nick, 2026-12-11: "the fire ball looks really low
// quality"). Painted sprites read as a flat sticker on a card and went soft
// up close, so the fire is computed: 3D noise, boiling and rising, turned
// into heat and the heat into fire colour. Crisp at any distance, never the
// same twice, and it keeps moving.
//
// mode 0, BALL: on a camera-facing quad, a roiling ball whose flame tongues
//   lick outward from a white-hot middle. `burn` eats it from the outside in,
//   so the impact can blow it up and let it burn out.
// mode 1, WALL: round a cylinder, flame tongues climbing from the ground and
//   tearing off at the top.
//
// Mixed, not added: added over the bright lava every flame read as white.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform float strength = 1.0;      // overall opacity, tweened to fade out
uniform float burn = 0.0;          // 0 = whole, 1 = burned away
uniform float speed = 1.0;         // how fast it boils
uniform float wraps = 4.0;         // wall: flame columns round the cylinder
uniform float seed = 0.0;
uniform float heat_gain = 1.0;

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
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// Heat 0..1+ to fire: smoke-dark red, red, orange, yellow, white-hot.
vec3 fire_ramp(float h) {
	vec3 c = mix(vec3(0.25, 0.02, 0.0), vec3(0.85, 0.12, 0.01), smoothstep(0.0, 0.3, h));
	c = mix(c, vec3(1.0, 0.42, 0.03), smoothstep(0.25, 0.55, h));
	c = mix(c, vec3(1.0, 0.78, 0.2), smoothstep(0.5, 0.8, h));
	c = mix(c, vec3(1.0, 0.97, 0.8), smoothstep(0.8, 1.05, h));
	return c;
}

void vertex() {
	if (mode == 0) {
		// Camera-facing, keeping the node's scale.
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(sc.x, 0, 0, 0), vec4(0, sc.y, 0, 0), vec4(0, 0, sc.z, 0), vec4(0, 0, 0, 1));
	}
}

void fragment() {
	float t = TIME * speed + seed * 31.0;
	float heat;
	if (mode == 0) {
		vec2 p = (UV - 0.5) * 2.0;
		float d = length(p);
		vec2 dir = p / max(d, 1e-4);
		// Noise flowing outward from the middle and turning slowly: tongues
		// that lick out and curl, with no seam round the circle.
		float n = fbm(vec3(dir * 1.6, d * 2.2 - t * 1.6) + vec3(0.0, 0.0, t * 0.25));
		float m = fbm(vec3(p * 3.0, t * 0.9));
		heat = 1.25 - d * 1.45 + (n - 0.5) * 1.3 * smoothstep(0.1, 0.9, d) + (m - 0.5) * 0.35;
		// Burning away unevenly, so it tears into tongues rather than
		// shrinking as a disc.
		heat -= burn * (0.5 + m * 1.4 + d * 0.5);
	} else {
		float h = 1.0 - UV.y;   // 0 at the ground, 1 at the top
		vec3 q = vec3(UV.x * wraps, h * 1.4 - t * 1.4, t * 0.3);
		float n = fbm(q * vec3(1.0, 1.6, 1.0) + vec3(seed * 5.0, 0.0, 0.0));
		heat = 1.15 - h * 1.5 + (n - 0.5) * 1.6;
		heat *= smoothstep(0.0, 0.06, h);   // no hard line where it meets the ground
		heat -= burn * 1.1;
	}
	heat *= heat_gain;
	ALBEDO = fire_ramp(heat) * (1.0 + smoothstep(0.7, 1.1, heat) * 0.6);
	ALPHA = clamp(smoothstep(0.02, 0.32, heat) * strength, 0.0, 1.0);
}
