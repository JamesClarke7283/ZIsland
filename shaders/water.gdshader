// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Opaque cartoon sea. Depth comes from the baked height map, so shallows, foam rings and bands are free.

#include "res://shaders/ground.gdshaderinc"

global uniform vec4 daylight : source_color;
global uniform float night;
uniform sampler2D height_tex : repeat_disable, filter_linear;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float near = smoothstep(140.0, 20.0, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	VERTEX.y += (sin(wp.x * 0.35 + TIME * 1.1) + sin(wp.z * 0.42 - TIME * 0.9)) * 0.05 * near;
}

void fragment() {
	vec2 p = wp.xz;
	float t = TIME;
	vec2 huv = (p + 257.0) / 514.0;
	float inside = step(abs(huv.x - 0.5), 0.497) * step(abs(huv.y - 0.5), 0.497);
	float depth = mix(7.0, -textureLod(height_tex, huv, 0.0).r, inside);
	vec3 a = texture(noise_tex, p * 0.018 + vec2(t * 0.006, t * 0.004)).rgb;
	vec3 b = texture(noise_tex, p * 0.029 - vec2(t * 0.007, -t * 0.003)).rgb;
	float wob = (a.r + b.r - 1.0);
	float d = depth + wob * 0.9 * clamp(depth, 0.0, 1.5);

	vec3 c = mix(srgb(vec3(0.930, 0.900, 0.690)), srgb(vec3(0.520, 0.930, 0.850)), smoothstep(0.02, 0.30, d));
	c = mix(c, srgb(vec3(0.310, 0.830, 0.840)), smoothstep(0.85, 0.95, d));
	c = mix(c, srgb(vec3(0.190, 0.660, 0.850)), smoothstep(2.10, 2.25, d));
	c = mix(c, srgb(vec3(0.150, 0.520, 0.790)), smoothstep(4.20, 4.40, d));

	// lazy caustic web
	float web = abs(a.g + b.g - 1.0);
	float dist = length(p - CAMERA_POSITION_WORLD.xz);
	c = mix(c, c * 1.35 + 0.05, (1.0 - smoothstep(0.018, 0.034, web)) * smoothstep(0.35, 0.8, d) * (1.0 - smoothstep(60.0, 160.0, dist)) * 0.75);

	// foam: a breathing edge plus rings rolling in
	float swell = sin(t * 0.9 + a.r * 7.0) * 0.5 + 0.5;
	float foam = 1.0 - smoothstep(0.07 + swell * 0.10, 0.10 + swell * 0.10, depth + (b.g - 0.5) * 0.14);
	float ring = sin(depth * 10.0 + t * 1.15 + a.r * 5.0);
	foam = max(foam, smoothstep(0.90, 0.95, ring) * smoothstep(1.05, 0.55, depth) * smoothstep(0.42, 0.55, b.g) * inside);
	c = mix(c, vec3(1.0), foam * 0.95);

	// a hint of sky at grazing angles
	float f = pow(1.0 - clamp(VIEW.y, 0.0, 1.0), 1.0);
	vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	c = mix(c, srgb(vec3(0.62, 0.86, 0.95)), pow(1.0 - clamp(v.y, 0.0, 1.0), 6.0) * 0.45 * (1.0 - foam));
	// moon glints
	float glint = step(0.965, a.b) * step(0.5, b.g);
	ALBEDO = c * daylight.rgb + glint * night * 0.35 * vec3(0.8, 0.9, 1.0) * (1.0 - smoothstep(80.0, 200.0, dist));
}
