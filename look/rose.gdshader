shader_type canvas_item;
render_mode unshaded;

// THE ROSE. A window of fifteen petals, one for every vigil of the night.
//
// The same drawing is set into the chapel floor, hangs over the arena as the
// vigil clock, and fills the menu, so it is drawn here from arithmetic rather
// than from a picture: it is as sharp at two hundred pixels as at nine hundred.
//
// Everything is in "rose units": 0 is the middle, 1 is the outer lead.

uniform vec3 pane[15];                  // what colour each petal is
uniform float lit[15];                  // 0 dark .. 1 burning, >1 for a flash
uniform int current = -1;               // the petal being filled right now
uniform float fill = 0.0;               // ...and how far up it the light has got
uniform float energy = 1.0;             // how bright lit glass is
uniform float unlit = 0.12;             // how much an unlit pane still shows
uniform float opacity = 1.0;

uniform float eye = 1.0;                // 1 draws the eye, 0 leaves a dark disc
uniform float hub_at = 0.222;           // how big the middle is
uniform float eye_open = 1.0;
uniform vec2 eye_look = vec2(0.0);
uniform vec3 iris : source_color = vec3(0.55, 0.25, 0.85);

// Set into the floor: lit by the room, and drawn on the floor's own pixels.
uniform float in_floor = 0.0;
uniform float texels = 0.0;
uniform sampler2D light : filter_linear, repeat_disable;

const float SEG = TAU / 15.0;
const vec3 LEAD = vec3(0.085, 0.085, 0.120);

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

float bayer2(vec2 p) {
	p = floor(p);
	return fract(p.x * 0.5 + p.y * p.y * 0.75);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 grid = floor(UV * max(texels, 1.0));
	if (texels > 0.0) {
		p = (grid + 0.5) / texels * 2.0 - 1.0;
	}
	float r = length(p);
	float aa = texels > 0.0 ? 1.1 / texels : max(fwidth(r), 0.0005);

	// which petal, and where in it: q.y runs out from the middle, q.x across
	float a = atan(p.x, -p.y);
	float k = floor(a / SEG + 0.5);
	float la = a - k * SEG;
	int id = int(mod(k + 15.0, 15.0));
	vec2 q = r * vec2(sin(la), cos(la));
	float half_w = q.y * tan(SEG * 0.5);

	vec3 hue = pane[id];
	float on = lit[id];

	// --- the petal: a wedge with a round head
	const float W = 0.016;               // half the width of a lead
	float head = length(q - vec2(0.0, 0.770)) - 0.146;
	float stem = max((abs(q.x) - half_w) * 0.978 + W, max(0.385 - q.y, q.y - 0.770));
	float petal = min(head, stem);

	// the leads inside it
	float oculus = length(q - vec2(0.0, 0.782)) - 0.060;
	float leads = abs(oculus);
	leads = min(leads, abs(q.y - 0.640 - abs(q.x) * 0.45));
	leads = min(leads, max(abs(q.x), 0.0) + step(0.640, q.y) * 9.0);
	leads = min(leads, max(abs(q.x), q.y < 0.84 ? 9.0 : 0.0));
	float piece = oculus < 0.0 ? 0.0 : (q.y > 0.640 + abs(q.x) * 0.45 ? 1.0 : 3.0) + step(0.0, q.x);

	// --- the gaps between the heads, the ring of beads, the rims
	float bead = length(q - vec2(0.0, 0.300)) - 0.041;
	bool in_petal = petal < 0.0;
	bool in_bead = bead < 0.0;
	bool in_gap = !in_petal && q.y > 0.80 && r < 0.965;

	float edge = 1.0;                    // distance to the nearest lead
	vec3 glass = vec3(0.0);
	float glow = 0.0;
	float grain = 0.80 + 0.40 * vnoise(p * vec2(26.0, 9.0) + float(id) * 7.0);
	if (in_petal) {
		edge = min(-petal, leads - W * 0.55);
		float vary = hash(vec2(float(id), piece + 1.0));
		glass = hue * (0.80 + 0.40 * vary) * grain;
		if (piece == 0.0) {
			glass = mix(glass, vec3(1.0, 0.95, 0.82), 0.42);
		}
		glow = on;
		if (id == current) {
			// The vigil you are in: the light climbs the petal as time passes.
			float level = mix(0.385, 0.925, fill);
			float here = smoothstep(level + 0.006, level - 0.014, q.y);
			float brink = exp(-abs(q.y - level) * 38.0) * step(0.002, fill);
			glow = max(glow, here * (0.78 + 0.10 * sin(TIME * 2.2 + q.y * 20.0)) + brink * 0.7);
		}
	} else if (in_bead) {
		edge = -bead;
		glass = mix(hue, vec3(1.0, 0.86, 0.56), 0.55) * grain;
		glow = on * 0.95;
	} else if (in_gap) {
		edge = min(petal, 0.965 - r);
		// lit a little by its neighbours, the way a pane next to a bright one is
		int nb = int(mod(k + sign(la) + 15.0, 15.0));
		glass = mix(hue, pane[nb], 0.5) * 0.55 * grain;
		glow = (on + lit[nb]) * 0.32;
	}
	float in_glass = smoothstep(0.0, aa * 1.4, edge - (in_petal || in_bead || in_gap ? 0.0 : 9.0));

	vec3 room = in_floor > 0.5 ? texture(light, SCREEN_UV).rgb * 2.0 : vec3(1.0);

	// Lit glass is brightest in the middle of its pane and hottest there too.
	float heart = smoothstep(0.0, 0.055, edge);
	vec3 burning = mix(glass * 0.72, mix(glass, vec3(1.0, 0.96, 0.88), 0.30) * 1.18, heart);
	// Glass with nothing behind it is not black, it is a dull dark mirror. On the
	// floor that matters: near-black things have to walk across it and be seen.
	vec3 dull = mix(vec3(0.31, 0.33, 0.41), glass, 0.24) * grain;
	vec3 col = dull * unlit * room * (1.0 - min(glow, 1.0) * 0.6) + burning * glow * energy;

	// Lead: a dull bar with a worn highlight along the top of it.
	vec3 lead = LEAD * room * (0.9 + 0.5 * vnoise(p * 60.0));
	lead += vec3(0.10, 0.10, 0.13) * room * smoothstep(aa * 2.5, 0.0, abs(edge + aa)) * step(edge, aa);
	col = mix(lead, col, in_glass);

	// --- the middle
	float hub = r - hub_at;
	if (hub < 0.0) {
		vec2 e = p / hub_at;
		float d_eye = -1.0;
		float open = clamp(eye_open, 0.0, 1.0) * eye;
		float h = 0.60 * (1.0 - e.x * e.x);
		float upper = e.y + h * open;
		float lower = h * open * 0.86 - e.y;
		d_eye = min(upper, lower);

		// the skin of it: a ring of dark panes, leaded like everything else
		float ea = atan(e.y, e.x);
		float w = ea / TAU * 14.0;
		float spoke = abs(fract(w) - 0.5) * TAU / 14.0 * length(e);
		vec3 skin = mix(vec3(0.075, 0.070, 0.135), iris * 0.30, hash(vec2(floor(w), 3.0)) * 0.7);
		col = skin * (in_floor > 0.5 ? room * 0.9 : vec3(0.8)) * grain;
		float lines = min(TAU / 28.0 * length(e) - spoke + 0.0, 1.0 - length(e));
		col = mix(LEAD * room, col, smoothstep(0.02, 0.02 + aa * 7.0, lines - 0.012));
		if (eye < 0.5) {
			col = vec3(0.030, 0.030, 0.052);
		} else {
			float rim = smoothstep(0.075, 0.075 - aa * 7.0, abs(d_eye));
			if (d_eye > 0.0 && open > 0.02) {
				vec2 g = e - eye_look * vec2(0.26, 0.15);
				float gr = length(g);
				float ga = atan(g.y, g.x);
				vec3 white = vec3(0.145, 0.115, 0.190) * (1.0 - 0.45 * smoothstep(0.2, 1.0, abs(e.x)));
				float fibre = vnoise(vec2(ga * 7.0, gr * 5.0)) * 0.55 + 0.45 * vnoise(vec2(ga * 19.0, 2.0));
				vec3 ir = iris * mix(1.45, 0.42, smoothstep(0.10, 0.40, gr)) * (0.55 + 0.85 * fibre);
				float slit = length(g * vec2(3.3, 1.0));
				col = mix(white, ir, smoothstep(0.41, 0.41 - aa * 7.0, gr));
				col = mix(col, vec3(0.012, 0.008, 0.020), smoothstep(0.36, 0.36 - aa * 9.0, slit));
				col += vec3(0.75, 0.72, 0.85) * smoothstep(0.065, 0.065 - aa * 6.0, length(g - vec2(-0.13, -0.15)));
				col *= smoothstep(-0.02, 0.26, upper) * 0.75 + 0.25;       // shaded by the lid
				col *= energy;
			}
			col = mix(col, LEAD * room * 0.8, rim);
		}
		col = mix(LEAD * room * 1.3, col, smoothstep(0.0, aa * 1.5, -hub - 0.010));
	}

	if (in_floor > 0.5) {
		float v = max(max(col.r, col.g), col.b);
		float b = bayer2(grid * 0.5) * 0.25 + bayer2(grid) - 0.47;
		float n = max(floor(v * 30.0 + 0.5 + b * 0.9), 0.35) / 30.0;
		col *= n / max(v, 0.001);
	}
	COLOR = vec4(col * tint.rgb, smoothstep(0.985 + aa, 0.985 - aa, r) * opacity * tint.a);
}
