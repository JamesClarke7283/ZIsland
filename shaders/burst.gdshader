// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_back, specular_disabled, shadows_disabled;
// Every blob of goo, splinter and spark is one instance that flies itself:
//   transform = where it started and how big, COLOR = paint (a = gravity)
//   INSTANCE_CUSTOM = velocity xyz, birth time
#include "res://shaders/cel.gdshaderinc"

uniform float now = 0.0;
uniform float life = 1.1;
uniform float drag = 0.6;
uniform float stretch = 0.05;       // smear along the direction of travel
uniform float spin = 0.0;
uniform float growth = 0.0;         // puffs swell instead of shrinking
uniform float glow = 0.0;
uniform sampler2D height_tex : repeat_disable, filter_linear;

varying flat vec3 paint;
varying float up;

void vertex() {
	float age = now - INSTANCE_CUSTOM.a;
	paint = COLOR.rgb;
	if (age < 0.0 || age > life) {
		VERTEX = vec3(0.0);
	} else {
		mat4 m = MODEL_MATRIX;
		vec3 o = m[3].xyz;
		float size = length(m[0].xyz);
		vec3 v0 = INSTANCE_CUSTOM.rgb;
		float k = (1.0 - exp(-drag * age)) / max(drag, 0.001);
		vec3 p = o + v0 * k - vec3(0.0, 0.5 * COLOR.a * age * age, 0.0);
		vec3 v = v0 * exp(-drag * age) - vec3(0.0, COLOR.a * age, 0.0);
		float t = age / life;
		float s = size * mix(1.0 - smoothstep(0.55, 1.0, t), (0.35 + growth * sqrt(t)) * (1.0 - smoothstep(0.45, 1.0, t)), step(0.001, growth));
		if (COLOR.a > 0.5) {
			float h = textureLod(height_tex, (p.xz + 257.0) / 514.0, 0.0).r + size * 0.4;
			if (p.y < h && o.y > h - 1.0) { p.y = h; v = vec3(0.0); s *= 0.85; }
		}
		vec3 q = VERTEX;
		vec3 n = NORMAL;
		if (spin > 0.0) {
			float a = age * spin + INSTANCE_CUSTOM.a * 37.0 + float(INSTANCE_ID);
			float ca = cos(a), sa = sin(a);
			mat3 r = mat3(vec3(ca, sa, 0.0), vec3(-sa * 0.8, ca * 0.8, 0.6), vec3(sa * 0.6, -ca * 0.6, 0.8));
			q = r * q; n = r * n;
		} else if (stretch > 0.0) {
			float sp = length(v);
			if (sp > 0.2) {
				vec3 d = v / sp;
				q += d * dot(q, d) * sp * stretch;
			}
		}
		VERTEX = (inverse(m) * vec4(p + q * s, 1.0)).xyz;
		NORMAL = normalize((transpose(m) * vec4(n, 0.0)).xyz);
	}
	up = NORMAL.y;
}

void fragment() {
	ALBEDO = paint;
	EMISSION = paint * glow;
	ROUGHNESS = 1.0;
}
