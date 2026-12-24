shader_type canvas_item;
render_mode unshaded;

// THE NAVE. The same chapel, seen from the door instead of from the roof.
//
// It is all arithmetic about one point: everything in the picture runs away to
// the middle of the rose, so the window is the only place there is to look.
//
//   the end wall     what the rose is set into
//   four arches      one behind another, each a bigger copy of the last. The
//                    near ones are nearly black and only their edges are lit
//   the floor        flagstones, and the rose again, laid out along them in
//                    light. It is worked out by following each spot of floor
//                    back up the beam to the piece of glass it came through, so
//                    a pane that lights up in the window lights up on the floor
//
// `light` is the menu's own LightField, for the candles.

#include "res://look/window_light.gdshaderinc"
#include "res://look/stone.gdshaderinc"

uniform vec2 size = vec2(1920.0, 1080.0);
uniform float texel = 2.0;
uniform vec2 rose_at = vec2(1270.0, 400.0);
uniform float rose_r = 350.0;
uniform float floor_h = 398.0;               // from the rose's middle down to the floor
uniform vec3 night = vec3(0.10, 0.12, 0.24); // the dark's own colour
uniform float flood = 1.0;                   // how hard the light comes in
uniform sampler2D light : filter_linear, repeat_disable;

const float DEPTH = 1400.0;                  // from the eye to the end wall
const float DROP = 1.16;                     // how steeply the beam comes down
const float SPRING = 96.0;                   // where the arches start to curve

// How far inside a pointed opening `w` wide each side of the middle.
float opening(vec2 q, float w) {
	if (q.y > SPRING) {
		return w - abs(q.x);
	}
	return 2.0 * w - length(vec2(abs(q.x) + w, q.y - SPRING));
}

void fragment() {
	vec2 cell = floor(UV * size / texel);
	vec2 px = (cell + 0.5) * texel;
	vec2 p = px - rose_at;
	vec2 u = p / rose_r;
	float r = length(u);
	vec3 lamp = texture(light, px / size).rgb * 2.0;

	// What the glass gives off sideways, onto whatever it is set in.
	vec2 dir = u / max(r, 0.001);
	vec3 spill = window_light(dir * 0.72, 1.0) * flood;

	vec3 col = vec3(0.0);
	bool found = false;
	bool ground = p.y > floor_h;

	// --- the arches, nearest first
	float s = 3.05;
	float near = 0.0;
	for (int i = 0; i < 4 && !found; i++) {
		vec2 q = p / s;
		if (q.y >= floor_h) {
			break;                            // floor in front of this one
		}
		float out_d = -opening(q, rose_r * 1.32);
		if (out_d > 0.0) {
			found = true;
			ground = false;
			float far = 1.0 / s;               // 1 at the end wall, small up close
			const float SHAFTS = 3.0;
			const float WIDE = 25.0;
			float band = out_d / WIDE;
			vec3 stone = vec3(0.36, 0.37, 0.47);
			float reach = exp(-max(r - 1.0, 0.0) * 0.75);
			if (band < SHAFTS) {
				// a bundle of round shafts, lit from the window's side only
				float c = fract(band) * 2.0 - 1.0;          // -1 facing the light
				float turn = sqrt(max(1.0 - c * c, 0.0));
				float facing = clamp(-c * 0.86 + turn * 0.22, 0.0, 1.0);
				float drum = smoothstep(2.0, 0.7, abs(fract(q.y / 74.0 + floor(band) * 0.5) - 0.5) * 74.0 * s / texel - 74.0 * s / texel * 0.5 + 2.0);
				float tone = (0.86 + 0.28 * hash(vec2(floor(q.y / 74.0 + floor(band) * 0.5), floor(band)))) * (1.0 - 0.35 * (1.0 - drum));
				float inner = 1.0 - 0.26 * floor(band);
				col = stone * tone * (night * (0.35 + 0.8 * far) + spill * facing * inner * reach * (0.25 + 1.5 * far));
				// the very edge of it, which is what you actually see up close
				col += spill * smoothstep(3.0 / s, 0.0, out_d) * (0.16 + 0.55 * far) * reach;
				// the capital, where a shaft stops being a column and starts to be an arch
				float cap = q.y - SPRING;
				if (abs(cap) < 13.0) {
					float roll = 0.5 + 0.5 * cos(cap / 13.0 * PI * 1.5);
					col = stone * (night * (0.4 + far) + spill * (0.25 + 0.6 * roll) * reach * (0.2 + 1.1 * far));
				}
				float foot = floor_h - q.y;
				if (foot < 42.0) {
					float step_up = foot < 16.0 ? 1.0 : (foot < 28.0 ? 0.72 : 0.90);
					col = stone * step_up * (night * (0.4 + far) + spill * (foot < 28.0 ? 0.42 : 0.62) * inner * reach * (0.2 + 1.1 * far));
				}
			} else {
				// and the wall behind it, going away into the aisle
				vec2 b = ashlar(q + vec2(float(i) * 300.0, 0.0), 58.0, 116.0);
				float gone = exp(-(out_d - SHAFTS * WIDE) * 0.022);
				col = stone * b.x * (1.0 - 0.7 * b.y) * (night * (0.28 + 0.5 * far) + spill * 0.12 * gone * reach * far);
				col *= 0.55 + 0.45 * smoothstep(0.0, 26.0, out_d - SHAFTS * WIDE);
			}
			col += col * 0.0 + stone * lamp * (band < SHAFTS ? 0.55 : 0.36) * 0.42;
			near = 1.0 - far;
		}
		s = s > 2.5 ? 2.05 : (s > 1.6 ? 1.42 : 1.0);
	}

	if (!found && !ground) {
		// --- the end wall
		vec2 b = ashlar(p + vec2(0.0, 16.0), 46.0, 104.0);
		float tone = b.x * (0.86 + 0.28 * vnoise(px * 0.045));
		vec3 stone = vec3(0.40, 0.41, 0.52);
		float close = exp(-max(r - 1.0, 0.0) * 5.2);
		col = stone * tone * (1.0 - 0.62 * b.y) * (night * 0.95 + spill * (0.12 + 0.72 * close));
		// the round of stone the window sits in
		float ring = (r - 1.0) * rose_r;
		if (ring > -6.0 && ring < 46.0) {
			float a = atan(u.x, -u.y);
			float vous = abs(fract(a / TAU * 45.0) - 0.5) * TAU / 45.0 * r * rose_r;
			float cut = smoothstep(3.0, 1.0, abs(vous - TAU / 90.0 * r * rose_r));
			float roll = ring < 14.0 ? 0.35 + 0.65 * sin(clamp(ring / 14.0, 0.0, 1.0) * PI)
				: 0.62 + 0.30 * cos((ring - 14.0) / 32.0 * PI * 0.8);
			col = stone * (night * 1.2 + spill * roll * 0.95) * (1.0 - 0.5 * cut * step(14.0, ring));
			col *= 1.0 - 0.55 * smoothstep(3.0, 0.0, abs(ring - 14.0)) - 0.55 * smoothstep(4.0, 0.0, abs(ring - 45.0));
		}
		// where the wall meets the floor
		col *= 1.0 - 0.5 * smoothstep(16.0, 0.0, floor_h - p.y);
		col += stone * tone * lamp * 0.40;
	}

	if (ground) {
		// --- the floor
		float k = p.y / floor_h;              // 1 at the wall, growing toward you
		float out_w = DEPTH * (1.0 - 1.0 / k);
		vec2 w = vec2(p.x / k, out_w);
		vec2 g = vec2(w.x / 118.0, w.y / 96.0);
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 id = floor(g);
		vec2 f = min(fract(g), 1.0 - fract(g)) * vec2(118.0 * k, 96.0 * k * k * floor_h / DEPTH);
		float joint = smoothstep(3.4, 1.2, min(f.x, f.y));
		float tone = (0.74 + 0.44 * hash(id)) * (0.88 + 0.24 * vnoise(w * 0.05));
		vec3 stone = vec3(0.42, 0.42, 0.52) * tone * (1.0 - 0.66 * joint);
		// back up the beam to the glass
		vec2 pane_at = vec2(w.x * (1.0 - 0.10 * out_w / DEPTH), floor_h - out_w * DROP) / rose_r;
		float soft = clamp(0.05 + out_w / DEPTH * 0.62, 0.0, 1.0);
		vec3 pool = window_light(pane_at, soft) * flood;
		float fade = 0.55 + 0.45 * smoothstep(1.75, 1.0, k);
		col = stone * (night * 0.85 + spill * 0.10 + pool * 1.95 * fade + lamp * 0.95);
		// worn smooth down the middle, and wet: the window stands in it upside down
		vec2 m = vec2(p.x, 2.0 * floor_h - p.y + (vnoise(w * vec2(0.06, 0.02)) - 0.5) * 22.0) / rose_r;
		vec3 mirror = window_light(m, 0.42) * flood;
		col += mirror * 0.16 * smoothstep(1.55, 1.0, k) * (0.4 + 0.6 * tone);
		near = 1.0 - 1.0 / k;
	}

	// The room goes dark toward you, and at the top, where nothing lives.
	col *= 1.0 - 0.30 * smoothstep(0.0, 1.0, near);
	col *= 0.62 + 0.38 * smoothstep(0.0, 260.0, px.y);

	COLOR = vec4(settle(col, cell), 1.0);
}
