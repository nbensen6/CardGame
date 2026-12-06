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
// The drop shadow (CSS: 0 8px 24px rgba(0,0,0,.35)), drawn only outside the
// rectangle the way CSS does. A StyleBox shadow sits under the 55% face too
// and darkens the glass. `margin_px` is how far the rect reaches past the panel.
uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.35);
uniform vec2 shadow_offset = vec2(0.0, 8.0);
uniform float shadow_blur = 24.0;
uniform float margin_px = 0.0;

float rrect(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 full = size_px + vec2(margin_px * 2.0);
	vec2 p = UV * full - full * 0.5;
	float rr = min(radius_px, min(size_px.x, size_px.y) * 0.5);
	float d = rrect(p, size_px * 0.5, rr);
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
	float ds = rrect(p - shadow_offset, size_px * 0.5, rr);
	float sa = shadow_color.a * (1.0 - smoothstep(-shadow_blur * 0.5, shadow_blur * 0.5, ds));
	// Panel inside, shadow outside, never both.
	vec4 sh = vec4(shadow_color.rgb, sa * (1.0 - a));
	COLOR = vec4(mix(sh.rgb, c, a), a + sh.a);
}
