shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// Heat haze over the arena's lava (heat_haze.tscn): a band of air that wobbles
// whatever is behind it, strongest at its foot, gone at its top, with a faint
// lava glow low down. The waves are in world units, so the band can be
// scaled to any size without the ripples stretching.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
// How far the picture behind is pushed, as a fraction of the screen.
uniform float strength : hint_range(0.0, 0.02) = 0.0035;
uniform float speed = 1.2;
// Ripple size in metres: across, and up.
uniform float wave_across = 2.2;
uniform float wave_up = 1.4;
uniform vec4 glow_color : source_color = vec4(1.0, 0.45, 0.12, 1.0);
uniform float glow_gain : hint_range(0.0, 1.0) = 0.18;

varying vec3 wpos;
varying float low;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The QuadMesh's UV.y is 0 at the top, 1 at the foot.
	low = UV.y;
}

void fragment() {
	float fade = smoothstep(0.0, 1.0, low);
	float across = dot(wpos.xz, vec2(1.0, 0.37));
	vec2 wob = vec2(
		sin(across / wave_across * 6.283 + wpos.y / wave_up * 2.0 - TIME * speed * 3.0),
		cos(across / wave_across * 4.9 - wpos.y / wave_up * 6.283 + TIME * speed * 2.3));
	// Further away, the same metres are fewer pixels: keep the push in pixels
	// about as big as the ripples.
	float dist = max(length(wpos - CAMERA_POSITION_WORLD), 1.0);
	vec2 push = wob * strength * fade * clamp(30.0 / dist, 0.25, 1.5);
	ALBEDO = texture(screen, SCREEN_UV + push).rgb + glow_color.rgb * pow(low, 2.0) * glow_gain;
	ALPHA = fade;
}
