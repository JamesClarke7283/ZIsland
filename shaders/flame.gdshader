// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Three-tone cartoon fire on an upright card.
#include "res://shaders/billboard.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 outer : source_color = vec3(1.0, 0.27, 0.07);
uniform vec3 middle : source_color = vec3(1.0, 0.60, 0.10);
uniform vec3 core : source_color = vec3(1.0, 0.95, 0.55);
varying flat float seed;
void vertex() {
	seed = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61);
	MODELVIEW_MATRIX = card_upright(VIEW_MATRIX, MODEL_MATRIX, CAMERA_POSITION_WORLD);
}
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME + seed * 17.0;
	float n = texture(noise_tex, vec2(p.x * 0.16 + seed, p.y * 0.26 - t * 0.55)).r - 0.5;
	float m = texture(noise_tex, vec2(p.x * 0.30 - seed, p.y * 0.45 - t * 0.90)).g - 0.5;
	p.x += (n * 1.5 + m * 0.5) * p.y * 0.9;
	float w = 0.62 * sqrt(clamp(p.y * 5.0 + 0.25, 0.0, 1.0)) * pow(clamp(1.0 - p.y * (0.98 - n * 0.5), 0.0, 1.0), 0.75);
	float d = w - abs(p.x);
	ALPHA = d;
	ALPHA_SCISSOR_THRESHOLD = 0.01;
	vec3 c = mix(outer, middle, step(0.14, d - p.y * 0.05));
	c = mix(c, core, step(0.30, d + (0.25 - p.y) * 0.35));
	ALBEDO = c * 1.5;
}
