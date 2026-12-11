shader_type spatial;
// A rock torn up out of the lava (Nick, 2026-12-11: "lava rocks come up from
// the lava and float around the jackal" while it blocks). A low sphere pushed
// into a lump by noise and shaded flat, so it reads as broken basalt. No glow
// (Nick, 2026-12-11: "remove the glow from the rocks"): plain dark stone,
// lit by the scene.
render_mode cull_back, specular_disabled, fog_disabled;

uniform float seed = 0.0;

varying vec3 v_dir;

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
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	// A lump, not a ball: big slow bulges and a flatter side.
	float n = fbm(d * 1.4 + vec3(seed * 7.0, seed * 3.0, 0.0));
	// Hard, uneven lumps: chopped by a few big flat cuts.
	float cut = max(max(dot(d, normalize(vec3(0.6, 0.3, 0.2) + seed)), dot(d, normalize(vec3(-0.4, -0.7, 0.3)))), 0.0);
	VERTEX = VERTEX * (0.45 + n * 1.2 - cut * 0.25) * vec3(1.15, 0.75, 0.95);
	v_dir = d;
}

void fragment() {
	// Flat facets: broken stone, not a smooth pebble.
	vec3 fn = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = dot(fn, VIEW) < 0.0 ? -fn : fn;
	vec3 p = v_dir + vec3(seed * 5.0, 0.0, seed * 2.0);
	ALBEDO = vec3(0.11, 0.09, 0.085) * (0.65 + fbm(p * 9.0) * 0.7);
	ROUGHNESS = 0.92;
}
