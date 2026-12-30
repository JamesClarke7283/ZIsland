// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://shaders/cel.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"

uniform sampler2D splat_tex : repeat_disable, filter_linear_mipmap;   // R dirt, G paving, B soil, A ash

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = wp.xz;
	vec3 n1 = texture(noise_tex, p * 0.0125).rgb;
	vec3 n2 = texture(noise_tex, p * 0.047 + 0.3).rgb;
	vec4 s = texture(splat_tex, p / 512.0 + 0.5);
	float h = wp.y;
	vec3 c = grass_colour(p, h, n1, n2);
	float glow = 0.0;

	// beach
	float sand = 1.0 - smoothstep(1.80, 1.98, h + (n2.r - 0.5) * 0.9);
	vec3 sc = mix(srgb(vec3(0.975, 0.875, 0.630)), srgb(vec3(0.940, 0.810, 0.540)), smoothstep(0.60, 0.66, n2.g));
	sc = mix(sc, srgb(vec3(1.0, 0.930, 0.740)), smoothstep(0.80, 0.84, n2.b));
	sc = mix(srgb(vec3(0.800, 0.660, 0.450)), sc, smoothstep(0.22, 0.34, h + (n2.r - 0.5) * 0.25));
	c = mix(mix(c, srgb(vec3(0.80, 0.84, 0.40)), smoothstep(2.6, 1.9, h) * 0.5), sc, sand);

	// painted ground, each with a slightly wobbly crisp edge
	float w = (n2.b - 0.5) * 0.30;
	float soil = smoothstep(0.45, 0.55, s.b);
	float row = sin(p.y * 6.2832 / 1.27 - 0.6) + w;
	c = mix(c, mix(srgb(vec3(0.420, 0.270, 0.180)), srgb(vec3(0.590, 0.390, 0.250)), smoothstep(-0.25, 0.05, row)), soil);
	float ash = smoothstep(0.42, 0.54, s.a + w);
	vec3 ac = mix(srgb(vec3(0.400, 0.345, 0.440)), srgb(vec3(0.330, 0.280, 0.380)), smoothstep(0.52, 0.57, n2.g));
	c = mix(c, ac, ash);
	float dirt = smoothstep(0.42, 0.55, s.r + w);
	c = mix(c, c * 0.72, smoothstep(0.12, 0.40, s.r + w) * (1.0 - dirt) * 0.8);
	vec3 dc = mix(srgb(vec3(0.850, 0.650, 0.410)), srgb(vec3(0.780, 0.570, 0.345)), smoothstep(0.55, 0.60, n2.g));
	dc = mix(dc, srgb(vec3(0.925, 0.760, 0.530)), smoothstep(0.80, 0.83, n2.b));
	c = mix(c, dc, dirt);

	// cobbles
	float pave = smoothstep(0.42, 0.52, s.g);
	if (pave > 0.001) {
		vec2 q = p * vec2(0.95, 1.35);
		q.x += step(1.0, mod(q.y, 2.0)) * 0.5;
		vec2 f = fract(q) - 0.5;
		float tone = hash(floor(q));
		vec2 e = abs(f) - vec2(0.40, 0.36);
		float d = length(max(e, 0.0)) - 0.06;
		vec3 pc = mix(srgb(vec3(0.735, 0.705, 0.815)), srgb(vec3(0.845, 0.820, 0.895)), tone);
		pc = mix(pc, srgb(vec3(0.520, 0.480, 0.640)), smoothstep(-0.02, 0.03, d) * (1.0 - smoothstep(30.0, 60.0, length(VERTEX)) * 0.6));
		c = mix(c, pc, pave);
	}

	// cliffs
	float steep = 1.0 - wn.y;
	float rock = smoothstep(0.215, 0.255, steep + (n2.r - 0.5) * 0.10) * (1.0 - pave);
	float band = fract(h * 0.30 + n1.r * 1.6);
	vec3 rc = mix(srgb(vec3(0.640, 0.590, 0.720)), srgb(vec3(0.540, 0.490, 0.640)), smoothstep(0.46, 0.50, band) - smoothstep(0.94, 0.98, band));
	rc = mix(rc, srgb(vec3(0.420, 0.355, 0.470)), max(ash, smoothstep(12.0, 18.0, h) * step(length(p - vec2(-10.0, -112.0)), 70.0)));
	c = mix(c, rc, rock);

	// hot cracks near the crater
	float hot = smoothstep(26.0, 38.0, h) * step(length(p - vec2(-10.0, -112.0)), 40.0);
	if (hot > 0.0) {
		float vein = texture(noise_tex, p * 0.021 + vec2(h * 0.012, 0.0)).g + (n2.r - 0.5) * 0.12;
		float crack = smoothstep(0.050, 0.022, abs(vein - 0.5)) * smoothstep(0.30, 0.55, n1.b + hot * 0.4 - 0.2);
		c = mix(c, vec3(1.0, 0.28, 0.03), crack * hot);
		glow = crack * hot;
	}
	ALBEDO = c;
	EMISSION = c * glow * 1.6;
	ROUGHNESS = 1.0;
}
