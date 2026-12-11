shader_type spatial;
// The jackal's fire (Nick, 2026-12-11: "fireball still looks low quality"),
// painted by Meshy and moved here.
//
// mode 0, SPRITE: the swirling fireball (fire_core.png) on a camera-facing
//   quad, turning, its painted swirl bent by the flame texture scrolling
//   through it, so it boils instead of sitting still.
// mode 1, WALL: the flame texture (fire_flames.png) wrapped round a cylinder
//   and scrolled upward: a ring of fire standing round a hunter.
//
// Mixed, not added: added over the bright lava every flame read as white.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform sampler2D core_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D flame_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float spin = 1.4;          // radians per second (sprite)
uniform float boil = 0.06;         // how far the flames bend the swirl, in UV
uniform float rise = 0.9;          // wall scroll, texture heights per second
uniform vec2 wraps = vec2(3.0, 1.0); // wall tiling round and up
uniform float strength = 1.0;      // overall opacity, tweened to fade out
uniform float heat = 1.0;          // brightness
uniform float seed = 0.0;

void vertex() {
	if (mode == 0) {
		// Camera-facing, keeping the node's scale.
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(sc.x, 0, 0, 0), vec4(0, sc.y, 0, 0), vec4(0, 0, sc.z, 0), vec4(0, 0, 0, 1));
	}
}

void fragment() {
	float t = TIME + seed * 17.0;
	vec4 c;
	if (mode == 0) {
		vec2 p = UV - 0.5;
		float a = t * spin;
		p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;
		vec2 n = texture(flame_tex, UV * 1.3 + vec2(seed, -t * 0.8)).rg - 0.5;
		c = texture(core_tex, p + 0.5 + n * boil);
	} else {
		vec2 uv = UV * wraps + vec2(seed, t * rise);
		vec2 n = texture(flame_tex, uv * 0.5 + vec2(0.37, t * 0.35)).rg - 0.5;
		c = texture(flame_tex, uv + n * 0.08);
		// Fades in off the ground and out at the top, so the cylinder has no edges.
		c.a *= smoothstep(1.0, 0.55, UV.y) * smoothstep(0.0, 0.12, UV.y);
	}
	ALBEDO = c.rgb * heat;
	ALPHA = clamp(c.a * strength, 0.0, 1.0);
}
