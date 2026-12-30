// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
// Leaves right in front of the lens melt away in a dither pattern, so a tree never blocks the view.
const float melt_near = 1.5;     // gone completely
const float melt_far = 3.1;      // solid again

bool melts(vec3 view_pos, vec2 pixel) {
	float d = length(view_pos);
	if (d > melt_far) return false;
	uint x = uint(pixel.x) & 3u;
	uint y = uint(pixel.y) & 3u;
	uint z = x ^ y;
	uint b = ((z & 1u) << 3u) | ((y & 1u) << 2u) | (z & 2u) | ((y & 2u) >> 1u);
	return (float(b) + 0.5) / 16.0 > smoothstep(melt_near, melt_far, d);
}
