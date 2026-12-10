shader_type spatial;
// Hot air under a floating climb stone (floating_stone.tscn): a camera-facing
// column that bends what is behind it, rising and wobbling, strongest just
// under the slab and fading out sideways and downward. Reads the screen, so
// it draws after the opaque scene.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.012;   // how far the air bends the picture (screen fraction)
uniform float rise = 0.55;        // how fast the shimmer climbs
uniform float scale = 9.0;        // ripples across the column
uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.25, 1.0);
uniform float tint_amount = 0.08;
uniform float blur = 1.6;         // mip level: soft, as through hot air

void vertex() {
	// Face the camera about the vertical, so the column stays upright.
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = normalize((INV_VIEW_MATRIX[3].xyz - NODE_POSITION_WORLD) * vec3(1.0, 0.0, 1.0) + vec3(1e-4, 0.0, 0.0));
	vec3 side = normalize(cross(up, to_cam));
	vec3 wp = NODE_POSITION_WORLD + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + up * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

float n2(vec2 p) {
	return sin(p.x * 1.7 + sin(p.y * 1.3)) * 0.5 + sin(p.y * 2.3 - p.x * 0.7) * 0.5;
}

void fragment() {
	vec2 uv = UV;
	// 1 under the slab (top of the quad), 0 at its foot and sides.
	float across = 1.0 - abs(uv.x - 0.5) * 2.0;
	float fade = smoothstep(0.0, 0.45, across) * smoothstep(1.0, 0.25, uv.y) * smoothstep(0.0, 0.08, uv.y);
	float t = TIME * rise;
	vec2 q = vec2(uv.x * scale, uv.y * scale * 1.6 + t * 6.0);
	vec2 bend = vec2(n2(q), n2(q.yx + 3.7)) * strength * fade;
	vec3 c = textureLod(screen_tex, SCREEN_UV + bend, blur * fade).rgb;
	ALBEDO = mix(c, c * tint.rgb * 1.6, tint_amount * fade);
	ALPHA = fade;
}
