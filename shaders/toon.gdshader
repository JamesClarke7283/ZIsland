// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled;
// Characters, weapons, build pieces: anything that moves or needs its own tint or hit flash.

#include "res://shaders/toon_common.gdshaderinc"

instance uniform vec3 tint_skin : source_color = vec3(1.0);
instance uniform vec3 tint_shirt : source_color = vec3(1.0);
instance uniform vec3 tint_pants : source_color = vec3(1.0);
instance uniform vec3 tint_hair : source_color = vec3(1.0);
instance uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);

void fragment() {
	vec3 paint = paint_colour(COLOR);
	int region = int(UV.x * 16.0);
	if (region == 1) paint *= tint_skin;
	else if (region == 2) paint *= tint_shirt;
	else if (region == 3) paint *= tint_pants;
	else if (region == 4) paint *= tint_hair;
	ALBEDO = mix(paint, flash.rgb, flash.a);
	EMISSION = paint * glow_amount(UV) * glow_strength + flash.rgb * flash.a * 0.6;
	ROUGHNESS = 1.0;
}
