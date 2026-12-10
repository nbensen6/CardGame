shader_type spatial;
// An ember rising off the lava (combat_3d._mote_particles, ember_glow.gd's
// sparks). Nick, 2026-12-06: make "the dots floating from the lava" higher
// quality, then "making the embers higher quality". They read as pale cream
// dots, dust or bokeh more than fire: the core went to white, every one was a
// perfect circle, and the colour washed out under the additive blend.
//
// Now each is a spark: a short streak along the way it is flying (the
// particles run with particle_flag_align_y, so the instance's Y axis is the
// velocity), a small white-hot head leading, an orange body cooling to red
// down the tail, a faint warm halo. Each flickers, now and then flares, and
// curls as it rises, on its own phase. `stretch` 1 and `white` 0 give the
// soft round glow of the RisingGlow layer.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled,
	skip_vertex_transform;

uniform float heat = 1.25;
// Streak length as a multiple of the width (1 is round).
uniform float stretch = 1.7;
// How much of the head turns white-hot (0 keeps it orange throughout).
uniform float white = 0.3;
// Body width across the quad, and how far the halo reaches beyond it.
uniform float body = 0.3;
uniform float halo = 0.22;
// How much each ember flickers (0 steady), and the curl in world units.
uniform float flicker = 0.4;
uniform float curl = 0.14;
// Added to the particle seed: a lone mesh (ember_glow.gd) has no particle
// custom data, so each of its sparks gets its own.
uniform float seed = 0.0;
// Times the particle colour: a lone mesh has none (white), so it sets its own.
uniform vec4 tint : source_color = vec4(1.0);

varying float v_seed;
varying float v_flare;

void vertex() {
	// CPUParticles puts a per-particle random in INSTANCE_CUSTOM.z (the anim
	// offset, randomised for exactly this) and the life phase in .y.
	v_seed = fract(INSTANCE_CUSTOM.z + seed);
	float ph = v_seed * 6.2832;
	float life = INSTANCE_CUSTOM.y;
	vec3 centre = MODEL_MATRIX[3].xyz;
	// A rising curl: a small helix whose radius grows with age, so an ember
	// leaves the lava straight and wanders as it cools.
	float t = TIME * (0.9 + v_seed * 0.8) + ph;
	vec3 drift = vec3(sin(t), 0.0, cos(t * 1.13)) * curl * (0.35 + life);
	centre += drift;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	axis = length(axis) > 1e-5 ? normalize(axis) : vec3(0.0, 1.0, 0.0);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 side = cross(axis, to_cam);
	// Flying straight at the camera: no streak to draw, fall back to round.
	float edge_on = length(side);
	side = edge_on > 1e-3 ? side / edge_on : INV_VIEW_MATRIX[0].xyz;
	vec3 up = edge_on > 1e-3 ? axis : INV_VIEW_MATRIX[1].xyz;
	float len = mix(1.0, stretch, clamp(edge_on * 1.5, 0.0, 1.0));
	vec3 world = centre + side * VERTEX.x * s + up * VERTEX.y * s * len;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(to_cam, 0.0)).xyz;
	// A rare flare: about one ember in eight is mid-flare at any moment.
	v_flare = smoothstep(0.82, 1.0, sin(TIME * (0.7 + v_seed * 1.3) + v_seed * 31.0));
}

void fragment() {
	// Nick, 2026-12-10: the sparks "look 2D and have flat edges". The streak
	// was a hard-edged bar with its head cut square. Now it is a soft capsule:
	// distance to a line from head to tail, measured in even units across and
	// along the quad, with a gaussian falloff, so every edge is round and soft
	// and the glow fades out well inside the quad.
	float len = max(stretch, 1.0);
	// Across: -1..1. Along: 0 (head, the way it flies) .. 2*len (tail).
	vec2 p = vec2((UV.x - 0.5) * 2.0, UV.y * 2.0 * len);
	float head = 1.0;
	float tail = max(head, 2.0 * len - 1.0);
	float h = tail > head ? clamp((p.y - head) / (tail - head), 0.0, 1.0) : 0.0;
	float d = length(p - vec2(0.0, mix(head, tail, h)));
	// Fat at the head, thinning down the tail.
	float rad = body * mix(1.0, 0.3, smoothstep(0.0, 1.0, h));
	float core = exp(-pow(d / max(rad, 0.02), 2.0) * 1.4);
	float glow = exp(-pow(d / max(body + halo, 0.05), 2.0) * 1.6) * 0.35;
	float tw = 1.0 - flicker + flicker * (0.5 + 0.5 * sin(TIME * (6.0 + v_seed * 11.0) + v_seed * 40.0));
	tw = max(tw, v_flare * 1.4);
	// Hot at the head, cooling down the tail: yellow, deep orange, then red.
	// The particle colour only steers it (its lightness would wash the spark
	// out to cream): each is pushed to full saturation first.
	vec4 cc = COLOR * tint;
	vec3 c = cc.rgb / max(max(cc.r, cc.g), 1e-3);
	c = vec3(1.0, c.g * 0.6, c.b * 0.25);
	vec3 hot = mix(c, vec3(1.0, 0.82, 0.4), white * core);
	vec3 cool = vec3(0.85, 0.16, 0.04);
	vec3 col = mix(hot, mix(c, cool, 0.6), smoothstep(0.1, 1.0, h));
	// The halo is the deep orange, never the head colour.
	col = mix(col, c * vec3(1.0, 0.7, 0.6), clamp(glow * 2.0 - core, 0.0, 1.0));
	ALBEDO = col * heat * (1.0 + v_flare * 0.6);
	// The tail fades out as well as thinning.
	ALPHA = clamp(core * (1.0 - h * 0.45) + glow, 0.0, 1.0) * cc.a * tw;
}
