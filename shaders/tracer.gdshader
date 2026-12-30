// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
// Bullet streaks and lightning: quads stretched between two points, always facing the camera.
// INSTANCE_CUSTOM = birth, life, width, zigzag. The transform's z axis spans the shot.
uniform float now = 0.0;
varying flat vec4 tint;
varying float t;
varying float zig;
void vertex() {
	float age = (now - INSTANCE_CUSTOM.r) / INSTANCE_CUSTOM.g;
	t = age;
	zig = INSTANCE_CUSTOM.a;
	tint = COLOR;
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 b = a + MODEL_MATRIX[2].xyz;
	float along = UV.y;
	if (zig < 0.5) {
		// streak races from muzzle to target
		float head = clamp(age * 1.6, 0.0, 1.0);
		float tail = clamp(age * 1.6 - 0.6, 0.0, 1.0);
		along = mix(tail, head, UV.y);
	}
	vec3 p = mix(a, b, along);
	vec3 d = normalize(b - a);
	vec3 side = normalize(cross(d, normalize(CAMERA_POSITION_WORLD - p)));
	float w = INSTANCE_CUSTOM.b * (1.0 - age * 0.6);
	if (zig > 0.5) {
		vec3 up = cross(side, d);
		float k = floor(TIME * 30.0) + along * 57.0;
		p += (side * (fract(sin(k * 12.9) * 4375.5) - 0.5) + up * (fract(sin(k * 78.2) * 4375.5) - 0.5)) * zig * 0.35 * sin(along * 3.1416);
	}
	p += side * (UV.x - 0.5) * w;
	if (age < 0.0 || age > 1.0) p = vec3(0.0, -900.0, 0.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float core = smoothstep(0.45, 0.25, x);
	ALBEDO = mix(tint.rgb, vec3(1.0), core * 0.8) * 1.4;
	ALPHA = smoothstep(1.0, 0.5, x) * (zig > 0.5 ? 1.0 - t : mix(0.15, 1.0, UV.y)) * tint.a;
}
