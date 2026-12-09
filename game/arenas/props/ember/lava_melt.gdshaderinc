// The look of moving lava, shared by everything molten on the pillars: the
// strands (lava_strand.gdshader), the rock's seams (painted_rock.gdshader
// "molten") and the falling drops (lava_blob.gdshader). Nick, 2026-12-06:
// "work on making the lava look higher quality".
//
// Real lava reads as two things: a hot melt that streaks along the way it
// runs, and a skin of crust plates riding on it, cracked apart, the cracks
// glowing brightest because the melt shows through them. So:
//   - melt: domain-warped noise, stretched along the flow;
//   - plates: Voronoi cells carried down with it, more and bigger as it
//     cools, each either crusted over or still molten;
//   - cracks: the cells' edges, glowing;
//   - colour: one temperature ramp, crust black through red, orange and
//     yellow to white, tinted by the pillar's own hot and core colours.
// lava_temp() also returns a height (plates up, cracks down) for bumping
// the surface, so the crust catches the light.

float lm_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + 32768);
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = h * 1597334677u;
	return float(h >> 8u) / 16777216.0;
}

vec2 lm_hash2(vec2 p) {
	return vec2(lm_hash(p), lm_hash(p + vec2(17.0, 59.0)));
}

float lm_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(lm_hash(i), lm_hash(i + vec2(1.0, 0.0)), f.x),
		mix(lm_hash(i + vec2(0.0, 1.0)), lm_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float lm_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * lm_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v / 0.875;
}

// x: distance to the nearest cell centre, y: distance to the nearest edge,
// z: that cell's id 0..1.
vec3 lm_voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mg;
	vec2 mr;
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + lm_hash2(n + g) * 0.85 - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	float ed = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + lm_hash2(n + g) * 0.85 - f;
			if (dot(mr - r, mr - r) > 0.0001) {
				ed = min(ed, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec3(sqrt(md), ed, lm_hash(n + mg + vec2(3.0, 7.0)));
}

// How hot the lava is at `p`: x across the flow and y down it, in metres.
// `cool` 0 fresh melt .. 1 nearly set; `crust` how much skin it carries.
// Returns 0 (black crust) .. 1 (white hot); `height` 0 (crack) .. 1 (plate top).
// lava_temp with the size of a pixel (in `p` units) given, not measured.
// fwidth is one value per 2x2 pixel block, so on a surface seen nearly edge-on
// (the lava lake) the far fade stepped in blocks; the lake works its pixel
// size out smoothly from distance and angle instead (2026-12-08).
float lava_temp_px(vec2 p, float time, float speed, float cool, float crust, float seed, float px, out float height) {
	vec2 q = vec2(p.x, p.y - time * speed) + seed * 17.0;
	// The melt: streaky along the flow, warped so the streaks wander.
	vec2 warp = vec2(lm_fbm(q * vec2(1.6, 0.7)), lm_fbm(q * vec2(1.6, 0.7) + 5.3)) - 0.5;
	float melt = lm_fbm(vec2(q.x * 5.0, q.y * 1.4) + warp * 1.6);
	// Fresh surges: bands of hotter melt sliding down.
	float surge = smoothstep(0.6, 1.0, sin(q.y * 2.6 + warp.x * 4.0) * 0.5 + 0.5);
	float hot_melt = 0.5 + 0.34 * melt + 0.16 * surge;
	// The plates, carried with the melt; more of them as it cools. One size
	// everywhere: scaled by `cool`, which changes across a strand, the cells
	// were squeezed to specks toward its edges (Nick, 2026-12-06).
	vec3 v = lm_voronoi(q * 3.8 + warp * 0.6);
	float chance = clamp(crust * mix(0.2, 0.92, cool), 0.0, 1.0);
	float plated = step(v.z, chance);
	// A plate is skin that still glows a dull red (Nick, 2026-12-06: up
	// close, black plates read as "black lines in it"), hotter toward its
	// rim, each plate a little different; it melts softly into the crack
	// round it rather than ending on a hard edge.
	float rim = smoothstep(0.0, 0.2, v.y);
	float cw = mix(0.16, 0.08, cool);
	float crack = 1.0 - smoothstep(0.0, cw, v.y);
	float skin = 0.3 + 0.16 * (1.0 - rim) - 0.1 * v.z * cool + 0.06 * lm_noise(q * 6.0);
	float t = mix(hot_melt, skin, plated * smoothstep(cw * 0.4, cw * 1.6, v.y));
	// The melt in a crack shows hottest.
	t = max(t, crack * plated * (0.66 + 0.26 * melt));
	t -= cool * 0.12 * (1.0 - plated);
	height = plated * rim * (1.0 - crack) * (0.7 + 0.3 * lm_noise(q * 9.0));
	// Far away a plate is a pixel or two and the pattern turns to speckle:
	// fade it to what it averages out to, melt dimmed by its share of crust.
	// Also where the surface turns away and squeezes the pattern (the sides
	// of a strand): the larger of the two screen directions decides.
	float cells_px = px * 3.8;
	float far = smoothstep(0.035, 0.12, cells_px);
	float avg = mix(hot_melt - cool * 0.12, 0.42, chance * 0.75);
	t = mix(t, avg, far);
	height *= 1.0 - far;
	return clamp(t, 0.0, 1.0);
}

float lava_temp(vec2 p, float time, float speed, float cool, float crust, float seed, out float height) {
	vec2 fw = fwidth(p);
	return lava_temp_px(p, time, speed, cool, crust, seed, max(fw.x, fw.y), height);
}

// Temperature to colour: black crust, deep red, the pillar's hot, its core,
// near white. Emission and albedo both come from here.
vec3 lava_ramp(float t, vec3 hot, vec3 core) {
	vec3 c0 = vec3(0.05, 0.015, 0.01);
	vec3 c1 = vec3(0.45, 0.04, 0.01);
	vec3 c4 = mix(core, vec3(1.0, 0.95, 0.8), 0.3);
	vec3 c = mix(c0, c1, smoothstep(0.08, 0.32, t));
	c = mix(c, hot, smoothstep(0.3, 0.55, t));
	c = mix(c, core, smoothstep(0.55, 0.8, t));
	c = mix(c, c4, smoothstep(0.82, 1.0, t));
	return c;
}

// How much a temperature glows: crust not at all, the melt a lot, and more
// than linearly, so the hottest cracks bloom.
float lava_glow(float t) {
	return smoothstep(0.22, 0.6, t) * (0.3 + 0.85 * t * t);
}

// The crust's relief on the surface normal (view space), from the screen-
// space slope of `h`: plates stand up from the cracks and catch the light.
vec3 lava_bump(vec3 n, vec3 pos, float h, float amount) {
	vec3 dpdx = dFdx(pos);
	vec3 dpdy = dFdy(pos);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	return normalize(abs(det) * n - grad * amount);
}
