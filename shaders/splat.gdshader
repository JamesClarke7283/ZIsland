// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_draw_never;
// Cartoon goo puddles. INSTANCE_CUSTOM = seed, birth time, life, wetness. COLOR = goo colour.
#include "res://shaders/cel.gdshaderinc"

uniform float now = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying flat vec4 info;
varying flat vec3 paint;

void vertex() {
	info = INSTANCE_CUSTOM;
	paint = COLOR.rgb;
	float age = now - info.g;
	float s = clamp(age * 9.0, 0.0, 1.0);
	s = s * (1.0 + 0.25 * sin(min(age, 0.5) * 12.0) * exp(-age * 7.0));
	s *= 1.0 - smoothstep(info.b - 2.5, info.b, age);
	VERTEX *= s;
	if (s < 0.01) VERTEX = vec3(0.0);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * v;
	vec4 near = PROJECTION_MATRIX * vec4(v.xyz * (1.0 - 0.06 / max(-v.z, 0.2)), 1.0);
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	vec2 dir = p / max(r, 0.001);
	float n = texture(noise_tex, dir * 0.11 + info.r * 3.7).r - 0.5;
	float spikes = pow(0.5 + 0.5 * sin(a * (5.0 + floor(info.r * 5.0)) + info.r * 20.0 + n * 6.0), 3.0);
	float edge = 0.46 + n * 0.55 + spikes * 0.26;
	// droplets flung further out
	vec2 q = p * 4.2 + info.r * 11.0;
	vec2 cell = floor(q);
	float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5);
	float drop = length(fract(q) - 0.5 - (h - 0.5) * 0.3) - (h - 0.62) * 0.9;
	float d = min(r - edge, max(drop * 0.24, r - 0.96));
	if (d > 0.0) discard;
	vec3 c = paint;
	c = mix(c, c * 0.52, smoothstep(-0.05, -0.035, d));
	float shine = smoothstep(0.10, 0.07, length(p - vec2(-0.12, -0.14) - n * 0.2)) + smoothstep(0.045, 0.03, length(p - vec2(0.10, -0.20)));
	c = mix(c, vec3(1.0), clamp(shine, 0.0, 1.0) * 0.55 * info.a);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
