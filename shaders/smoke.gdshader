// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, shadows_disabled;
// Endless column of puffs. INSTANCE_CUSTOM = phase, spread, rise speed, darkness.
global uniform vec4 daylight : source_color;
varying float ny;
varying flat vec3 tone;
void vertex() {
	float a = fract(TIME * INSTANCE_CUSTOM.b + INSTANCE_CUSTOM.r);
	float s = smoothstep(0.0, 0.18, a) * (0.45 + a * 1.5) * (1.0 - smoothstep(0.72, 1.0, a));
	float q = INSTANCE_CUSTOM.r * 40.0;
	VERTEX = VERTEX * s + vec3(sin(q + a * 5.0) * a * INSTANCE_CUSTOM.g + a * a * 2.2, a * 7.0, cos(q * 1.7 + a * 4.0) * a * INSTANCE_CUSTOM.g + a * a);
	ny = NORMAL.y;
	tone = mix(vec3(0.95, 0.93, 0.98), vec3(0.30, 0.25, 0.34), INSTANCE_CUSTOM.a);
}
void fragment() {
	vec3 c = tone * mix(vec3(0.62, 0.62, 0.80), vec3(1.0), smoothstep(-0.05, 0.05, ny));
	ALBEDO = c * mix(daylight.rgb, vec3(1.0), 0.15);
}
