shader_type spatial;
// Where a drop off a pillar lands in the lake (lava_drips.tscn): a bright
// blot that spreads into a broken ring and fades. On a flat plane; the
// particle's scale curve does the spreading, its colour ramp the fading.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float heat = 2.4;

varying float v_seed;

void vertex() {
	// One particle's own lumps, from where it landed.
	v_seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.371, 0.713)));
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// Broken, not a perfect circle: the ring is lumpier one way than another.
	float seed = floor(v_seed * 97.0);
	float lump = 1.0 + 0.05 * sin(a * 3.0 + hash(seed) * 6.28) + 0.035 * sin(a * 7.0 + seed);
	// Thinner as it spreads, and gappy: the ring breaks up as it cools.
	float ring = exp(-pow((r - 0.7 * lump) / 0.07, 2.0))
		* (0.55 + 0.45 * sin(a * 9.0 + hash(seed + 3.0) * 6.28));
	// The blot in the middle is gone by the time the ring is out.
	float blot = exp(-pow(r / 0.32, 2.0)) * smoothstep(0.35, 0.9, COLOR.a);
	vec3 c = COLOR.rgb * heat;
	ALBEDO = mix(c, c + vec3(0.5, 0.4, 0.25), blot);
	ALPHA = clamp(ring * 0.85 + blot, 0.0, 1.0) * COLOR.a * (1.0 - smoothstep(0.92, 1.0, r));
}
