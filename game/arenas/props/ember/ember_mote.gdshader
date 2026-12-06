shader_type spatial;
// An ember rising off the lava (combat_3d._mote_particles). Nick, 2026-12-06:
// make "the dots floating from the lava" higher quality. They were one flat
// radial gradient each, alpha-blended, so they read as dull orange dots.
// Now additive, so they glow against the dusk: a small white-hot core inside a
// soft halo, each one flickering and swaying on its own phase.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float heat = 2.4;
// Core size and how far the halo reaches, as a share of the quad.
uniform float core = 0.24;
uniform float halo = 0.6;
// How much each ember flickers (0 steady) and drifts sideways in world units.
uniform float flicker = 0.45;
uniform float sway = 0.12;

varying float v_seed;

void vertex() {
	// CPUParticles puts a per-particle random in INSTANCE_CUSTOM.z (anim
	// offset, randomised for exactly this) and the life phase in .y.
	v_seed = INSTANCE_CUSTOM.z;
	float ph = v_seed * 6.2832;
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 drift = vec3(sin(TIME * 1.1 + ph), 0.0, cos(TIME * 0.8 + ph * 1.7)) * sway;
	// Billboard about the drifted centre, at the particle's own scale.
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 world = centre + drift + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float c = 1.0 - smoothstep(core * 0.5, core, r);
	float h = exp(-pow(r / halo, 2.0) * 2.2) * (1.0 - smoothstep(0.85, 1.0, r));
	float tw = 1.0 - flicker + flicker * (0.5 + 0.5 * sin(TIME * (7.0 + v_seed * 9.0) + v_seed * 40.0));
	vec3 col = COLOR.rgb * heat;
	ALBEDO = mix(col, vec3(1.0, 0.92, 0.75) * heat, c * 0.7);
	ALPHA = clamp(c + h * 0.8, 0.0, 1.0) * COLOR.a * tw;
}
