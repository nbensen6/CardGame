shader_type canvas_item;
// One piece of the Lab card face (a panel, the art, the name band, a rule):
// its own rounded-rect edge, smoothed in SCREEN pixels via fwidth, so a card
// tilted in the hand keeps clean edges on every renderer, with no clip mask
// and no 2D MSAA (card_view.gd, _lab_round).
uniform vec2 size = vec2(100.0, 100.0);
uniform vec4 radii = vec4(0.0);   // top-left, top-right, bottom-right, bottom-left
// A vertical fill instead of the node's own colour (the rules panel).
uniform bool grad = false;
uniform vec4 grad_top : source_color = vec4(1.0);
uniform vec4 grad_bottom : source_color = vec4(1.0);
varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (grad) {
		COLOR = mix(grad_top, grad_bottom, clamp(local.y / size.y, 0.0, 1.0));
	}
	vec2 c = local - size * 0.5;
	float r = c.x < 0.0 ? (c.y < 0.0 ? radii.x : radii.w) : (c.y < 0.0 ? radii.y : radii.z);
	vec2 q = abs(c) - size * 0.5 + vec2(r);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
	float aa = max(fwidth(d), 1e-4);
	COLOR.a *= clamp(0.5 - d / aa, 0.0, 1.0);
}
