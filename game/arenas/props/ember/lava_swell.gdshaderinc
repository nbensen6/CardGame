// Slow heavy swells rolling across the lava lake (Nick, 2026-12-09: "make the
// lava flow instead of being a flat surface"). Shared by the lake sheet and the
// 3D crust slabs, so the slabs ride the same swells as the melt around them.
//
// Four sines, each a bulge a few metres to a couple of dozen long, all rolling
// roughly the way the lake drifts (toward the camera), at the pace of something
// thick. Returns the height in metres; grad gets its slope (dh/dx, dh/dz).

float lava_swell(vec2 xz, float t, vec2 flow_dir, float amount, out vec2 grad) {
	vec2 d = normalize(flow_dir);
	vec2 s = vec2(d.y, -d.x);
	// direction, wavelength (m), height (m), speed (m/s)
	vec2 dirs[4] = vec2[4](d, normalize(d + s * 0.6), normalize(d - s * 0.8), normalize(d * 0.4 + s));
	vec4 lens = vec4(23.0, 13.0, 8.5, 17.0);
	vec4 amps = vec4(0.42, 0.22, 0.1, 0.18);
	vec4 spds = vec4(1.1, 0.8, 0.6, 0.5);
	float h = 0.0;
	grad = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		float k = 6.2831853 / lens[i];
		float ph = k * (dot(xz, dirs[i]) - spds[i] * t) + float(i) * 1.7;
		h += amps[i] * sin(ph);
		grad += amps[i] * k * cos(ph) * dirs[i];
	}
	grad *= amount;
	return h * amount;
}
