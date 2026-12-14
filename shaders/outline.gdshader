shader_type spatial;
// Creature marker: a glowing rim (outline) with a faint body and fine contour bands across it, so the SHAPE of the animal reads
// (snout, claws, back ridge) in the same contour language as the cave. Colour says what it is when labels are on:
// green = prey, red = hostile, pale blue = tribe. Depth-tested, so walls still hide it: a silhouette effect, never vision.
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha = 1.0;
uniform float band = 5.0;          // contour bands per metre of height

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	float line = smoothstep(0.12, 0.0, abs(fract(wpos.y * band) - 0.5) - 0.38);
	ALBEDO = tint * (0.04 + 1.1 * rim + 0.75 * line) * alpha;
}
