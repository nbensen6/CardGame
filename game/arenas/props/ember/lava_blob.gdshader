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
	// Skin sliding back over the drop as it falls.
	float a = atan(v_obj.z, v_obj.x);
	float run = v_obj.y * 1.6 + TIME * 3.0;
	float n = vnoise(vec2(a * 1.6 + v_seed * 40.0, run * 2.0));
	float fine = vnoise(vec2(a * 3.5 - v_seed * 11.0, run * 5.0));
	float back = smoothstep(0.2, -1.2, v_obj.y);  // 0 at the head, 1 down the tail
	float hot = clamp(COLOR.a, 0.0, 1.0);
	float skin = smoothstep(0.5, 0.7, n * 0.7 + fine * 0.3) * (0.35 + 0.65 * back);
	float t = (0.6 + 0.3 * n + 0.15 * fine) * (0.45 + 0.55 * hot) - skin * 0.8 - back * 0.2;
	// Facing the camera reads hotter: the edge of a drop is its cooler skin.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	t += 0.15 * facing - 0.1;
	t = clamp(t, 0.0, 1.0);
	vec3 melt = mix(COLOR.rgb, mix(COLOR.rgb, vec3(1.0, 0.92, 0.65), 0.6), smoothstep(0.6, 0.95, t));
	float glow = smoothstep(0.15, 0.5, t);
	ALBEDO = mix(crust_color.rgb, COLOR.rgb * 0.3, glow);
	ROUGHNESS = mix(0.75, 0.3, glow);
	EMISSION = melt * glow * heat * (0.5 + 0.5 * t);
}
