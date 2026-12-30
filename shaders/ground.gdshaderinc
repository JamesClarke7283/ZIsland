// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Ground colour shared by the terrain and the grass blades, so the two melt into each other.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

vec3 grass_colour(vec2 p, float h, vec3 n1, vec3 n2) {
	vec3 g = mix(srgb(vec3(0.555, 0.835, 0.320)), srgb(vec3(0.430, 0.760, 0.290)), smoothstep(0.47, 0.53, n1.r));
	g = mix(g, srgb(vec3(0.680, 0.890, 0.370)), smoothstep(0.76, 0.80, n2.g) * 0.75);
	g = mix(g, srgb(vec3(0.330, 0.660, 0.300)), smoothstep(0.80, 0.84, n1.g) * 0.55);
	return mix(g, srgb(vec3(0.290, 0.600, 0.330)), smoothstep(9.0, 22.0, h) * 0.55);
}
