// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled;
// Trees and plants drawn through MultiMesh.
// INSTANCE_CUSTOM.rgb tints leaves (region 4), .a picks a petal colour (region 2), 1.0 = white.

#include "res://shaders/toon_common.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"
#include "res://shaders/melt.gdshaderinc"

varying flat vec3 leaf_tint;
varying flat vec3 petal_tint;

vec3 candy(float h) {
	// red, orange, yellow, pink, violet, blue
	if (h < 0.17) return vec3(1.00, 0.16, 0.14);
	if (h < 0.34) return vec3(1.00, 0.42, 0.08);
	if (h < 0.50) return vec3(1.00, 0.75, 0.10);
	if (h < 0.67) return vec3(1.00, 0.33, 0.55);
	if (h < 0.84) return vec3(0.52, 0.22, 0.92);
	if (h < 0.995) return vec3(0.22, 0.45, 1.00);
	return vec3(1.0);
}

void vertex() {
	leaf_tint = pow(INSTANCE_CUSTOM.rgb, vec3(2.2));
	petal_tint = candy(INSTANCE_CUSTOM.a);
	VERTEX += wind_offset(VERTEX, NORMAL, MODEL_MATRIX, floor(UV.x * 16.0), TIME);
	VERTEX *= room_to_grow(MODEL_MATRIX);
}

void fragment() {
	if (melts(VERTEX, FRAGCOORD.xy)) discard;
	vec3 paint = paint_colour(COLOR);
	int region = int(UV.x * 16.0);
	if (region == 4) paint *= leaf_tint;
	else if (region == 2) paint *= petal_tint;
	ALBEDO = paint;
	EMISSION = paint * UV.y * glow_strength * mix(0.25, 1.0, night);
	ROUGHNESS = 1.0;
}
