shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The Meshy rocks in the Cinder Jackal's set (assets/3d/env/ember/). Meshy
// paints their lava cracks orange but gives them no glow, so this finds the
// hot colours in the painted texture and makes them shine:
//   - albedo: the painted texture, times `tint`;
//   - glow: wherever the paint is orange-yellow (red well above blue), how
//     much set by crack_gain (green high: yellow, not red); the rest of a
//     painted molten patch becomes dark crust_color with a faint ember_gain;
//   - heat from below: brighter the deeper under heat_floor (world y), as on
//     the other rocks (basalt.gdshader), so feet in the lava glow.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// The detailed models (2026-12-04) also carry Meshy's normal and roughness
// maps. Without them: flat normals, fully rough, as before.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_depth = 1.0;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
// Roughness never goes below this: wet-looking basalt reads as plastic.
uniform float rough_floor : hint_range(0.0, 1.0) = 0.55;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.35;
// How much of the paint's own colour to keep on the rock (not the cracks):
// Meshy paints the basalt blue-violet; 0 is grey.
uniform float rock_saturation : hint_range(0.0, 1.0) = 0.2;
// Meshy's basalt is painted almost black; this lifts it so faces read.
uniform float rock_brightness = 1.6;
// How strong the painted cracks glow, and how orange paint must be to count.
uniform float crack_gain = 2.0;
uniform float crack_from : hint_range(0.0, 1.0) = 0.32;
uniform float crack_to : hint_range(0.0, 1.0) = 0.55;
// The rest of a painted molten patch: crust colour, and its faint glow.
uniform vec4 crust_color : source_color = vec4(0.24, 0.13, 0.10, 1.0);
uniform float ember_gain = 0.25;
uniform vec4 heat_color : source_color = vec4(1.0, 0.42, 0.07, 1.0);
uniform float heat_floor = 0.8;
uniform float heat_depth = 2.5;
uniform float heat_gain = 1.6;

// Stretch everything below `split` (model y) down by `stretch`: a climb stone's
// column reaches the floor however high its stone is, its slab unchanged.
// arena.gd sets these per stone; 1.0 changes nothing.
uniform float stretch = 1.0;
uniform float split = -1.0;

varying vec3 wpos;

void vertex() {
	if (VERTEX.y < split) {
		VERTEX.y = split + (VERTEX.y - split) * stretch;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// Meshy paints whole patches as molten; only their bright yellow cores
	// glow, the rest turns to dark crust with a faint ember warmth.
	float lava = smoothstep(0.15, 0.35, c.r - c.b);
	float hot = lava * smoothstep(crack_from, crack_to, c.g);
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 rock = mix(vec3(grey), c, rock_saturation) * rock_brightness;
	vec3 albedo = mix(rock, crust_color.rgb, lava);
	ALBEDO = mix(albedo, c, hot) * tint.rgb;
	ROUGHNESS = max(texture(rough_tex, UV).g, rough_floor);
	SPECULAR = specular_amount;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	vec3 glow = c * hot * crack_gain + c * (lava - hot) * ember_gain;
	float h = clamp((heat_floor - wpos.y) / heat_depth, 0.0, 1.0);
	glow += heat_color.rgb * h * h * heat_gain;
	EMISSION = glow;
}
