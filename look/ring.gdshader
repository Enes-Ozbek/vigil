shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

// Circles on the floor. Drawn from arithmetic, because these are the ones that
// have to be HONEST: the outside edge of the ring is the true edge of the thing
// it describes, to the pixel, at whatever size it happens to be.
//
// The four numbers in the vertex colour:
//   r  ramp, plus the kind: +0.0 a shock  +0.25 a warning  +0.5 a rose
//   g  how thick, as a fraction of the radius
//   b  shock: how far gone.  warning: how nearly here.  rose: how much is drawn
//   a  how solid

uniform sampler2D ramps : filter_nearest, repeat_disable;
uniform vec2 origin = vec2(0.0);
uniform float zoom = 2.0;

const float ROWS = 16.0;

varying vec4 mark;

void vertex() {
	mark = COLOR;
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

vec3 ramp(float row, float heat) {
	heat = clamp(floor(heat * 7.0 + 0.5) / 7.0, 0.0, 1.0);
	return texture(ramps, vec2((heat * 63.0 + 0.5) / 64.0, (row + 0.5) / ROWS)).rgb;
}

void fragment() {
	vec2 w = (SCREEN_UV / SCREEN_PIXEL_SIZE - origin) / zoom;
	vec2 to_mid = (floor(w) + 0.5 - w) * zoom;
	vec2 p = (UV + dFdx(UV) * to_mid.x + dFdy(UV) * to_mid.y) * 2.0 - 1.0;
	float unit = length(dFdx(UV)) * 2.0 * zoom;       // one world unit, in radii
	float r = length(p);
	float a = atan(p.y, p.x);

	float row = floor(mark.r + 0.01);
	float kind = mark.r - row;
	float thick = max(mark.g, unit);
	vec3 col = vec3(0.0);
	float cover = 0.0;

	if (kind < 0.12) {
		// A shock: sharp in front, ragged behind, coming apart as it slows.
		float back = (1.0 - r) / thick;
		float n = vnoise(vec2(a * 5.0, r * 3.0)) * 0.6 + vnoise(vec2(a * 17.0 + 3.0, 1.0)) * 0.4;
		float lit = step(0.0, back) * step(back, 0.25 + 0.75 * n);
		cover = lit * step(mark.b, 0.12 + 0.88 * n);
		col = ramp(row, 1.0 - 0.8 * back);
	} else if (kind < 0.37) {
		// A warning. The outline is where it will hit; the dark rising to meet
		// it is how long you have.
		float soon = clamp(mark.b, 0.0, 1.0);
		float line = step(1.0 - thick, r) * step(r, 1.0);
		float level = soon * (1.0 - thick);
		float filled = step(r, level);
		float brink = step(abs(r - level), unit * 1.1) * step(0.02, soon);
		float spoke = abs(fract(a / TAU * 15.0 + 0.5) - 0.5) * TAU / 15.0 * r;
		float lead = step(spoke, unit * 0.8) * step(r, 1.0 - thick) * step(0.25, r);
		float last = smoothstep(0.80, 1.0, soon);
		cover = max(max(line, brink * 0.85), max(filled * (0.20 + 0.16 * last), lead * 0.30));
		cover = max(cover, step(r, 1.0) * 0.10);
		col = ramp(row, line > 0.5 ? 0.18 - 0.18 * last : (brink > 0.5 ? 0.0 : (lead > 0.5 ? 0.35 : 0.55)));
	} else {
		// A rose, inked on the floor one petal at a time.
		const float SEG = TAU / 15.0;
		float t = atan(p.x, -p.y);
		float k = floor(t / SEG + 0.5);
		float la = t - k * SEG;
		vec2 q = r * vec2(sin(la), cos(la));
		float head = length(q - vec2(0.0, 0.770)) - 0.150;
		float stem = max(abs(q.x) - q.y * tan(SEG * 0.5) + 0.006, max(0.40 - q.y, q.y - 0.770));
		float petal = abs(min(head, stem));
		float line = min(petal, min(abs(r - 0.985), min(abs(r - 0.36), abs(length(q - vec2(0.0, 0.775)) - 0.06))));
		float drawn = step(fract(t / TAU + 1.0), mark.b);
		cover = step(line, max(thick * 0.5, unit * 0.62)) * step(r, 1.0) * drawn;
		float tip = 1.0 - smoothstep(0.0, 0.10, mark.b - fract(t / TAU + 1.0));
		col = ramp(row, mix(0.62, 1.0, tip));
		if (row > 5.5 && row < 7.5) {
			col = ramp(row, mix(0.22, 0.0, tip));
		}
	}
	cover *= mark.a;
	COLOR = vec4(col * cover, cover);
}
