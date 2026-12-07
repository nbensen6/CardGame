shader_type spatial;
// A molten drop (lava_drips.tscn). Nick, 2026-12-06: "make the dripping of lava
// from the pillars higher quality". It was a six-sided capsule in one flat
// colour, which read as an orange bar stuck on the rock. Now a soft teardrop:
// a round white-hot head leading the fall, a tail tapering and cooling behind
// it, a faint glow around both.
//
// A quad that turns about its own fall axis to face the camera. The particles
// run with particle_flag_align_y, so the instance's Y axis is the velocity;
// its length is the particle's Y scale, which the drips stretch as they fall.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled,
	skip_vertex_transform;

uniform float heat = 2.6;
// How much of the quad the head takes, from the leading edge.
uniform float head = 0.3;

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = length(axis);
	axis = len > 1e-5 ? axis / len : vec3(0.0, -1.0, 0.0);
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 side = cross(axis, to_cam);
	side = length(side) > 1e-5 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	vec3 world = centre + side * VERTEX.x * wid + axis * VERTEX.y * len;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(to_cam, 0.0)).xyz;
}

void fragment() {
	// t: 0 at the leading tip (the quad's +Y, which is the way it falls), 1 at
	// the tail. x: -1..1 across.
	float t = UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	// Width of the drop at t: a round head, then a long taper.
	float w;
	if (t < head) {
		float u = (t - head) / head;
		w = sqrt(max(0.0, 1.0 - u * u));
	} else {
		// Necks down fast behind the bead into a thin streak; a fat taper read
		// as a candle flame, not a drop.
		float u = (t - head) / (1.0 - head);
		w = mix(1.0, 0.28, smoothstep(0.0, 0.22, u)) * (1.0 - u);
	}
	w *= 0.62;
	float body = 1.0 - smoothstep(w * 0.55, w + 0.04, x);
	// A soft glow a little wider than the drop, strongest around the head.
	float glow = exp(-pow(x / max(w * 1.9, 0.08), 2.0)) * (1.0 - smoothstep(0.0, 1.0, t)) * 0.35;
	// The head runs hotter than the tail.
	float hot = mix(1.35, 0.45, smoothstep(0.0, 1.0, t));
	vec3 c = COLOR.rgb * heat;
	// Like the strands it fell from (lava_strand.gdshader, 2026-12-06): a
	// molten head, and a tail that cools and crusts, flecks of dark skin
	// sliding back along it.
	float band = fract(sin(floor(t * 7.0 - TIME * 4.0 + NODE_POSITION_WORLD.x) * 12.9898) * 43758.5453);
	float skin = step(0.6, band) * smoothstep(0.3, 0.9, t);
	vec3 core = mix(c, c * vec3(1.0, 1.25, 1.6), body * (1.0 - smoothstep(0.0, head * 1.4, t)) * 0.6);
	ALBEDO = core * hot * (1.0 - 0.7 * skin);
	ALPHA = clamp(body + glow, 0.0, 1.0) * COLOR.a;
}
