shader_type canvas_item;
render_mode unshaded;

// Anything that stands on the floor.
//
// The creatures in this game are near-black on purpose, and a near-black thing
// in a dark room is not frightening, it is missing. Two things fix that without
// repainting a single sprite: the floor behind it is lighter than it is, and
// its edge catches whatever light is nearest. A silhouette with one lit side is
// both the oldest trick in stained glass and the easiest thing there is to read
// at a glance.
//
// Saturated, bright pixels -- eyes, flames, the NightBorne's blade -- ignore
// the dark altogether. They are how you see something you cannot see.
//
// COLOR does two extra jobs, so callers need no other hooks:
//   rgb above 1.0   burns the sprite toward white: a hit flash
//   alpha below 1.0 dissolves it, instead of making a ghost of it

uniform sampler2D light : filter_linear, repeat_disable;
uniform float rim = 1.0;                  // how strongly edges catch light
uniform float white_glow = 0.0;           // 1 if this sheet's whites are light, not paint...
uniform vec3 white_is = vec3(1.0);        // ...and then whose light it is
uniform vec3 moon = vec3(0.35, 0.42, 0.75);
uniform vec3 burn_edge : source_color = vec3(1.0, 0.35, 0.25);   // the rim of a dissolve
uniform vec3 halo = vec3(0.0);            // light this one carries itself, all the way round

const vec3 LUMA = vec3(0.30, 0.55, 0.15);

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
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec4 s = texture(TEXTURE, UV);
	vec3 l = texture(light, SCREEN_UV).rgb * 2.0;

	// Which way is the light? Uphill, in the picture of the light.
	vec2 r = SCREEN_PIXEL_SIZE * 16.0;
	vec2 slope = vec2(
		dot(texture(light, SCREEN_UV + vec2(r.x, 0.0)).rgb - texture(light, SCREEN_UV - vec2(r.x, 0.0)).rgb, LUMA),
		dot(texture(light, SCREEN_UV + vec2(0.0, r.y)).rgb - texture(light, SCREEN_UV - vec2(0.0, r.y)).rgb, LUMA));
	float steep = length(slope);
	vec2 dir = steep > 0.0005 ? slope / steep : vec2(0.0, -1.0);

	// One texel of the SPRITE in that direction, whatever way round and however
	// big it is being drawn.
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec2 to_light = ux * dir.x + uy * dir.y;
	to_light *= 1.0 / max(length(to_light / TEXTURE_PIXEL_SIZE), 1e-5);
	vec2 up = -uy;
	up *= 1.0 / max(length(up / TEXTURE_PIXEL_SIZE), 1e-5);

	float lit_edge = 1.0 - texture(TEXTURE, UV + to_light).a;
	float near_edge = 1.0 - texture(TEXTURE, UV + to_light * 2.0).a;
	float top_edge = 1.0 - texture(TEXTURE, UV + up).a;

	float hi = max(max(s.r, s.g), s.b);
	float lo = min(min(s.r, s.g), s.b);
	float sat = (hi - lo) / max(hi, 0.001);
	float ember = smoothstep(0.52, 0.78, sat * hi);
	float pale = white_glow * smoothstep(0.80, 0.94, lo);
	ember = max(ember, pale);
	vec3 own = mix(s.rgb, white_is, pale);

	vec3 body = s.rgb * max(l, vec3(0.30, 0.30, 0.36));
	// The same light seen from just outside the edge is what falls on the edge.
	vec3 out_l = texture(light, SCREEN_UV + dir * SCREEN_PIXEL_SIZE * 14.0).rgb * 2.0;
	float turn = smoothstep(0.004, 0.030, steep);
	// However dark it is where they are standing, the edge never goes out. The
	// dark is allowed to hide what they are, not that they are there.
	out_l *= clamp(0.60 / max(dot(out_l, LUMA), 0.001), 1.0, 1.9);
	out_l *= min(1.0, 0.85 / max(max(max(out_l.r, out_l.g), out_l.b), 0.001));   // coloured, never white
	vec3 glow = out_l * (lit_edge * 0.58 + near_edge * 0.16) * turn;
	glow += moon * top_edge * 0.36;
	// A pale thing is already lit; it is the black ones that need the edge.
	glow *= rim * (1.0 - 0.75 * smoothstep(0.35, 0.85, hi));

	// Everyone else is lit from one side, by whatever is nearest. Whoever is
	// carrying the light has it on every edge, which is how you pick yourself
	// out of a room full of tall black robes. Less at the feet, where a figure
	// ought to belong to the floor.
	if (halo.r > 0.0) {
		vec2 px = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
		vec2 py = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
		float open = 1.0 - min(min(texture(TEXTURE, UV + px).a, texture(TEXTURE, UV - px).a), texture(TEXTURE, UV - py).a);
		float under = 1.0 - texture(TEXTURE, UV + py).a;
		glow = max(glow, halo * max(open, under * 0.35));
	}

	vec3 col = mix(body + glow, own * 1.12, ember);

	vec3 mul = min(tint.rgb, vec3(1.0));
	float flash = clamp(max(max(tint.r, tint.g), tint.b) - 1.0, 0.0, 1.0);
	col = mix(col * mul, vec3(1.0, 0.95, 0.86), flash);

	float a = s.a;
	if (tint.a < 0.999) {
		vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
		float n = vnoise(cell * 0.33) * 0.65 + hash(cell) * 0.35;
		float gone = tint.a * 1.12 - 0.06;
		a *= step(n, gone);
		float ember_rim = smoothstep(0.16, 0.0, gone - n);
		col = mix(col, burn_edge * 1.1, ember_rim);
	}
	COLOR = vec4(col, a);
}
