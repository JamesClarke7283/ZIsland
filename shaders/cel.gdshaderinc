// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Shared cartoon lighting: two crisp light bands, cool ambient shadows and an inked rim.
// Shadow colour comes from the Environment's ambient light, so day and night re-tint everything.

uniform float rim_amount : hint_range(0.0, 1.0) = 0.35;
uniform float gloss : hint_range(0.0, 1.0) = 0.0;

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float shadow = smoothstep(0.3, 0.7, ATTENUATION);
		float band = 0.70 * smoothstep(0.0, 0.07, ndl) + 0.30 * smoothstep(0.42, 0.50, ndl);
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = smoothstep(0.66, 0.72, edge) * smoothstep(-0.1, 0.25, ndl) * rim_amount;
		DIFFUSE_LIGHT += (band + rim) * shadow * LIGHT_COLOR / PI;
		if (gloss > 0.0) {
			float s = dot(NORMAL, normalize(VIEW + LIGHT));
			SPECULAR_LIGHT += smoothstep(0.955, 0.97, s) * gloss * shadow * LIGHT_COLOR / PI;
		}
	} else {
		// Lamps and muzzle flashes fall off in soft posterised rings.
		float a = ATTENUATION * smoothstep(-0.35, 0.35, ndl);
		float b = 0.45 * smoothstep(0.02, 0.09, a) + 0.55 * smoothstep(0.22, 0.34, a);
		DIFFUSE_LIGHT += mix(a, b, 0.7) * LIGHT_COLOR / PI;
	}
}
