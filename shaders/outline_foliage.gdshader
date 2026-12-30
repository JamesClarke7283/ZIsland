// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;

#include "res://shaders/ink.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"
#include "res://shaders/melt.gdshaderinc"

void vertex() {
	VERTEX += wind_offset(VERTEX, NORMAL, MODEL_MATRIX, floor(UV.x * 16.0), TIME);
	float ink_w = ink_offset(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX, MODEL_MATRIX);
	VERTEX += NORMAL * ink_w;
	VERTEX *= room_to_grow(MODEL_MATRIX);
	// Leaf undersides carry upward normals, so their hull would cover the leaf itself.
	// Sliding the whole hull back along the view ray leaves only the silhouette.
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * v;
	vec4 back = PROJECTION_MATRIX * vec4(v.xyz * (1.0 + (0.05 + ink_w * 3.0) / max(-v.z, 0.1)), 1.0);
	POSITION.z = back.z / back.w * POSITION.w;
}

void fragment() {
	if (melts(VERTEX, FRAGCOORD.xy)) discard;
	ALBEDO = mix(ink, vec3(0.05, 0.16, 0.10), colour_bleed);
}
