// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
global uniform vec4 pusher;      // xyz = local player's feet, w = radius
uniform float sway = 0.012;      // how far the top of the plant moves, relative to its height
uniform float flutter = 0.012;   // leaf shimmer in metres
uniform float push = 0.0;        // 1 = bends away from the player

uniform sampler2D plot_tex : repeat_disable, filter_nearest, hint_default_black;      // squares covered by the player's floors

// 0 for plants that stand under a floor
float room_to_grow(mat4 model) {
	return 1.0 - step(0.5, textureLod(plot_tex, (model[3].xz + 192.0) / 384.0, 0.0).r);
}

vec3 wind_offset(vec3 v, vec3 n, mat4 model, float region, float t) {
	vec3 o = model[3].xyz;
	float phase = o.x * 0.23 + o.z * 0.19;
	float h = max(v.y, 0.0);
	float gust = sin(t * 1.25 + phase) * 0.6 + sin(t * 2.63 + phase * 1.9) * 0.28 + 0.25;
	vec3 w = vec3(gust, 0.0, gust * 0.55) * sway * h * h / (1.0 + h * 0.18);
	if (region > 3.5 && region < 4.5)
		w += n * sin(t * 3.1 + v.x * 3.7 + v.y * 2.9 + v.z * 3.3 + phase) * flutter;
	if (push > 0.0) {
		vec2 d = o.xz - pusher.xz;
		float l = max(length(d), 0.05);
		float k = clamp(1.0 - l / pusher.w, 0.0, 1.0) * step(abs(o.y - pusher.y), 1.5);
		w.xz += d / l * k * h * 0.9 * push;
		w.y -= k * h * 0.45 * push;
	}
	// world-space wind back into model space
	return (vec4(w, 0.0) * model).xyz / dot(model[1].xyz, model[1].xyz);
}
