// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled;
// Batched scenery: tints are already baked into the vertex colours.

#include "res://shaders/toon_common.gdshaderinc"

void fragment() {
	vec3 paint = paint_colour(COLOR);
	ALBEDO = paint;
	EMISSION = paint * glow_amount(UV) * glow_strength;
	ROUGHNESS = 1.0;
}
