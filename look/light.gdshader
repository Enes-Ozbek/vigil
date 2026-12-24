shader_type canvas_item;
render_mode blend_add, unshaded;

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
	COLOR = vec4(mix(deep, tint.rgb, smoothstep(0.0, 0.7, f)) * f * tint.a * 0.5, 1.0);
}
