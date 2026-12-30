// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Soft two-step glow around lamps after dark. INSTANCE_CUSTOM.rgb = colour, a = always-on amount.
#include "res://shaders/billboard.gdshaderinc"
global uniform float night;
varying flat vec4 tint;
void vertex() {
	tint = vec4(INSTANCE_CUSTOM.rgb, max(night, INSTANCE_CUSTOM.a));
	MODELVIEW_MATRIX = card_facing(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	if (tint.a < 0.02) VERTEX = vec3(0.0);
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float g = smoothstep(1.0, 0.0, d) * 0.30 + smoothstep(0.52, 0.46, d) * 0.16 + smoothstep(0.24, 0.20, d) * 0.20;
	ALBEDO = tint.rgb * tint.a;
	ALPHA = g * smoothstep(1.0, 0.92, d);
}
