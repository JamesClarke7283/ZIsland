// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;
#include "res://shaders/ink.gdshaderinc"
void vertex() {
	float w = INSTANCE_CUSTOM.b * VERTEX.y * 0.03;
	VERTEX.x += sin(TIME * 47.0 + VERTEX.y * 3.0) * w;
	VERTEX.z += cos(TIME * 53.0 + VERTEX.y * 2.0) * w;
	VERTEX += NORMAL * ink_offset(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX, MODEL_MATRIX);
}
void fragment() {
	ALBEDO = mix(ink, pow(COLOR.rgb, vec3(2.2)) * 0.35, colour_bleed);
}
