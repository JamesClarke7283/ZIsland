// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Inverted-hull ink line. Constant pixel width up close, thinning out with distance.
uniform float width = 2.6;            // pixels at 1080p
uniform float max_distance = 16.0;    // line stops growing in world space past this
uniform vec3 ink : source_color = vec3(0.09, 0.05, 0.16);
uniform float colour_bleed : hint_range(0.0, 1.0) = 0.22;

float ink_offset(vec4 view_pos, mat4 projection, mat4 model) {
	float dist = min(-view_pos.z, max_distance);
	float px = 2.0 * max(dist, 0.15) / (abs(projection[1][1]) * 1080.0);
	return width * px / max(length(model[1].xyz), 0.001);
}
