// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Turns a quad into an upright or fully camera-facing card. Works for single meshes and MultiMesh.
mat4 card_upright(mat4 view, mat4 model, vec3 cam) {
	vec3 o = model[3].xyz;
	float s = length(model[1].xyz);
	vec3 f = cam - o;
	f.y = 0.0;
	f = normalize(f + vec3(0.0001, 0.0, 0.0));
	vec3 r = vec3(f.z, 0.0, -f.x);
	return view * mat4(vec4(r * s, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(f * s, 0.0), vec4(o, 1.0));
}

mat4 card_facing(mat4 view, mat4 inv_view, mat4 model) {
	vec3 o = model[3].xyz;
	float s = length(model[1].xyz);
	return view * mat4(vec4(inv_view[0].xyz * s, 0.0), vec4(inv_view[1].xyz * s, 0.0), vec4(inv_view[2].xyz * s, 0.0), vec4(o, 1.0));
}
