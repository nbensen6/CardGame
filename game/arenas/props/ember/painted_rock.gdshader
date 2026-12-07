shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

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
// THE PAINTED LOOK (2026-12-04, toward design/concepts/arena/arena-05-combined.png):
// the concept's rocks are flat-cut planes coloured by height, warm brown low
// where the lava lights them, cool slate high up, with wide glowing cracks.
// painted 1 takes the colour from that gradient and only the cracks (and a
// little value, paint_detail) from Meshy's texture; 0 is the texture as before.
uniform float painted : hint_range(0.0, 1.0) = 1.0;
uniform vec4 low_color : source_color = vec4(0.25, 0.19, 0.17, 1.0);
uniform vec4 high_color : source_color = vec4(0.24, 0.25, 0.31, 1.0);
// World heights the gradient runs between.
uniform float gradient_from = -1.0;
uniform float gradient_to = 24.0;
// How much of the texture's light and dark survives, blurred to broad patches.
uniform float paint_detail : hint_range(0.0, 1.0) = 0.35;
// Light each triangle with its own flat normal: cut planes, not smooth rock.
uniform float facet : hint_range(0.0, 1.0) = 1.0;
// Up-facing planes catch the sky: this much lighter.
uniform float top_lift : hint_range(0.0, 1.0) = 0.3;
// The lava's light on the rock: warm glow on low and down-facing planes,
// fading out by bounce_height above the floor.
uniform vec4 bounce_color : source_color = vec4(1.0, 0.42, 0.14, 1.0);
uniform float bounce_gain = 0.10;
uniform float bounce_height = 6.0;
// A soft glow round the cracks, from a blurred copy of them (wide in the concept).
uniform float crack_halo = 0.35;
uniform float halo_blur = 4.0;

// Lava running DOWN the painted seams (the crumbling pillar, 2026-12-04: Nick
// wanted D "if lava drips from it"): bright pulses slide down the hot paint in
// world y, so molten seams and drips read as flowing, not painted on. 0 is still.
uniform float flow = 0.0;
uniform float flow_speed = 1.6;
uniform float flow_scale = 0.9;

// MOLTEN (2026-12-06, Nick: "make the drips look like the new lava you
// added"): the painted seams and drapes drawn like the molten strands
// (lava_strand.gdshader) instead of a flat glow: melt running down in world y,
// crust plates on it, a hot middle. 0 is the old glow. lava_drips.gd sets the
// molten_* colours and speeds per pillar, so no two pillars run alike.
uniform float molten = 0.0;
uniform vec4 molten_crust : source_color = vec4(0.16, 0.06, 0.04, 1.0);
uniform vec4 molten_hot : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform vec4 molten_core : source_color = vec4(1.0, 0.78, 0.36, 1.0);
uniform float molten_heat = 2.0;
uniform float molten_speed = 0.55;
uniform float molten_crust_amount = 1.0;
uniform float molten_seed = 0.0;

uniform float stretch = 1.0;
uniform float split = -1.0;

varying vec3 wpos;

float m_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float m_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(m_hash(i), m_hash(i + vec2(1.0, 0.0)), f.x),
		mix(m_hash(i + vec2(0.0, 1.0)), m_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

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
	// The painted colour: the height gradient, the texture's broad values.
	if (facet > 0.0) {
		vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = normalize(mix(NORMAL, fn, facet));
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = smoothstep(gradient_from, gradient_to, wpos.y);
	vec3 paint = mix(low_color.rgb, high_color.rgb, up);
	float broad = dot(textureLod(albedo_tex, UV, 3.0).rgb, vec3(0.299, 0.587, 0.114));
	paint *= mix(1.0, 0.6 + broad * 1.6, paint_detail);
	paint *= 1.0 + top_lift * max(wn.y, 0.0);
	rock = mix(rock, paint, painted);
	vec3 albedo = mix(rock, mix(crust_color.rgb, low_color.rgb * 0.6, painted), lava);
	ALBEDO = mix(albedo, c, hot) * tint.rgb;
	ROUGHNESS = max(texture(rough_tex, UV).g, rough_floor);
	SPECULAR = specular_amount;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	vec3 glow = c * hot * crack_gain + c * (lava - hot) * ember_gain;
	if (flow > 0.0) {
		// Two slanted wave trains, offset by UV so neighbouring seams don't pulse together.
		float y = wpos.y * flow_scale + TIME * flow_speed;
		float w = sin(y * 2.3 + UV.x * 17.0) * 0.5 + 0.5;
		w = w * (sin(y * 1.1 - UV.y * 11.0) * 0.5 + 0.5);
		glow *= mix(1.0, 0.45 + 1.6 * smoothstep(0.25, 0.9, w), flow * lava);
	}
	if (molten > 0.0 && lava > 0.0) {
		// The strand's look, on the paint: the bright paint is the melt's
		// middle, the rest of a molten patch its crusted edge.
		float run = wpos.y + TIME * molten_speed + molten_seed * 7.0;
		// Round the pillar, not along the texture's islands, which cut the
		// flow into bands.
		vec3 axis = wpos - NODE_POSITION_WORLD;
		float across = atan(axis.z, axis.x) * 5.0 + molten_seed * 13.0;
		float n = m_noise(vec2(across, run * 2.4));
		float fine = m_noise(vec2(across * 2.3, run * 6.5));
		float surge = smoothstep(0.55, 0.95, sin(run * 2.1 + across * 1.7) * 0.5 + 0.5);
		float crust = smoothstep(0.5, 0.72, m_noise(vec2(across * 0.7, run * 1.4 + 3.0)));
		float plates = smoothstep(0.45, 0.6, m_noise(vec2(across * 1.3, run * 3.2 + 11.0)));
		// Only the seams' bright cores are melt; the rest of a painted patch
		// is its crust, glowing only where it cracks.
		float core = smoothstep(0.05, 0.45, hot / max(lava, 0.001));
		float t = core * (0.62 + 0.32 * n + 0.14 * fine + surge * 0.3)
			- (crust * 0.6 + plates * 0.3) * molten_crust_amount * (1.1 - core * 0.8)
			+ (1.0 - core) * 0.22 * smoothstep(0.75, 0.95, fine);
		t = clamp(t, 0.0, 1.0);
		vec3 melt = mix(molten_hot.rgb, molten_core.rgb, smoothstep(0.62, 0.95, t));
		float mg = smoothstep(0.18, 0.55, t);
		vec3 molten_glow = melt * mg * molten_heat * 1.4 * (0.45 + 0.55 * t) * lava;
		ALBEDO = mix(ALBEDO, mix(molten_crust.rgb, molten_hot.rgb * 0.35, mg), lava * molten);
		glow = mix(glow, molten_glow, molten);
	}
	float h = clamp((heat_floor - wpos.y) / heat_depth, 0.0, 1.0);
	glow += heat_color.rgb * h * h * heat_gain;
	// The lava's light, rising: strongest low and on planes that face down.
	float near = 1.0 - smoothstep(heat_floor, heat_floor + bounce_height, wpos.y);
	glow += bounce_color.rgb * bounce_gain * near * (0.35 + 0.65 * max(-wn.y, 0.0)) * painted;
	// Wide cracks: a blurred copy of the crack mask, glowing past the line.
	vec3 cb = textureLod(albedo_tex, UV, halo_blur).rgb;
	float hb = smoothstep(0.15, 0.35, cb.r - cb.b) * smoothstep(crack_from * 0.7, crack_to, cb.g);
	glow += mix(heat_color.rgb, molten_hot.rgb, molten) * hb * crack_halo * painted;
	EMISSION = glow;
}
