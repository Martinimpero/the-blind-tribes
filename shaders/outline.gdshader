shader_type spatial;
// Creature marker: a glowing rim (outline) with a faint body. Colour says what it is:
// green = prey, red = hostile, pale blue = tribe. Depth-tested, so walls still hide it.
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	ALBEDO = tint * (0.18 + 1.6 * rim) * alpha;
}
