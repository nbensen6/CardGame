shader_type spatial;
// Molten strands running down a lava pillar, and the bead on each tip that
// swells, stretches and lets go (lava_strands_mesh.res, built by
// tools/build_lava_strands.gd; Nick, 2026-12-06: "build some assets for the
// lava dripping from the pillars").
//
// The strand flows (lava_melt.gdshaderinc, the look all the pillar lava
// shares): melt streaking down it, crust plates riding on it with glowing
// cracks between them, more crust toward the tip and the edges where it has
// cooled. Lit, so the glossy crust catches the light and its plates stand up
// from the cracks; the melt is emission, so the glow picks it up.
render_mode cull_disabled;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"

// The same stretch the rock does (painted_rock.gdshader): a tall climb stone
// pulls everything below `split` down. lava_drips.gd copies them from the rock.
uniform float stretch = 1.0;
uniform float split = -1.0;

uniform vec4 crust_color : source_color = vec4(0.16, 0.06, 0.04, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.78, 0.36, 1.0);
uniform float heat = 2.0;
// How much crust the melt carries (lava_drips.gd sets it per pillar).
uniform float crust = 1.0;
// How far the crust stands up from the cracks, in metres.
uniform float bump = 0.012;
// Metres a second the melt runs down.
uniform float flow_speed = 0.55;
// Seconds a bead takes to swell and drop, before its strand's own jitter: a
// slow drip (Nick, 2026-12-06).
uniform float drip_period = 6.0;

varying float v_len;
varying float v_phase;
varying float v_bead;
varying float v_swell;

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
	float h;
	float t;
	if (v_bead > 0.5) {
		// A bead is fresh melt under a thin skin, hottest low down where it is
		// about to part, and when it is fullest.
		float low = smoothstep(0.35, -0.6, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		t = lava_temp(UV * vec2(0.5, 0.25), TIME, flow_speed * 0.4, 0.2, crust * 0.5, v_phase, h);
		t = mix(t, max(t, 0.85), low * smoothstep(0.8, 1.25, v_swell));
	} else {
		// Metres across and down the strand; it cools along its run and at
		// its edges.
		// Scaled up: a strand is a hand wide, so its plates are fingertip
		// sized, not as wide as it is.
		vec2 p = vec2((UV.x - 0.5) * 0.3, UV.y * v_len) * 2.6;
		float cool = clamp(0.25 + smoothstep(0.0, 1.0, UV.y) * 0.5 + smoothstep(0.55, 1.0, x) * 0.45, 0.0, 1.0);
		t = lava_temp(p, TIME, flow_speed * 2.6, cool, crust, v_phase * 3.0, h);
		t -= smoothstep(0.8, 1.0, x) * 0.25;
		t = clamp(t, 0.0, 1.0);
	}
	vec3 col = lava_ramp(t, hot_color.rgb, core_color.rgb);
	float g = lava_glow(t);
	float molten = smoothstep(0.2, 0.5, t);
	// Crust is glossy black-brown glass; the melt is the light itself.
	ALBEDO = mix(crust_color.rgb, col * 0.25, molten);
	ROUGHNESS = mix(0.28, 0.55, molten);
	SPECULAR = 0.6;
	NORMAL = lava_bump(NORMAL, VERTEX, h, bump * (1.0 - molten * 0.7));
	EMISSION = col * g * heat;
}
