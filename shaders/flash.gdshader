// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
// Comic starburst for muzzles and booms. INSTANCE_CUSTOM = birth, life, seed, kind (0 star, 1 ring)
#include "res://shaders/billboard.gdshaderinc"
uniform float now = 0.0;
varying flat vec4 info;
varying flat vec3 tint;
varying float t;
void vertex() {
	info = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
	t = (now - info.r) / info.g;
	float s = info.a > 0.5 ? mix(0.15, 1.0, sqrt(clamp(t, 0.0, 1.0))) : mix(0.75, 1.0, clamp(t * 3.0, 0.0, 1.0));
	if (t < 0.0 || t > 1.0) s = 0.0;
	VERTEX *= s;
	MODELVIEW_MATRIX = card_facing(VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + info.b * 6.28;
	float k;
	if (info.a > 0.5) {
		k = smoothstep(1.0, 0.95, r) * smoothstep(0.72 + t * 0.22, 0.80 + t * 0.18, r);
	} else {
		float star = 0.34 + 0.62 * pow(abs(fract(a / 6.2832 * 7.0 + info.b) * 2.0 - 1.0), 1.6) * (0.75 + 0.25 * sin(a * 3.0 + info.b * 9.0));
		k = step(r, star * (1.0 - t * 0.5));
	}
	float core = info.a > 0.5 ? 0.0 : step(r, 0.30 * (1.0 - t * 0.4));
	ALBEDO = mix(tint, vec3(1.0, 1.0, 0.85), core) * 1.5;
	ALPHA = k * (1.0 - t * (info.a > 0.5 ? 1.0 : 0.6));
}
