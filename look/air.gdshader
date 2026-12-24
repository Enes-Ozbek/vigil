shader_type canvas_item;
render_mode blend_add, unshaded;

// Light standing in the air of the nave, between the window and you.
//
// The moon is a long way behind the glass, so every beam in the picture runs
// straight away from one spot. Walking back from here toward that spot and
// adding up the glass we pass through gives a beam for every lit pane, and none
// for the dark ones.

#include "res://look/window_light.gdshaderinc"

uniform vec2 size = vec2(1920.0, 1080.0);
uniform float texel = 2.0;
uniform vec2 rose_at = vec2(1270.0, 400.0);
uniform float rose_r = 350.0;
uniform float power = 1.0;

const vec2 MOON = vec2(0.0, -0.42);           // where it is, behind the glass
const int STEPS = 14;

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

void fragment() {
	vec2 cell = floor(UV * size / texel);
	vec2 u = ((cell + 0.5) * texel - rose_at) / rose_r;
	float d = bayer2(cell * 0.5) * 0.25 + bayer2(cell);
	vec3 sum = vec3(0.0);
	float weight = 1.0;
	for (int i = 0; i < STEPS; i++) {
		float t = (float(i) + d) / float(STEPS);
		sum += window_light(mix(u, MOON, t * 0.92), 0.10) * weight;
		weight *= 0.90;
	}
	sum /= float(STEPS);
	// Dust, which is the only reason a beam can be seen at all.
	float dust = 0.52 + 0.80 * vnoise(u * vec2(3.2, 2.2) + vec2(TIME * 0.022, -TIME * 0.045))
		* (0.6 + 0.4 * vnoise(u * 9.0 - TIME * 0.03));
	float falls = 0.30 + 0.70 * smoothstep(-1.1, 0.9, u.y);
	// In front of the glass itself this would only fog the colours.
	falls *= 0.30 + 0.70 * smoothstep(0.80, 1.06, length(u));
	COLOR = vec4(sum * dust * falls * power, 1.0);
}
