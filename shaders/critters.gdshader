// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Butterflies by day, fireflies by night, wrapped in a tile around the camera.
// INSTANCE_CUSTOM = tile x, tile z, phase, colour pick. COLOR.r = wing side, COLOR.g = 1 for fireflies.
global uniform float night;
global uniform vec4 daylight : source_color;
uniform sampler2D height_tex : repeat_disable, filter_linear;
uniform vec3 centre;
uniform float tile = 60.0;
varying flat vec3 tint;
varying float bug;
void vertex() {
	vec2 t = INSTANCE_CUSTOM.xy * tile;
	vec2 p = t + floor((centre.xz - t) / tile + 0.5) * tile;
	float h = textureLod(height_tex, (p + 257.0) / 514.0, 0.0).r;
	float ph = INSTANCE_CUSTOM.z * 6.2832;
	bug = COLOR.g;
	float on = bug > 0.5 ? smoothstep(0.5, 0.9, night) : 1.0 - smoothstep(0.2, 0.5, night);
	on *= step(1.2, h) * step(h, 22.0) * smoothstep(0.5, 0.40, length(p - centre.xz) / tile);
	float tt = TIME * (bug > 0.5 ? 0.35 : 0.8) + ph;
	vec3 o = vec3(p.x + sin(tt * 1.3 + ph) * 2.2 + sin(tt * 2.9) * 0.5, h + 1.1 + sin(tt * 2.1 + ph) * 0.55, p.y + cos(tt * 1.1) * 2.2);
	vec3 v = VERTEX;
	if (bug > 0.5) {
		v = (INV_VIEW_MATRIX * vec4(v * (0.55 + 0.45 * sin(TIME * 2.0 + ph * 9.0)), 0.0)).xyz;
	} else {
		float flap = sin(TIME * 17.0 + ph * 5.0) * 1.05 + 0.25;
		float side = COLOR.r * 2.0 - 1.0;
		v = vec3(side * cos(flap) * abs(v.x), sin(flap) * abs(v.x), v.z);
		float yaw = tt * 1.7 + sin(tt) * 2.0;
		v.xz = mat2(vec2(cos(yaw), sin(yaw)), vec2(-sin(yaw), cos(yaw))) * v.xz;
	}
	VERTEX = o + v * on;
	if (on < 0.01) VERTEX = vec3(0.0, -400.0, 0.0);
	float k = INSTANCE_CUSTOM.a;
	tint = k < 0.25 ? vec3(1.0, 0.45, 0.05) : k < 0.5 ? vec3(0.15, 0.45, 1.0) : k < 0.75 ? vec3(1.0, 0.85, 0.2) : vec3(1.0, 0.35, 0.65);
}
void fragment() {
	if (bug > 0.5) {
		float d = length(UV * 2.0 - 1.0);
		ALPHA = 1.0 - d;
		ALBEDO = mix(vec3(0.75, 1.0, 0.25), vec3(1.0, 1.0, 0.75), step(d, 0.45)) * 1.6;
	} else {
		vec2 q = UV;
		float a = 1.0 - length((q - vec2(0.45, 0.36)) / vec2(0.50, 0.38));
		float b = 1.0 - length((q - vec2(0.36, 0.76)) / vec2(0.36, 0.26));
		float w = max(a, b);
		ALPHA = w;
		ALBEDO = (w < 0.16 || q.x < 0.07 ? vec3(0.04, 0.02, 0.06) : tint) * daylight.rgb;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.02;
}
