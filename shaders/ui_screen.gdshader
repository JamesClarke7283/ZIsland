// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type canvas_item;
// Full-screen feelings: red edges when hurt, tunnel vision when nearly out, and the rifle scope.
uniform float hurt = 0.0;
uniform float low = 0.0;
uniform float scope = 0.0;
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);
uniform float aspect = 1.7778;
void fragment() {
	vec2 p = (UV * 2.0 - 1.0);
	float e = length(p * vec2(0.86, 0.92));
	float wob = 0.03 * sin(atan(p.y, p.x) * 9.0 + TIME * 2.0) + 0.02 * sin(atan(p.y, p.x) * 17.0 - TIME * 3.0);
	float edge = smoothstep(0.78, 1.28, e + wob);
	float beat = 0.75 + 0.25 * sin(TIME * 6.0);
	vec4 c = vec4(0.75, 0.03, 0.08, edge * clamp(hurt * 0.9 + low * beat * 0.75, 0.0, 0.95));
	c = mix(c, vec4(flash.rgb, 1.0), flash.a);
	if (scope > 0.5) {
		float r = length(p * vec2(aspect, 1.0));
		float w = fwidth(r) * 1.5;
		float ring = smoothstep(0.86 - w, 0.86, r);
		float shade = smoothstep(0.62, 0.86, r) * 0.55;
		c = mix(vec4(0.0, 0.0, 0.02, max(shade, c.a * 0.5)), vec4(0.05, 0.03, 0.10, 1.0), ring);
	}
	COLOR = c;
}
