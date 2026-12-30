// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;
// depth_draw_never keeps the hull out of the depth and shadow passes, so only the visible rim costs anything.

#include "res://shaders/ink.gdshaderinc"

void vertex() {
	VERTEX += NORMAL * ink_offset(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX, MODEL_MATRIX);
}

void fragment() {
	ALBEDO = mix(ink, pow(COLOR.rgb, vec3(2.2)) * 0.35, colour_bleed);
}
