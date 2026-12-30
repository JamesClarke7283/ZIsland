// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type canvas_item;
// Round (or square) window into the painted island map, turned to match the view.
uniform sampler2D map : source_color, filter_linear, repeat_disable;
uniform vec2 centre = vec2(0.5);
uniform float span = 0.2;
uniform float angle = 0.0;
uniform float night_tint = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float c = cos(angle);
	float s = sin(angle);
	vec2 q = vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
	vec3 col = texture(map, centre + q * span * 0.5).rgb;
	col = mix(col, col * vec3(0.52, 0.55, 0.95), night_tint * 0.6);
	col *= 1.0 - 0.28 * smoothstep(0.7, 1.0, r);
	float w = fwidth(r);
	COLOR = vec4(col, 1.0 - smoothstep(1.0 - w * 1.5, 1.0, r));
}
