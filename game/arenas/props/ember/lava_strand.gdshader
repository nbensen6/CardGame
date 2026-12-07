shader_type spatial;
// Molten strands running down a lava pillar, and the bead on each tip that
// swells, stretches and lets go (lava_strands_mesh.res, built by
// tools/build_lava_strands.gd; Nick, 2026-12-06: "build some assets for the
// lava dripping from the pillars").
//
// The strand flows: lumps of brighter melt run down it, a dark crust floats on
// it and thickens toward the tip, and the middle runs hotter than the edges.
// Lit, so the crust takes the scene's light; the melt is emission, so the glow
// picks it up.
render_mode cull_disabled;

// The same stretch the rock does (painted_rock.gdshader): a tall climb stone
// pulls everything below `split` down. lava_drips.gd copies them from the rock.
uniform float stretch = 1.0;
uniform float split = -1.0;

uniform vec4 crust_color : source_color = vec4(0.16, 0.06, 0.04, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.78, 0.36, 1.0);
uniform float heat = 2.0;
// Metres a second the melt runs down.
uniform float flow_speed = 0.55;
// Seconds a bead takes to swell and drop, before its strand's own jitter: a
// slow drip (Nick, 2026-12-06).
uniform float drip_period = 6.0;

varying float v_len;
varying float v_phase;
varying float v_bead;
varying float v_swell;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Where a bead is in its cycle: 0..0.82 swelling, then it lets go and the
// next one starts small.
float drip_cycle(float phase) {
	return fract(TIME / (drip_period * (0.8 + 0.5 * phase)) + phase);
}

void vertex() {
	v_phase = UV2.x;
	v_bead = 0.0;
	v_swell = 0.0;
	if (UV2.y < 0.0) {
		float r0 = -UV2.y;
		vec3 c = VERTEX - NORMAL * r0;
		float cyc = drip_cycle(v_phase);
		float grow = smoothstep(0.0, 0.82, cyc);
		float let_go = smoothstep(0.82, 0.9, cyc);
		float g = mix(0.45, 1.3, grow) * (1.0 - let_go) + 0.45 * let_go;
		vec3 off = NORMAL * r0 * g;
		// Heavy just before it drops: it sags and draws out into a teardrop.
		float sag = smoothstep(0.5, 0.82, cyc) * (1.0 - let_go);
		off.y *= 1.0 + 0.7 * sag * step(off.y, 0.0);
		c.y -= r0 * 0.5 * sag;
		VERTEX = c + off;
		v_bead = 1.0;
		v_swell = g;
		v_len = 0.0;
	} else {
		v_len = UV2.y;
	}
	if (VERTEX.y < split) {
		VERTEX.y = split + (VERTEX.y - split) * stretch;
	}
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float t;
	if (v_bead > 0.5) {
		// A bead is melt under a skin: hottest low down where it is about to
		// part, the skin darker over its top where it hangs off the strand.
		float n = vnoise(UV * vec2(6.0, 3.0) + v_phase * 31.0 + TIME * 0.7);
		float low = smoothstep(0.35, -0.6, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		t = 0.45 + 0.25 * n + 0.3 * low * smoothstep(0.7, 1.25, v_swell);
	} else {
		float s = UV.y * v_len;  // metres from the lip
		float run = s - TIME * flow_speed;
		float n = vnoise(vec2(UV.x * 3.0 + v_phase * 17.0, run * 2.4));
		float fine = vnoise(vec2(UV.x * 7.0 - v_phase * 5.0, run * 6.5));
		// Lumps of fresher melt sliding down.
		float surge = smoothstep(0.55, 0.95, sin(run * 2.1 + v_phase * 40.0) * 0.5 + 0.5);
		// A crust floating on it, thicker toward the tip where it has cooled.
		float cool = smoothstep(0.05, 1.0, UV.y);
		float crust = smoothstep(0.5, 0.72, vnoise(vec2(UV.x * 2.0 + v_phase * 9.0, run * 1.4 + 3.0)))
			* (0.35 + 0.65 * cool);
		// Crust plates, broken by the melt between them.
		float plates = smoothstep(0.45, 0.6, vnoise(vec2(UV.x * 4.0 + v_phase * 3.0, run * 3.2 + 11.0)));
		t = (1.0 - x * x) * (0.55 + 0.32 * n + 0.14 * fine) + surge * 0.3 - crust * 0.85
			- plates * 0.4 * (0.4 + cool) - cool * 0.2;
		// The edges are always skin.
		t -= smoothstep(0.7, 1.0, x) * 0.35;
	}
	t = clamp(t, 0.0, 1.0);
	vec3 melt = mix(hot_color.rgb, core_color.rgb, smoothstep(0.62, 0.95, t));
	float glow = smoothstep(0.18, 0.55, t);
	ALBEDO = mix(crust_color.rgb, hot_color.rgb * 0.35, glow);
	ROUGHNESS = mix(0.8, 0.35, glow);
	EMISSION = melt * glow * heat * (0.45 + 0.55 * t);
}
