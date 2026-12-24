shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

// Every effect in the game, one brush stroke at a time.
//
// The brush says what shape a stroke is, the ramp says what it is made of, and
// the two never meet until here. See tools/build_vfx_atlas.py for the brushes
// and vfx.gd for who paints with them.
//
// A stroke's four numbers travel in its vertex colour, which is what lets four
// hundred of them go to the GPU as one draw call:
//
//   r  which ramp; plus 0.5 if it adds light instead of covering things
//   g  how hot it is: 1 burns, 0 has gone out
//   b  how far gone it is, 0..1. Below 0 it has not finished arriving yet
//   a  how solid

uniform sampler2D ramps : filter_nearest, repeat_disable;
uniform sampler2D light : filter_linear, repeat_disable;
uniform vec2 origin = vec2(0.0);         // where world (0,0) is, in pixels
uniform float zoom = 2.0;                // pixels to one world unit
// Whoever is playing, as the middle and half the size of their body in world
// units. Nothing of yours is allowed to hide you: strokes that would be painted
// over this space fade to `spare` of themselves. What is THEIRS still lands on
// you, because that you do need to see.
uniform vec4 you = vec4(0.0, 0.0, 0.0, 0.0);
uniform float spare = 1.0;

const float ROWS = 16.0;
const float TONES = 7.0;
const float RUBY = 6.0;                  // their magic, and your blood

varying vec4 stroke;

void vertex() {
	stroke = COLOR;
}

void fragment() {
	// Every stroke lands on the world's own pixel grid, however it is turned or
	// stretched, so an effect looks drawn by whoever drew the sprites.
	vec2 px = SCREEN_UV / SCREEN_PIXEL_SIZE;
	vec2 w = (px - origin) / zoom;
	vec2 to_mid = (floor(w) + 0.5 - w) * zoom;
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec2 uv = UV + ux * to_mid.x + uy * to_mid.y;
	vec4 b = textureGrad(TEXTURE, uv, ux * zoom, uy * zoom);

	float row = floor(stroke.r + 0.01);
	float adds = step(0.25, stroke.r - row);
	float gone = stroke.b;

	// `keep` is the order it falls apart in. On the way in it is drawn in that
	// same order, which is what makes a slash sweep instead of popping.
	float left = gone >= 0.0 ? b.g - gone * 1.08 : (1.0 + gone) * 1.08 - b.g;
	float alive = smoothstep(0.0, 0.05, left + 0.02);

	// The edge that is going cools first, so a dying effect is outlined in its
	// own darkest colour. That dark line is what keeps it readable on a floor
	// that is itself full of light.
	float heat = b.r * stroke.g - (1.0 - smoothstep(0.0, 0.22, left)) * 0.38;
	heat = clamp(floor(heat * TONES + 0.5) / TONES, 0.0, 1.0);
	vec4 paint = texture(ramps, vec2((heat * 63.0 + 0.5) / 64.0, (row + 0.5) / ROWS));

	vec3 col = paint.rgb;
	if (paint.a < 0.75) {
		col *= min(texture(light, SCREEN_UV).rgb * 2.0 + 0.10, vec3(1.35));
	}
	// Soft things settle onto a few steps of opacity, for the same reason the
	// colours settle onto a few tones.
	float cover = b.a * alive;
	cover = mix(floor(cover * 6.0 + 0.5) / 6.0, cover, 0.35);
	float a = clamp(cover * stroke.a, 0.0, 1.0);
	if (you.z > 0.0 && abs(row - RUBY) > 0.5) {
		float out_of_the_way = smoothstep(0.78, 1.30, length((floor(w) + 0.5 - you.xy) / you.zw));
		a *= mix(spare, 1.0, floor(out_of_the_way * 4.0 + 0.5) / 4.0);
	}
	COLOR = vec4(col * a, a * (1.0 - adds));
}
