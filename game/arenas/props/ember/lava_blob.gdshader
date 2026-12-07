shader_type spatial;
// A falling drop of lava (lava_drips.tscn LavaDrips), the same melt as the
// strands it falls from (lava_strand.gdshader). Nick, 2026-12-06, of the old
// drops: "looks like this in game. i would like to redesign it". They were
// glowing lines in the air, thin streaks stretched three times their length.
// Now each is a blob: a round hot head leading the fall, a short tail drawn
// out behind it, a crust skin sliding over it, lit by the scene like the rock.
//
// On a small sphere. The particles run with particle_flag_align_y, so +Y is
// the way it falls: the head is the +Y half, the -Y half is pulled out into
// the tail. COLOR is the pillar's colour (lava_drips.gd), its alpha how hot
// the drop still is.
render_mode cull_back;

uniform vec4 crust_color : source_color = vec4(0.14, 0.05, 0.03, 1.0);
uniform float heat = 2.4;
// How far the tail draws out behind the head, in head radii.
uniform float tail = 1.6;

varying vec3 v_obj;
varying float v_seed;

#include "res://arenas/props/ember/lava_melt.gdshaderinc"

void vertex() {
	// The mesh is a unit-ish sphere; its radius is read off the vertex.
	float r = max(length(VERTEX), 1e-4);
	float k = clamp(-VERTEX.y / r, 0.0, 1.0);
	// Trailing half: pulled back and narrowed into a teardrop.
	VERTEX.y -= r * tail * k * k;
	VERTEX.xz *= mix(1.0, 0.35, k * k);
	NORMAL = normalize(NORMAL + vec3(0.0, -0.4 * k, 0.0));
	v_obj = VERTEX / r;
	v_seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.173, 0.311, 0.529)));
}

void fragment() {
	// The strands' lava (lava_melt.gdshaderinc), sliding back over the drop
	// as it falls; cooler down the tail and as the drop ages (COLOR.a).
	float a = atan(v_obj.z, v_obj.x);
	float back = smoothstep(0.2, -1.2, v_obj.y);
	float hot = clamp(COLOR.a, 0.0, 1.0);
	float h;
	float t = lava_temp(vec2(a * 0.05, -v_obj.y * 0.08), TIME, 0.25, back * 0.6 + (1.0 - hot) * 0.3,
		0.7, v_seed * 9.0, h);
	t = clamp(t + 0.12 * clamp(dot(NORMAL, VIEW), 0.0, 1.0) - 0.06, 0.0, 1.0);
	vec3 col = lava_ramp(t, COLOR.rgb, mix(COLOR.rgb, vec3(1.0, 0.88, 0.55), 0.6));
	float molten = smoothstep(0.2, 0.5, t);
	ALBEDO = mix(crust_color.rgb, col * 0.25, molten);
	ROUGHNESS = mix(0.28, 0.5, molten);
	SPECULAR = 0.6;
	EMISSION = col * lava_glow(t) * heat;
}
