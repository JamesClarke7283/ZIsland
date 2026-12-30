// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
global uniform vec4 daylight : source_color;
global uniform float night;
uniform vec3 shade : source_color = vec3(0.66, 0.76, 0.95);
varying float ny;
void vertex() { ny = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y; }
void fragment() {
	vec3 c = mix(shade, vec3(1.0), smoothstep(-0.20, -0.08, ny));
	c = mix(c, vec3(1.0, 0.985, 0.95) * 1.05, smoothstep(0.42, 0.50, ny));
	// unlit, so they have to be told that it is dark
	ALBEDO = c * mix(daylight.rgb, vec3(1.0), 0.12) * mix(1.0, 0.5, night);
}
