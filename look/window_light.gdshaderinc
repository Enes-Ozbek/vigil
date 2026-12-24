// What comes THROUGH the rose, as opposed to what it looks like: the coloured
// patch it throws on a floor and the beams it hangs in the air. rose.gdshader
// draws the glass; anything lit by that glass asks here.

uniform vec3 pane[15];
uniform float lit[15];
uniform float moon = 0.0;                    // moonlight through the unlit panes
uniform vec3 iris : source_color = vec3(0.55, 0.25, 0.85);
uniform float eye_open = 1.0;

const float PETAL = TAU / 15.0;
const vec3 MOONLIGHT = vec3(0.20, 0.27, 0.46);

vec3 through(int id) {
	return pane[id] * lit[id] + mix(MOONLIGHT, pane[id], 0.30) * moon * (1.0 - min(lit[id], 1.0));
}

// `p` is in rose units, 0 the middle and 1 the outer lead. `soft` is how far the
// light has come since: 0 is sharp glass, 1 is a stain.
vec3 window_light(vec2 p, float soft) {
	float r = length(p);
	if (r > 1.30) {
		return vec3(0.0);
	}
	float a = atan(p.x, -p.y) / PETAL;
	float k = floor(a + 0.5);
	float f = a - k;                         // -0.5 .. 0.5 across one petal
	int id = int(mod(k + 15.0, 15.0));
	int nb = int(mod(k + sign(f) + 15.0, 15.0));
	float cross_over = 0.5 * smoothstep(0.5 - 0.45 * soft - 0.02, 0.5, abs(f));
	vec3 hue = mix(through(id), through(nb), cross_over);

	float keep = 1.0 - soft;
	float leads = 1.0 - keep * smoothstep(0.32, 0.45, abs(f));
	leads *= 1.0 - keep * 0.7 * smoothstep(0.045, 0.012, abs(r - 0.655));
	leads *= 1.0 - keep * 0.45 * smoothstep(0.06, 0.015, abs(f) * r) * step(r, 0.655);
	float ring = smoothstep(0.36 - 0.22 * soft, 0.42 + 0.10 * soft, r)
		* smoothstep(0.96 + 0.26 * soft, 0.90 - 0.22 * soft, r);
	vec3 col = hue * ring * leads;
	col += iris * eye_open * 0.34 * smoothstep(0.17 + 0.16 * soft, 0.03, r);
	return col;
}
