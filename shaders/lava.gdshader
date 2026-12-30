// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://shaders/ground.gdshaderinc"
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = texture(noise_tex, UV * 0.55 + vec2(TIME * 0.010, TIME * 0.006)).r;
	float b = texture(noise_tex, UV * 0.80 - vec2(TIME * 0.008, -TIME * 0.005)).g;
	float v = a * 0.6 + b * 0.4;
	vec3 c = mix(vec3(0.85, 0.09, 0.01), vec3(1.0, 0.32, 0.02), smoothstep(0.40, 0.44, v));
	c = mix(c, vec3(1.0, 0.72, 0.12), smoothstep(0.56, 0.60, v));
	c = mix(c, vec3(0.16, 0.05, 0.05), smoothstep(0.33, 0.28, v));
	c = mix(c, vec3(1.0, 0.85, 0.35), smoothstep(0.90, 0.97, length(p)));
	ALBEDO = c * 1.25;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = step(length(p), 1.0);
}
