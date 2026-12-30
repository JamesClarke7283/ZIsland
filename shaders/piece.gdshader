// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled;
// Build pieces and other batched live objects.
// INSTANCE_CUSTOM: r = damage 0..1, g = white flash, b = wobble, a = glow boost

#include "res://shaders/toon_common.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying flat vec4 state;
varying vec3 wp;

void vertex() {
	state = INSTANCE_CUSTOM;
	float w = state.b * VERTEX.y * 0.03;
	VERTEX.x += sin(TIME * 47.0 + VERTEX.y * 3.0) * w;
	VERTEX.z += cos(TIME * 53.0 + VERTEX.y * 2.0) * w;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 paint = paint_colour(COLOR);
	if (state.r > 0.12) {
		float n = texture(noise_tex, vec2(wp.x + wp.z, wp.y) * 0.16).r;
		float m = texture(noise_tex, vec2(wp.x + wp.z, wp.y) * 0.41 + 0.4).g;
		float crack = smoothstep(0.040, 0.018, abs(n - 0.5 + (m - 0.5) * 0.25)) * smoothstep(0.9 - state.r, 1.0 - state.r * 0.55, m + 0.25);
		paint = mix(paint * (1.0 - state.r * 0.28), vec3(0.035, 0.015, 0.05), crack);
	}
	ALBEDO = mix(paint, vec3(1.0), state.g);
	EMISSION = paint * (glow_amount(UV) * glow_strength + state.a) + state.g * 0.5;
	ROUGHNESS = 1.0;
}
