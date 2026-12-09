shader_type spatial;
// The lava lake (Nick, 2026-12-05, after an AI reference video: "I do like how
// the environment looks. specifically mountain/stones/lava/sky"). It glows by
// itself, and its open melt is a near-mirror, so the pillars and the dusk sky
// reflect in it (screen-space reflections in the arena's Environment).
//
// Then (Nick, 2026-12-08: "work on the lava to make it higher quality", and
// "match it" to design/reference/lava/lava-lake-wide.png): thick basalt slabs
// floating on swirling melt. The slabs are drawn on the flat sheet with a
// two-sample parallax: the slab pattern looked up where the view ray crosses
// the slab tops tells top from side wall from open melt, so each slab shows a
// lit warm-grey top, a dark side toward the camera lit orange from below, and
// glowing cracks between. Big open pools where the crust has torn away.
render_mode diffuse_burley, specular_schlick_ggx, cull_back, shadows_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"
#include "res://arenas/props/ember/lava_swell.gdshaderinc"

uniform vec4 hot_color : source_color = vec4(1.0, 0.38, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform vec4 crust_color : source_color = vec4(0.3, 0.24, 0.21, 1.0);
uniform vec4 side_color : source_color = vec4(0.12, 0.08, 0.07, 1.0);
uniform float glow = 1.6;
// How much of the melt's glow gives way to the mirror at a grazing angle.
uniform float mirror = 0.6;
// Slabs per metre (before lm_voronoi's cells), drift in metres per second.
uniform float slab_scale = 0.13;
uniform float flow = 0.35;
uniform vec2 flow_dir = vec2(0.3, 1.0);
// Slab thickness in metres, and the gap of melt between slabs (in cells).
uniform float thickness = 0.4;
uniform float gap = 0.09;
// How much of the lake is crusted (0..1) and the size of the open pools.
uniform float crust = 0.85;
uniform float pool_scale = 0.025;
// Where, in metres from the camera, the slabs fade to their average.
uniform float fade_near = 40.0;
uniform float fade_far = 140.0;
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

// The slab field at a world xz: x how far inside a slab (edge distance in
// cells, <= 0 off a slab), y that slab's id, z how open the lake is here.
vec3 slab_at(vec2 xz, float t) {
	vec2 d = normalize(flow_dir);
	vec2 w = vec2(d.y * xz.x - d.x * xz.y, d.x * xz.x + d.y * xz.y);
	w.y -= t * flow;
	// Bend the grid so the slabs break in ragged shapes, not tiles.
	w += (vec2(lm_fbm(w * 0.2), lm_fbm(w * 0.2 + 7.1)) - 0.5) * 3.0;
	float open = smoothstep(0.44, 0.58, lm_fbm(w * pool_scale + 2.3));
	vec3 v = lm_voronoi(w * slab_scale * 3.8);
	float chance = crust * (1.0 - open);
	// A ragged edge: the gap wobbles along each slab's rim.
	float g = gap * (0.6 + 0.8 * lm_noise(w * 2.5));
	float inside = v.z < chance ? v.y - g : -1.0;
	return vec3(inside, v.z, open);
}

// The open melt: bright bands swirling round slowly.
float melt_at(vec2 xz, float t) {
	// Carried along with the crust, so the whole lake moves as one.
	xz -= normalize(flow_dir) * t * flow;
	vec2 q = xz * 0.18;
	vec2 warp = vec2(lm_fbm(q + vec2(t * 0.03, 0.0)), lm_fbm(q + vec2(5.2, -t * 0.025))) - 0.5;
	float swirl = lm_fbm(q * 1.3 + warp * 2.5);
	float bands = sin(swirl * 22.0 + t * 0.4) * 0.5 + 0.5;
	return 0.48 + 0.2 * swirl + 0.2 * smoothstep(0.6, 0.95, bands);
}

void fragment() {
	float t = TIME;
	float dist = length(VERTEX);
	float far = smoothstep(fade_near, fade_far, dist);
	// The view ray, world space, pointing back at the camera.
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// Capped: the camera stands low, and edge-on the true offset would turn
	// every slab into one long wall.
	vec2 lift = vw.xz / max(vw.y, 0.3) * thickness * (1.0 - far);
	vec3 base = slab_at(wpos.xz, t);
	vec3 top = slab_at(wpos.xz + lift, t);
	bool on_top = top.x > 0.0;
	bool on_side = !on_top && base.x > 0.0;
	// Upper or lower half of a side wall: the lower half glows from the melt.
	float low_wall = slab_at(wpos.xz + lift * 0.5, t).x > 0.0 ? 0.0 : 1.0;
	// Melt between and round the slabs: hottest right at their feet.
	float m = melt_at(wpos.xz, t);
	float feet = 1.0 - smoothstep(0.0, 0.12, -min(base.x, 0.0) + 0.02);
	// Swell crests skin over and cool; the troughs between them run hot.
	m = clamp(m + feet * 0.18 * (1.0 - base.z) - swell_h * 0.35, 0.0, 1.0);
	vec3 melt_c = lava_ramp(m, hot_color.rgb, core_color.rgb);
	vec3 c;
	vec3 emit;
	float rough;
	float spec;
	if (on_top) {
		// The slab top: warm grey stone, each slab its own shade, a little
		// grit, its rim lit orange where the melt's glow catches it.
		float shade = 0.8 + 0.4 * top.y + 0.25 * (lm_noise(wpos.xz * 3.0) - 0.5);
		c = crust_color.rgb * shade;
		float rim = 1.0 - smoothstep(0.0, 0.08, top.x);
		emit = hot_color.rgb * rim * 0.45 + crust_color.rgb * vec3(0.5, 0.32, 0.22) * shade;
		rough = 0.8;
		spec = 0.3;
	} else if (on_side) {
		// The side wall: dark, and lit hot from the melt at its foot.
		c = side_color.rgb;
		emit = hot_color.rgb * mix(0.08, 0.55, low_wall);
		rough = 0.85;
		spec = 0.2;
	} else {
		c = melt_c * 0.15;
		emit = melt_c * lava_glow(m) * glow;
		rough = 0.06;
		spec = 0.9;
	}
	// Far off the slabs are a pixel or two: fade to their average.
	float share = crust * (1.0 - base.z) * 0.75;
	vec3 avg_emit = mix(melt_c * lava_glow(m) * glow, hot_color.rgb * 0.25, share);
	vec3 avg_c = mix(melt_c * 0.15, crust_color.rgb * 0.8, share);
	c = mix(c, avg_c, far);
	emit = mix(emit, avg_emit, far);
	rough = mix(rough, mix(0.06, 0.8, share), far);
	// Ripples on the open melt only.
	float on_melt = (on_top || on_side) ? 0.0 : 1.0;
	on_melt = mix(on_melt, 1.0 - share, far);
	vec2 r = wpos.xz * ripple_scale;
	float e = 0.15;
	float h0 = lm_noise(r + vec2(t * 0.3, 0.0)) + lm_noise(r * 1.7 - vec2(0.0, t * 0.25));
	float hx = lm_noise(r + vec2(e, 0.0) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(e, 0.0)) * 1.7 - vec2(0.0, t * 0.25));
	float hz = lm_noise(r + vec2(0.0, e) + vec2(t * 0.3, 0.0)) + lm_noise((r + vec2(0.0, e)) * 1.7 - vec2(0.0, t * 0.25));
	float rp = ripple * 0.1 * on_melt;
	vec3 n = normalize(vec3(-(hx - h0) / e * rp - swell_grad.x, 1.0, -(hz - h0) / e * rp - swell_grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(spec, 0.9, on_melt * far);
	EMISSION = emit * (1.0 - fres * mirror * on_melt);
}
