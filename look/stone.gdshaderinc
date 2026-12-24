// What a dressed stone wall is made of. Shared by everything that is one.

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float bayer2(vec2 p) {
	p = floor(p);
	return fract(p.x * 0.5 + p.y * p.y * 0.75);
}

// Dressed stone. x is how light this block is, y is 1 in the joints.
vec2 ashlar(vec2 q, float high, float wide) {
	float row = floor(q.y / high);
	float w = wide * (0.8 + 0.5 * hash(vec2(row, 3.0)));
	float x = q.x + hash(vec2(row, 9.0)) * wide;
	float col = floor(x / w);
	vec2 e = vec2(min(fract(x / w), 1.0 - fract(x / w)) * w, min(fract(q.y / high), 1.0 - fract(q.y / high)) * high);
	float joint = smoothstep(3.6, 1.4, min(e.x, e.y));
	float top = smoothstep(9.0, 2.0, fract(q.y / high) * high) * (1.0 - joint);
	return vec2(0.72 + 0.50 * hash(vec2(col, row)) + 0.20 * top, joint);
}

// Settle a colour onto thirty values with a dither, the way the painted floor
// is, so a wall worked out by arithmetic belongs to the same picture.
vec3 settle(vec3 col, vec2 cell) {
	float v = max(max(col.r, col.g), col.b);
	float d = bayer2(cell * 0.5) * 0.25 + bayer2(cell) - 0.47;
	return col * max(floor(v * 30.0 + 0.5 + d * 0.9), 0.35) / 30.0 / max(v, 0.001);
}
