shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

// One light. Drawn as a square; COLOR.rgb is its hue, COLOR.a its strength.
//
// The skirt of the light is a deeper, more saturated version of its colour than
// the middle, which is how a flame actually falls off and is most of why this
// reads as candlelight and not as an orange circle.

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// Steep at the heart and a long way out to nothing. Falling off by the
	// square of the distance instead gives every light a flat top, and a room
	// full of flat-topped lights looks like a room full of rugs.
	float f = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
	f = f * f * (1.0 + 1.7 * f) / 2.7;
	vec3 deep = pow(max(tint.rgb, vec3(0.0)), vec3(1.75));
	vec3 col = mix(deep, tint.rgb, smoothstep(0.0, 0.7, f)) * f * tint.a * 0.5;

	// Two candles are brighter than one, but ten spells landing on one slab are
	// not a white hole in the floor. The stronger a light is, the more it takes
	// over from what was there instead of adding to it, so however much goes off
	// at once the stone stays a colour.
	float strong = clamp(max(max(col.r, col.g), col.b), 0.0, 1.0);
	COLOR = vec4(col, strong * 0.72);
}
