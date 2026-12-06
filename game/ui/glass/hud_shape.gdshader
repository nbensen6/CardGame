shader_type canvas_item;
// A rounded rectangle filled with a gradient, for the Ember Glass HUD's solid
// pieces (End Turn, the health bars, the climb fill): StyleBoxFlat draws only
// one colour. Up to three stops along the gradient, an optional edge and an
// optional 1 px light line along the inside top (the mockup's inset highlight).

uniform vec2 size_px = vec2(100.0, 20.0);
uniform float radius_px = 10.0;
uniform vec4 color_a : source_color = vec4(0.76, 0.15, 0.11, 1.0);
uniform vec4 color_b : source_color = vec4(1.0, 0.42, 0.17, 1.0);
uniform vec4 color_c : source_color = vec4(1.0, 0.69, 0.36, 1.0);
// Where color_b sits, 0..1 along the gradient.
uniform float mid = 0.7;
// 0 runs left to right, 1 top to bottom, 2 bottom to top, 3 top-left to
// bottom-right (the mockup's 135deg).
uniform int direction = 0;
uniform vec4 edge_color : source_color = vec4(0.0);
uniform float edge_px = 0.0;
uniform vec4 inset_top : source_color = vec4(0.0);
// How much of the width is filled, for a bar: 1 is all of it.
uniform float fill = 1.0;

float rrect(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = UV * size_px;
	vec2 sz = size_px;
	float r = min(radius_px, min(sz.x, sz.y) * 0.5);
	// The filled part only, so a bar's end stays rounded.
	vec2 fsz = vec2(max(sz.x * fill, 0.0), sz.y);
	float d = rrect(px - fsz * 0.5, fsz * 0.5, min(r, fsz.x * 0.5));
	float a = clamp(0.5 - d, 0.0, 1.0);
	float t = direction == 0 ? px.x / sz.x : (direction == 1 ? UV.y : (direction == 2 ? 1.0 - UV.y : (UV.x + UV.y) * 0.5));
	vec4 c = t < mid ? mix(color_a, color_b, t / max(mid, 0.0001))
		: mix(color_b, color_c, (t - mid) / max(1.0 - mid, 0.0001));
	if (edge_px > 0.0) {
		float e = clamp(0.5 - (abs(d + edge_px * 0.5) - edge_px * 0.5), 0.0, 1.0);
		c = mix(c, vec4(edge_color.rgb, 1.0), e * edge_color.a);
	}
	if (inset_top.a > 0.0 && px.y > 0.5 && px.y < 1.6 + 0.5) {
		c.rgb = mix(c.rgb, inset_top.rgb, inset_top.a);
	}
	COLOR = vec4(c.rgb, c.a * a);
}
