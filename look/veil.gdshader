shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

// Everything between the room and your eye.
//
// The dark at the edges of the screen, coloured by the hour. Dust, which only
// shows where there is light to show it. And glass: when something hurts you
// the edges of the picture turn out to have been a window all along, and it is
// ruby, and it is cracked.
//
// The middle of the screen is never touched. That is where the fight is.

uniform vec3 haze = vec3(0.04, 0.05, 0.12);
uniform float fog = 0.0;                  // 0 a clear night .. 1 cannot see the walls
uniform float hurt = 0.0;
uniform float dark = 0.0;
uniform sampler2D light : filter_linear, repeat_disable;
uniform vec2 origin = vec2(0.0);
uniform float zoom = 2.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 17.31));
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
	vec2 px = SCREEN_UV / SCREEN_PIXEL_SIZE;
	vec2 world = floor((px - origin) / zoom);
	vec2 cell = floor(px / zoom);
	// 0 in the middle, 1 at the middle of each side, more in the corners
	vec2 c = (cell * zoom * SCREEN_PIXEL_SIZE - 0.5) * 2.0;
	float out_there = length(c * vec2(0.94, 0.90));
	float grain = bayer2(cell * 0.5) * 0.25 + bayer2(cell) - 0.47;

	// --- the dark
	float roll = vnoise(world * 0.012 + vec2(TIME * 0.05, TIME * 0.02)) * 0.6
		+ vnoise(world * 0.031 - vec2(TIME * 0.07, 0.0)) * 0.4;
	float edge = smoothstep(0.62, 1.42, out_there + (roll - 0.5) * 0.30);
	float shut = edge * (0.62 + 0.30 * fog) + fog * 0.34 * smoothstep(0.25, 1.0, out_there) * roll;
	shut = clamp(shut + dark * (0.18 + 0.60 * smoothstep(0.25, 1.05, out_there)), 0.0, 0.94);
	shut = floor(shut * 16.0 + 0.5 + grain * 0.9) / 16.0;
	vec3 col = haze * shut;
	float a = shut;

	// --- dust: one speck to a tile, drifting, seen only by what is lighting it
	vec2 at = world + vec2(TIME * 3.0, TIME * 1.7 + sin(TIME * 0.4) * 5.0);
	vec2 tile = floor(at / 23.0);
	vec2 speck = floor(hash2(tile) * 21.0) + vec2(1.0);
	vec2 local = floor(at - tile * 23.0);
	float here = step(max(abs(local.x - speck.x), abs(local.y - speck.y)), 0.5);
	vec3 l = texture(light, SCREEN_UV).rgb * 2.0;
	float shine = max(max(l.r, l.g), l.b);
	float blink = 0.5 + 0.5 * sin(TIME * (0.6 + hash(tile + 3.0) * 1.6) + hash(tile + 9.0) * 6.28);
	col += l * here * blink * smoothstep(0.55, 1.5, shine) * 0.32 * step(0.45, hash(tile + 5.0)) * (1.0 - a);

	// --- the glass
	if (hurt > 0.004) {
		vec2 g = vec2(c.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, c.y) * 3.4;
		vec2 base = floor(g);
		vec2 f = g - base;
		float d1 = 9.0;
		float d2 = 9.0;
		vec2 owner = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 o = vec2(float(x), float(y));
				vec2 p = o + 0.12 + 0.76 * hash2(base + o + 40.0) - f;
				float d = dot(p, p);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					owner = base + o;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
		float lead = sqrt(d2) - sqrt(d1);
		vec2 mid = (owner + 0.5) / 3.4;
		mid.x *= SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y;
		// Whole panes arrive and leave, the outermost first.
		float pane = length(mid * vec2(0.92, 0.88)) + (hash(owner + 2.0) - 0.5) * 0.22;
		float shown = smoothstep(1.16 - hurt * 0.42, 1.30 - hurt * 0.42, pane);
		float v = 0.55 + 0.75 * hash(owner + 7.0);
		vec3 ruby = mix(vec3(0.30, 0.01, 0.05), vec3(0.86, 0.06, 0.13), v * (0.45 + 0.55 * smoothstep(0.75, 1.5, out_there)));
		float cut = smoothstep(0.035, 0.060, lead);
		vec3 glass = mix(vec3(0.02, 0.01, 0.03), ruby, cut);
		float ga = shown * mix(0.92, 0.30 + 0.42 * smoothstep(0.7, 1.5, out_there), cut) * min(1.0, 0.35 + hurt);
		col = col * (1.0 - ga) + glass * ga;
		a = a + ga * (1.0 - a);
	}
	COLOR = vec4(col, a);
}
