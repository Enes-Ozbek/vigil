shader_type canvas_item;
render_mode unshaded;

// A tall pointed window with somebody standing in it.
//
// The people in this game are nearly black, so the glass behind them is what
// makes them visible: a pale almond of light at the middle, the colour of
// whatever they carry, darkening to the leads at the edge. `glow` is how much
// sky there is behind it.

uniform vec2 size = vec2(380.0, 640.0);   // in pixels, so the leads stay one width
uniform vec3 deep : source_color = vec3(0.20, 0.05, 0.04);
uniform vec3 mid : source_color = vec3(0.85, 0.35, 0.10);
uniform vec3 pale : source_color = vec3(1.00, 0.86, 0.55);
uniform float glow = 0.3;                 // 0 a dead window .. 1 the sun in it
uniform float texel = 2.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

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

// How far inside the arch, in pixels. Two circles make the point.
float arch(vec2 p, float w, float top, float bottom) {
	float side = w - abs(p.x);
	float r = w * 2.0;
	float spring = top + r * 0.8660;
	float lobe = r - length(vec2(abs(p.x) + w, p.y - spring));
	float d = p.y < spring ? lobe : side;
	return min(d, bottom - p.y);
}

void fragment() {
	vec2 px = (floor(UV * size / texel) + 0.5) * texel;
	vec2 p = px - vec2(size.x * 0.5, 0.0);
	float d = arch(p, size.x * 0.5, 0.0, size.y);
	if (d < 0.0) {
		discard;
	}
	vec3 stone = mix(vec3(0.115, 0.115, 0.155), vec3(0.20, 0.20, 0.26), vnoise(px * 0.05));
	vec3 lead = vec3(0.045, 0.043, 0.062);
	vec3 col = stone * (0.6 + 0.8 * smoothstep(0.0, 9.0, d) - 0.7 * smoothstep(9.0, 13.0, d));
	col = mix(col, vec3(0.42, 0.43, 0.54), smoothstep(3.0, 1.0, d) * 0.5);

	float in_glass = d - 15.0;
	if (in_glass > 0.0) {
		// a border of small panes, then a field of diamonds
		float border = 30.0;
		float edge = in_glass;
		vec2 id;
		float shade;
		vec3 hue;
		if (in_glass < border) {
			float along = p.y + abs(p.x) * 0.55;
			float n = floor(along / 44.0);
			id = vec2(n, sign(p.x) * 3.0);
			edge = min(edge, border - in_glass);
			edge = min(edge, abs(fract(along / 44.0) - 0.5) < 0.5 ? (0.5 - abs(fract(along / 44.0) - 0.5)) * 44.0 : 99.0);
			hue = mod(n, 3.0) < 1.0 ? mix(mid, pale, 0.25) : mix(deep, mid, 0.35);
			shade = 0.55 + 0.45 * hash(id);
		} else {
			vec2 q = vec2(p.x + p.y * 0.62, p.x - p.y * 0.62) / 62.0;
			id = floor(q);
			vec2 f = abs(fract(q) - 0.5);
			edge = min(edge - border, (0.5 - max(f.x, f.y)) * 62.0 * 0.86);
			// the almond of light somebody stands in front of
			vec2 m = (p - vec2(0.0, size.y * 0.50)) / vec2(size.x * 0.33, size.y * 0.36);
			float halo = clamp(1.12 - length(m), 0.0, 1.0);
			hue = mix(deep, mid, clamp(halo * 1.7, 0.0, 1.0));
			hue = mix(hue, pale, smoothstep(0.42, 0.95, halo) * 0.85);
			shade = 0.72 + 0.42 * hash(id + 7.0);
		}
		float grain = 0.82 + 0.36 * vnoise(px * vec2(0.09, 0.025) + id * 9.0);
		float heart = smoothstep(0.0, 9.0, edge);
		vec3 lit = hue * shade * grain * mix(0.72, 1.12, heart);
		float breathe = 0.97 + 0.03 * sin(TIME * 1.3 + size.x);
		vec3 glass = lit * mix(0.20, 1.0, glow * breathe) + vec3(0.020, 0.022, 0.040);
		// Unlit glass loses its colour as well as its light.
		float g = dot(glass, vec3(0.3, 0.55, 0.15));
		glass = mix(vec3(g) * vec3(0.92, 0.96, 1.15), glass, 0.35 + 0.65 * glow);
		col = mix(lead, glass, smoothstep(1.2, 2.6, edge));
	}
	COLOR = vec4(col * tint.rgb, tint.a);
}
