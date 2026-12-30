// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// Painted sky dome that follows the camera.

global uniform float night;
uniform vec3 top : source_color = vec3(0.24, 0.62, 0.93);
uniform vec3 mid : source_color = vec3(0.52, 0.84, 0.97);
uniform vec3 horizon : source_color = vec3(0.86, 0.96, 0.97);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);
uniform vec3 moon_dir = vec3(-0.4, 0.6, -0.5);
uniform vec3 sun_col : source_color = vec3(1.0, 0.96, 0.78);

varying vec3 dir;

void vertex() {
	dir = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 500.0, 1.0);
	POSITION.z = 0.00001 * POSITION.w;
}

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void fragment() {
	vec3 d = normalize(dir);
	float y = d.y;
	vec3 c = mix(horizon, mid, smoothstep(-0.02, 0.16, y));
	c = mix(c, top, smoothstep(0.12, 0.62, y));
	float s = dot(d, normalize(sun_dir));
	c = mix(c, sun_col, smoothstep(0.985, 0.9995, s) * 0.45 * (1.0 - night));
	c = mix(c, sun_col * 1.4, smoothstep(0.9968, 0.9972, s) * (1.0 - night));
	if (night > 0.01) {
		vec3 q = d * 90.0;
		vec3 cell = floor(q);
		float r = hash(cell);
		float l = length(fract(q) - 0.5);
		float tw = 0.65 + 0.35 * sin(TIME * (1.0 + r * 3.0) + r * 40.0);
		float star = step(0.985, r) * smoothstep(0.34, 0.12, l) * tw * smoothstep(0.02, 0.25, y);
		c += star * night * vec3(1.0, 0.97, 0.85);
		vec3 m = normalize(moon_dir);
		float k = dot(d, m);
		float bite = dot(d, normalize(m + vec3(0.035, 0.022, 0.0)));
		float disc = smoothstep(0.9955, 0.9960, k);
		vec3 mc = mix(vec3(1.0, 0.95, 0.78), vec3(0.92, 0.84, 0.66), smoothstep(0.9975, 0.9979, dot(d, normalize(m + vec3(-0.03, -0.02, 0.01)))));
		c = mix(c, mc * 1.15, disc * night);
		c += vec3(0.45, 0.50, 0.85) * smoothstep(0.955, 1.0, k) * 0.35 * night;
	}
	ALBEDO = c;
}
