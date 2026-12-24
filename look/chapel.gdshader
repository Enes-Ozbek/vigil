shader_type canvas_item;
render_mode unshaded;

// The floor and the walls: a painting, relit every frame.
//
// `light` is the LightField's picture of the room, drawn from exactly where the
// player is looking from, so SCREEN_UV finds the right spot in it with no
// arithmetic about where the camera is. 0.5 in it means "lit normally".
//
// The surface map is what makes this stone rather than a texture of stone. We
// do not know where any single light IS, only how bright each spot is -- but
// brightness climbs toward a light, so the slope of the light tells us which
// way it is coming from, and a slab leaning that way catches it. One extra
// lookup each way buys relief that moves as you walk.

uniform sampler2D light : filter_linear, repeat_disable;
uniform sampler2D surface : filter_nearest, repeat_disable;
uniform float relief = 0.85;
uniform float shine = 0.55;

const float REACH = 9.0;                 // how far to look for the slope, screen px
const vec3 LUMA = vec3(0.30, 0.55, 0.15);

// 4x4 ordered dither, -0.5..0.5
float bayer2(vec2 p) {
	p = floor(p);
	return fract(p.x * 0.5 + p.y * p.y * 0.75);
}

float bayer(vec2 p) {
	return bayer2(p * 0.5) * 0.25 + bayer2(p) - 0.47;
}

void fragment() {
	// Light is worked out once per PAINTED pixel, not once per screen pixel, so
	// a pool of candlelight has the same chunky edge as everything it falls on.
	vec2 texel = UV / TEXTURE_PIXEL_SIZE;
	vec2 off = (fract(texel) - 0.5) / max(vec2(abs(dFdx(texel.x)), abs(dFdy(texel.y))), 1e-4);
	vec2 at = SCREEN_UV - off * SCREEN_PIXEL_SIZE;

	vec3 l = texture(light, at).rgb * 2.0;
	vec2 dx = vec2(SCREEN_PIXEL_SIZE.x * REACH, 0.0);
	vec2 dy = vec2(0.0, SCREEN_PIXEL_SIZE.y * REACH);
	vec2 slope = vec2(
		dot(texture(light, at + dx).rgb - texture(light, at - dx).rgb, LUMA),
		dot(texture(light, at + dy).rgb - texture(light, at - dy).rgb, LUMA)) * 2.0;
	float bright = dot(l, LUMA);
	slope /= max(bright, 0.12);

	vec4 stone = texture(TEXTURE, UV);
	vec3 s = texture(surface, UV).rgb;
	vec2 n = s.rg * 2.0 - 1.0;

	float facing = clamp(dot(n, slope) * relief * 7.0, -0.55, 0.95);
	vec3 col = stone.rgb * l * (1.0 + facing);
	// Wet stone throws back the light itself rather than its own colour.
	float glint = pow(clamp(facing, 0.0, 1.0), 2.0) * s.b;
	col += l * glint * shine * 0.35;

	// Settle onto a couple of dozen values with a dither, the way the painting
	// itself was settled. Without this the light is a smooth airbrush laid over
	// pixel art, and the two never look like one picture.
	float v = max(max(col.r, col.g), col.b);
	float q = max(floor(v * 30.0 + 0.5 + bayer(floor(texel)) * 0.9), 0.35) / 30.0;
	COLOR = vec4(col * (q / max(v, 0.001)), 1.0);
}
