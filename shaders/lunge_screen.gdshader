shader_type canvas_item;
// Screen-edge speed streaks while pouncing. intensity 1 = full, 0 = off.
uniform float intensity = 0.0;

void fragment() {
	vec2 uv = UV - 0.5;
	float r = length(uv) * 1.6;
	float edge = smoothstep(0.3, 1.0, r);
	float streak = pow(abs(sin(atan(uv.y, uv.x) * 26.0)), 10.0);
	COLOR = vec4(1.0, 0.35, 0.1, clamp(edge * (0.3 + 0.6 * streak), 0.0, 1.0) * intensity);
}
