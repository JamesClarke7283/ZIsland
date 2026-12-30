// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, shadows_disabled;
// Hologram of the piece about to be placed.
uniform vec4 tint : source_color = vec4(0.35, 1.0, 0.45, 0.45);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float e = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	float s = step(0.5, fract((wp.x + wp.y + wp.z) * 1.6 - TIME * 0.7));
	ALBEDO = tint.rgb * (0.75 + e * 0.7 + s * 0.12);
	ALPHA = tint.a * (0.55 + e * 0.6 + s * 0.12);
}
