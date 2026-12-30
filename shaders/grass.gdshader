// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode cull_disabled, specular_disabled;
// One patch of tufts that wraps around the camera forever. INSTANCE_CUSTOM = tile x, tile z, spin, size.

#include "res://shaders/cel.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"

global uniform vec4 pusher;
uniform sampler2D height_tex : repeat_disable, filter_linear;
uniform sampler2D grass_tex : repeat_disable, filter_linear;
uniform sampler2D plot_tex : repeat_disable, filter_nearest;     // cells covered by the player's floors
const vec4 HOME = vec4(-24.0, 66.0, 24.0, 111.0);                 // the clearing, where the lawn is mown
uniform vec3 centre;
uniform float tile = 44.0;

varying flat vec3 base;
varying float tip;

void vertex() {
	vec2 t = INSTANCE_CUSTOM.xy * tile;
	vec2 p = t + floor((centre.xz - t) / tile + 0.5) * tile;
	vec2 uv = p / 512.0 + 0.5;
	float grow = textureLod(grass_tex, uv, 0.0).r;
	grow *= 1.0 - textureLod(plot_tex, (p + 192.0) / 384.0, 0.0).r;
	if (p.x > HOME.x && p.y > HOME.y && p.x < HOME.z && p.y < HOME.w)
		grow *= 0.75;
	float d = length(p - centre.xz) / (tile * 0.5);
	float size = INSTANCE_CUSTOM.w * step(fract(INSTANCE_CUSTOM.z * 7.31), grow * 1.15) * smoothstep(1.0, 0.72, d) * mix(0.7, 1.0, grow);
	if (size < 0.02) {
		VERTEX = vec3(0.0, -500.0, 0.0);
	} else {
		vec2 e = vec2(1.0 / 256.0, 0.0);
		float h = textureLod(height_tex, (p + 257.0) / 514.0, 0.0).r;
		float hx = textureLod(height_tex, (p + vec2(2.0, 0.0) + 257.0) / 514.0, 0.0).r;
		float hz = textureLod(height_tex, (p + vec2(0.0, 2.0) + 257.0) / 514.0, 0.0).r;
		float a = INSTANCE_CUSTOM.z * 6.2832;
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec3 v = VERTEX * size;
		v.xz = r * v.xz;
		float y = VERTEX.y;
		float wind = sin(TIME * 1.7 + p.x * 0.35 + p.y * 0.22) * 0.5 + sin(TIME * 3.1 + p.x * 0.9) * 0.2 + 0.25;
		v.xz += vec2(wind, wind * 0.5) * y * y * size * 0.55;
		vec2 away = p - pusher.xz;
		float l = max(length(away), 0.05);
		float k = clamp(1.0 - l / pusher.w, 0.0, 1.0) * step(abs(h - pusher.y), 1.0);
		v.xz += away / l * k * y * size * 0.9;
		v.y *= 1.0 - k * 0.55;
		VERTEX = vec3(p.x, h - 0.02, p.y) + v;
		NORMAL = normalize(vec3(h - hx, 2.0, h - hz));
		vec3 n1 = textureLod(noise_tex, p * 0.0125, 0.0).rgb;
		vec3 n2 = textureLod(noise_tex, p * 0.047 + 0.3, 1.0).rgb;
		base = grass_colour(p, h, n1, n2);
	}
	tip = VERTEX.y > -400.0 ? UV.y : 0.0;
}

void fragment() {
	ALBEDO = base * mix(0.80, 1.28, tip) + vec3(0.05, 0.045, 0.0) * tip * tip;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 1.0;
}
