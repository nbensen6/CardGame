shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Faceted basalt for the Cinder Jackal's set (arenas/props/ember/).
// Flat faces come from the mesh (every face has its own vertices); this adds:
//   - colour: top_color on faces that look up, side_color on walls, times the
//     vertex colour each face was given when it was built (its own shade);
//   - veins: thin glowing cracks, the edges of a 3D cell pattern in world
//     space, kept only where a slower noise lets them through (vein_cover);
//   - heat from below: everything under heat_floor glows more the deeper it
//     goes, so a rock's foot in the lava and a floor plate's sides in the
//     cracks light up without any extra lights.
// All in world space, so a piece can be moved, turned and scaled freely.

uniform vec4 top_color : source_color = vec4(0.26, 0.24, 0.27, 1.0);
uniform vec4 side_color : source_color = vec4(0.13, 0.12, 0.14, 1.0);
uniform vec4 vein_color : source_color = vec4(1.0, 0.42, 0.07, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.75, 0.30, 1.0);
// Veins: cells per world unit, line width (0..0.3), how much of the rock
// carries them (0 none .. 1 all), and how bright they burn.
uniform float vein_scale = 0.16;
uniform float vein_width : hint_range(0.0, 0.3) = 0.07;
uniform float vein_cover : hint_range(0.0, 1.0) = 0.45;
uniform float vein_gain = 2.6;
// Heat from below: starts at heat_floor (world y) and is full heat_depth under it.
uniform float heat_floor = 0.6;
uniform float heat_depth = 1.6;
uniform float heat_gain = 2.2;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)),
		dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i).x;
	float n100 = hash3(i + vec3(1, 0, 0)).x;
	float n010 = hash3(i + vec3(0, 1, 0)).x;
	float n110 = hash3(i + vec3(1, 1, 0)).x;
	float n001 = hash3(i + vec3(0, 0, 1)).x;
	float n101 = hash3(i + vec3(1, 0, 1)).x;
	float n011 = hash3(i + vec3(0, 1, 1)).x;
	float n111 = hash3(i + vec3(1, 1, 1)).x;
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

// Distance to the nearest cell edge (second-nearest minus nearest feature).
float cell_edge(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = hash3(i + g);
				float d = length(g + o - f);
				if (d < d1) {
					d2 = d1;
					d1 = d;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return d2 - d1;
}

void fragment() {
	float up = smoothstep(0.35, 0.8, wnorm.y);
	vec3 base = mix(side_color.rgb, top_color.rgb, up) * COLOR.rgb;
	ALBEDO = base;
	ROUGHNESS = 1.0;

	vec3 glow = vec3(0.0);
	if (vein_cover > 0.0) {
		// Squash the cells along y a little so cracks run up the rock.
		vec3 q = wpos * vein_scale * vec3(1.0, 0.55, 1.0);
		float e = cell_edge(q);
		float line = 1.0 - smoothstep(vein_width * 0.45, vein_width, e);
		float core = 1.0 - smoothstep(0.0, vein_width * 0.4, e);
		float mask = smoothstep(1.0 - vein_cover - 0.08, 1.0 - vein_cover + 0.08,
			vnoise(wpos * vein_scale * 0.35 + vec3(7.0, 3.0, 1.0)));
		glow += mix(vein_color.rgb, hot_color.rgb, core) * line * mask * vein_gain;
	}
	float h = clamp((heat_floor - wpos.y) / heat_depth, 0.0, 1.0);
	glow += mix(vein_color.rgb, hot_color.rgb, h * h) * h * h * heat_gain;
	EMISSION = glow;
}
