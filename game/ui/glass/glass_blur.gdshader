shader_type canvas_item;
// The frosted glass behind every Ember Glass HUD panel (design/progress/
// hud-glass.md): what is on screen under the panel, blurred and a little more
// saturated, clipped to the panel's rounded rectangle. The panel's own face
// and edge draw over it. The mockup's CSS: backdrop-filter: blur(10px)
// saturate(1.2).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 size_px = vec2(100.0, 100.0);
uniform float radius_px = 14.0;
// Blur, as a mip level of the screen copy (each level halves it).
uniform float lod = 3.2;
uniform float saturation = 1.2;

float rrect(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * size_px - size_px * 0.5;
	float d = rrect(p, size_px * 0.5, min(radius_px, min(size_px.x, size_px.y) * 0.5));
	float a = clamp(0.5 - d, 0.0, 1.0);
	// Four taps round the pixel at the chosen mip: smooths the mip's blockiness.
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod) * 0.5;
	vec3 c = textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb;
	c *= 0.25;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	COLOR = vec4(c, a);
}
