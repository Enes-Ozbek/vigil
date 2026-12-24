shader_type canvas_item;
render_mode unshaded;

// A wall with a ledge along it, lit by whatever is standing on the ledge.
// The Chapel's three windows are set into this one.

#include "res://look/stone.gdshaderinc"

uniform vec2 size = vec2(1920.0, 1080.0);
uniform float texel = 2.0;
uniform float ledge = 952.0;
uniform vec3 night = vec3(0.125, 0.130, 0.190);
uniform sampler2D light : filter_linear, repeat_disable;

void fragment() {
	vec2 cell = floor(UV * size / texel);
	vec2 px = (cell + 0.5) * texel;
	vec3 lamp = texture(light, px / size).rgb * 2.0;
	vec2 b = ashlar(px + vec2(40.0, 10.0), 54.0, 128.0);
	vec3 stone = vec3(0.40, 0.41, 0.52) * b.x * (0.84 + 0.32 * vnoise(px * 0.045)) * (1.0 - 0.62 * b.y);
	float under = px.y - ledge;
	if (under > 0.0 && under < 46.0) {
		// the top of it catches the light, the face of it does not
		float run = abs(fract((px.x + 90.0) / 236.0) - 0.5) * 236.0;
		stone = vec3(0.44, 0.45, 0.56) * (under < 10.0 ? 1.55 : 0.80) * (0.88 + 0.24 * vnoise(px * 0.06));
		stone *= 1.0 - 0.6 * smoothstep(3.0, 1.0, abs(run - 118.0)) - 0.5 * smoothstep(3.0, 1.0, abs(under - 10.0));
	} else if (under >= 46.0) {
		stone *= 0.30 + 0.45 * smoothstep(46.0, 100.0, under);
	}
	vec3 col = stone * (night + lamp * 0.72);
	vec2 far = (px / size - 0.5) * 2.0;
	col *= 1.0 - 0.55 * smoothstep(0.5, 1.5, length(far * vec2(0.9, 1.0)));
	COLOR = vec4(settle(col, cell), 1.0);
}
