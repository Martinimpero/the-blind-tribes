shader_type spatial;
// Full-screen post effect on a quad parented to the camera (Spec F).
// The world is black. Drawn, and nothing else:
//   - faint depth/crease edge lines within the near-field radius,
//   - pulse waves: edge lines plus a bright sonar front, only on cells the pulser can see,
//   - pings: short sonar rings that every perceived sound leaves on nearby surfaces
//     (kind 1 = air sound, any surface; kind 2 = tremor, floor only, double ring).
// Real emissive light (landmark glow) shows through additively.
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D vis_tex : filter_nearest, repeat_disable;

uniform vec4 pulse_a[8]; // xyz = origin, w = reveal radius
uniform vec4 pulse_b[8]; // x = start time, y = fade duration, z = wave speed, w = active (1 or 0)
uniform vec4 ping_a[12]; // xyz = ring centre, w = max radius
uniform vec4 ping_c[12]; // rgb = ring colour
uniform vec4 ping_b[12]; // x = start time, y = duration, z = strength, w = kind (0 off, 1 air, 2 ground)
uniform float now = 0.0;
uniform vec2 grid_origin = vec2(0.0);
uniform vec2 grid_size = vec2(1.0);
uniform float near_radius = 1.5;
uniform float near_opacity = 0.15;
uniform float edge_threshold = 0.03;
uniform float contour = 0.0; // >0: sonar contour rings so smooth (generated) rock shows its shape
uniform float contour_spacing = 1.2;
uniform vec3 line_color : source_color = vec3(0.75, 0.88, 1.0);
uniform vec3 ping_color : source_color = vec3(0.55, 0.85, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float depth_at(vec2 uv) {
	return texture(depth_tex, uv).x;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float dc = depth_at(SCREEN_UV);
	if (dc <= 0.00001) {
		discard; // nothing there
	}
	// Reverse-Z depth is linear in 1/z: the Laplacian is ~0 on flat surfaces and
	// spikes at creases and silhouettes.
	float lap = abs(depth_at(SCREEN_UV + vec2(px.x, 0.0)) + depth_at(SCREEN_UV - vec2(px.x, 0.0))
		+ depth_at(SCREEN_UV + vec2(0.0, px.y)) + depth_at(SCREEN_UV - vec2(0.0, px.y)) - 4.0 * dc);
	float edge = smoothstep(edge_threshold, edge_threshold * 2.0, lap / dc);

	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, dc);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 n = normalize(cross(dFdx(world), dFdy(world)));

	float lines = near_opacity * (1.0 - smoothstep(near_radius * 0.7, near_radius, length(view.xyz)));
	float sweep = 0.0;
	float cont = 0.0;

	for (int i = 0; i < 8; i++) {
		if (pulse_b[i].w < 0.5) {
			continue;
		}
		float age = now - pulse_b[i].x;
		if (age < 0.0 || age >= pulse_b[i].y) {
			continue;
		}
		float dist_o = distance(world, pulse_a[i].xyz);
		float front = age * pulse_b[i].z;
		if (dist_o > pulse_a[i].w || dist_o > front) {
			continue;
		}
		vec2 g = (world.xz - grid_origin) / grid_size;
		if (g.x < 0.0 || g.y < 0.0 || g.x > 1.0 || g.y > 1.0) {
			continue;
		}
		float vis = texture(vis_tex, vec2(g.x, (float(i) + g.y) / 8.0)).r;
		float fade = 1.0 - age / pulse_b[i].y;
		float lead = 1.0 + 1.5 * exp(-(front - dist_o) * 3.0);
		lines = max(lines, clamp(vis * fade * lead, 0.0, 1.0));
		// the bright sonar front itself, visible on flat floor too
		float band = exp(-pow((dist_o - front) / 0.35, 2.0));
		sweep = max(sweep, vis * band * min(1.0, fade * 2.0));
		if (contour > 0.0) {
			float k = abs(fract(dist_o / contour_spacing + 0.5) - 0.5) * contour_spacing;
			float w = fwidth(dist_o) * 1.0 + 0.012;
			float cl = 1.0 - smoothstep(w * 0.5, w * 1.5, k);
			cont = max(cont, cl * clamp(vis * fade * lead, 0.0, 1.0) * contour);
		}
	}

	float ring = 0.0;
	vec3 ring_col = ping_color;
	for (int i = 0; i < 12; i++) {
		if (ping_b[i].w < 0.5) {
			continue;
		}
		float age = now - ping_b[i].x;
		if (age < 0.0 || age >= ping_b[i].y) {
			continue;
		}
		float u = age / ping_b[i].y;
		float d = distance(world, ping_a[i].xyz);
		float band = exp(-pow((d - ping_a[i].w * u) / 0.16, 2.0));
		if (ping_b[i].w > 1.5) {
			if (abs(n.y) < 0.7) {
				continue; // tremor rides the floor only
			}
			float u2 = clamp(u - 0.2, 0.0, 1.0);
			band = max(band, 0.7 * exp(-pow((d - ping_a[i].w * u2) / 0.16, 2.0)));
		}
		float rs = band * (1.0 - u) * ping_b[i].z;
		if (rs > ring) {
			ring = rs;
			ring_col = ping_c[i].rgb;
		}
	}

	vec3 col = line_color * lines * edge + line_color * sweep * 0.9 + line_color * cont + ring_col * ring;
	ALBEDO = col;
	ALPHA = 1.0;
}
