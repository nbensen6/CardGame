shader_type spatial;
// fog_disabled: the arena's haze and volumetric fog wash a far beast to a flat
// shadow; the beast is the subject, so it stays out of them.
render_mode diffuse_burley, specular_schlick_ggx, cull_back, fog_disabled;

// A Meshy beast in its own painted colours (cinder_jackal_v3, 2026-12-04:
// Nick couldn't see the titan under the toon shading and the haze). The
// texture as painted, lifted a little so dark basalt still reads, and the
// painted lava seams glow: wherever the paint is orange (red well above blue)
// and bright.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Lifts the darks without flattening the lights.
uniform float lift = 0.05;
uniform float brightness = 1.15;
uniform float roughness = 0.75;
uniform float specular_amount = 0.25;
// The seams: how orange and how bright paint must be, and how hard it glows.
uniform float lava_from = 0.18;
uniform float lava_to = 0.4;
uniform float lava_bright = 0.45;
uniform float lava_gain = 2.2;
uniform vec4 lava_color : source_color = vec4(1.0, 0.55, 0.18, 1.0);
// Rim light so the silhouette separates from the dark rocks behind.
uniform vec4 rim_color : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float rim_gain = 0.35;
// A hit: everything pushed toward white (combat_3d._hit_flash).
uniform float hit_flash = 0.0;
// Read the full-size texture only, never a mip. Meshy packs differently
// coloured UV islands a few texels apart, so at a hunter's distance the mips
// mix the toes' yellow into the body's seams and every seam draws as a line
// (Nick, 2026-12-10: "i can see lines in the frog"). Fine for a flat-painted
// body; a detailed texture would shimmer, so it is opt-in per model.
uniform bool tex_lod0 = false;

void fragment() {
	vec3 c = tex_lod0 ? textureLod(albedo_tex, UV, 0.0).rgb : texture(albedo_tex, UV).rgb;
	vec3 base = (c + lift) * brightness * tint.rgb;
	float orange = smoothstep(lava_from, lava_to, c.r - c.b);
	float bright = smoothstep(lava_bright - 0.15, lava_bright + 0.2, max(c.r, c.g));
	float lava = orange * bright;
	ALBEDO = mix(base, vec3(1.0), hit_flash * 0.12);
	ROUGHNESS = roughness;
	SPECULAR = specular_amount;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * lava_color.rgb * lava * lava_gain + rim_color.rgb * rim * rim_gain
		+ vec3(1.0, 0.8, 0.6) * hit_flash * 0.12;
}
