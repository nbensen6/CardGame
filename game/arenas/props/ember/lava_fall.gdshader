shader_type spatial;
// Lava falls pouring down the basalt cliffs (basalt_cliff.tscn; the mesh is
// baked onto the stone by tools/bake_lava_falls.gd). Nick, 2026-12-09: make it
// come out of the rocks, give it flow, add variance.
//
// Down each fall: the melt streams downhill, surges travel down it (the
// stream swells and thins), dark crust flecks ride along, the edges cool and
// fray, and it starts white-hot where it leaves the crack. At the foot it
// spreads into a churning pool.
//
// Variance: every copy of the cliff (painted with the prop brush, or placed by
// hand) shows its own few of the seven falls, each at its own speed. Moving a
// cliff re-rolls which falls it shows.
//
// Vertex COLOR: r the fall's seed, b 1 on the pool. UV on a fall: x across,
// y distance from the crack in cliff units. UV on a pool: its disc.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"

// Down the fall, in cliff units per second (the cliffs are scaled ~25x).
uniform float speed = 0.09;
// Metres per cliff unit, so the streaks keep a size in the world.
uniform float scale = 25.0;
// The share of the falls each copy shows.
uniform float chance = 0.7;
uniform vec4 hot_color : source_color = vec4(1.0, 0.42, 0.06, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.8, 0.35, 1.0);
uniform float glow = 2.6;

varying float f_seed;
varying float f_speed;
varying float f_pool;

float h13(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	// For a MultiMesh this is the copy's own place, so each copy differs.
	vec3 inst = round(MODEL_MATRIX[3].xyz * 4.0) / 4.0;
	f_seed = COLOR.r;
	f_pool = COLOR.b;
	if (h13(inst * 0.173 + f_seed * 13.1) > chance) {
		VERTEX = vec3(0.0);
	}
	f_speed = speed * mix(0.7, 1.4, h13(inst * 0.311 + f_seed * 5.7));
}

void fragment() {
	float t = TIME;
	float sd = f_seed * 37.0;
	float temp;
	float alpha;
	if (f_pool > 0.5) {
		// The pool: melt churning round where the fall lands.
		vec2 q = UV * 2.0 - 1.0;
		float r = length(q);
		float ang = t * f_speed * 6.0 * (1.0 - r);
		vec2 qr = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * q;
		float h;
		temp = lava_temp(qr * 2.2 + sd, t, 0.15, 0.3, 0.3, sd, h);
		temp = max(temp, (1.0 - smoothstep(0.0, 0.45, r)) * 0.9);
		float rim = 0.75 + 0.25 * lm_noise(vec2(atan(q.y, q.x) * 2.0 + sd, t * 0.3));
		alpha = 1.0 - smoothstep(rim - 0.1, rim, r);
		temp *= mix(1.0, 0.7, smoothstep(0.4, rim, r));
	} else {
		float d = UV.y;
		// Metres down the fall, moving with the melt.
		float fy = (d - t * f_speed) * scale;
		// Surges: the stream swells and thins as they pass.
		float surge = 0.5 + 0.5 * sin(fy * 0.35 + sd);
		float wm = 0.62 + 0.38 * surge;
		float fray = (lm_noise(vec2(fy * 0.5, sd)) - 0.5) * 0.22;
		float across = abs(UV.x - 0.5) * 2.0 + fray;
		float h;
		temp = lava_temp(vec2(UV.x * 2.5, fy * 0.15), t, 0.1, 0.25, 0.3, sd, h);
		temp = mix(temp, 1.0, surge * 0.25);
		// Crust flecks riding down.
		float fleck = smoothstep(0.7, 0.78, lm_noise(vec2(UV.x * 5.0 + sd, fy * 0.6)));
		temp *= 1.0 - fleck * 0.55;
		// The edges cool.
		temp = mix(temp * 0.6, temp, 1.0 - smoothstep(wm - 0.4, wm, across));
		// White-hot where it leaves the crack.
		temp = max(temp, (1.0 - smoothstep(0.0, 0.06, d)) * 0.95);
		alpha = 1.0 - smoothstep(wm - 0.12, wm, across);
	}
	vec3 c = lava_ramp(temp, hot_color.rgb, core_color.rgb);
	ALBEDO = c * (lava_glow(temp) * glow + 0.15);
	ALPHA = alpha * smoothstep(0.1, 0.3, temp);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
