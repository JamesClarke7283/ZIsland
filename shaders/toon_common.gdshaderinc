// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Shared fragment for every vertex-painted model.
// COLOR.rgb = paint (sRGB), COLOR.a = baked AO, UV.x = tint region, UV.y = glow.
#include "res://shaders/cel.gdshaderinc"

global uniform float night;
uniform vec3 ao_tint : source_color = vec3(0.40, 0.30, 0.62);
uniform float glow_strength = 2.2;

vec3 paint_colour(vec4 c) {
	return pow(c.rgb, vec3(2.2)) * mix(ao_tint, vec3(1.0), smoothstep(0.0, 0.95, c.a));
}

// Region 5 is lamp and window glass: barely lit by day, bright at night.
float glow_amount(vec2 uv) {
	return uv.y * (int(uv.x * 16.0) == 5 ? mix(0.10, 1.0, night) : 1.0);
}
