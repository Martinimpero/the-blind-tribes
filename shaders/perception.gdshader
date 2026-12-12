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
uniform float reveal_all = 0.0; // >0: the demo level: every surface outlined all the time, with a world-space contour grid
uniform sampler2D mem_tex : filter_nearest, repeat_disable; // M6: when each cell was last seen by this player
uniform float mem_on = 1.0;
uniform float mem_opacity = 0.3;
uniform float mem_floor = 0.07;
uniform float mem_fade = 150.0;
uniform vec4 pool_a[4]; // x = centre x, y = water surface y, z = centre z, w = radius of the waterline
uniform int pool_n = 0;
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

	// Explored-area memory: cells this player has already seen with a click or a call keep a faint outline that
	// fades slowly; it is only refreshed by looking again, so anything that changes after leaving stays unseen.
	if (mem_on > 0.5) {
		vec2 gm = (world.xz - grid_origin) / grid_size;
		if (gm.x >= 0.0 && gm.y >= 0.0 && gm.x <= 1.0 && gm.y <= 1.0) {
			float seen_at = texture(mem_tex, gm).r;
			if (seen_at > 0.0) {
				float k = clamp((now - seen_at) / mem_fade, 0.0, 1.0);
				lines = max(lines, mix(mem_opacity, mem_floor, k));
			}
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

	if (reveal_all > 0.5) {
		lines = max(lines, 0.9);
		// smooth rock has no creases: height contours every 0.5 m (walls and slopes only: a flat floor would sit
		// exactly on one) and a 2 m floor-plan grid; both thin out where the surface is seen at a grazing angle
		float ky = abs(fract((world.y + 0.25) / 0.5 + 0.5) - 0.5) * 0.5;
		float wy = min(fwidth(world.y), 0.06) + 0.012;
		float kx = abs(fract(world.x / 2.0 + 0.5) - 0.5) * 2.0;
		float wx = min(fwidth(world.x), 0.06) + 0.012;
		float kz = abs(fract(world.z / 2.0 + 0.5) - 0.5) * 2.0;
		float wz = min(fwidth(world.z), 0.06) + 0.012;
		float steep = 1.0 - smoothstep(0.6, 0.85, abs(n.y));
		float gy = (1.0 - smoothstep(wy * 0.5, wy * 1.5, ky)) * steep;
		float gxz = 0.6 * max(1.0 - smoothstep(wx * 0.5, wx * 1.5, kx), 1.0 - smoothstep(wz * 0.5, wz * 1.5, kz));
		float fw = max(max(fwidth(world.x), fwidth(world.y)), fwidth(world.z));
		float thin = 1.0 - smoothstep(0.5, 1.6, fw);
		cont = max(cont, max(gy, gxz) * thin * 0.5);
	}

	vec3 col = line_color * lines * edge + line_color * sweep * 0.9 + line_color * cont + ring_col * ring;

	// Water (M9.3): it swallows the sonar, so a pool is a black hole in the picture, but a click or a call
	// outlines the whole waterline at once, so you can tell it is water and where it ends.
	float pool_ring = 0.0;
	bool in_water = false;
	for (int p = 0; p < 4; p++) {
		if (p >= pool_n) {
			break;
		}
		vec4 pa = pool_a[p];
		float d = length(world.xz - pa.xz);
		if (world.y < pa.y + 0.12 && d < pa.w - 0.03) {
			in_water = true;
		}
		float band_w = 1.0 - smoothstep(0.03, 0.11, abs(d - pa.w));
		if (band_w <= 0.0 || abs(world.y - pa.y) > 0.3) {
			continue;
		}
		vec2 gp = (pa.xz - grid_origin) / grid_size;
		for (int i = 0; i < 8; i++) {
			if (pulse_b[i].w < 0.5) {
				continue;
			}
			float age = now - pulse_b[i].x;
			if (age < 0.0 || age >= pulse_b[i].y) {
				continue;
			}
			float dp = distance(vec3(pa.x, pa.y, pa.z), pulse_a[i].xyz) - pa.w;
			if (dp > pulse_a[i].w || dp > age * pulse_b[i].z) {
				continue;
			}
			float vis = texture(vis_tex, vec2(gp.x, (float(i) + gp.y) / 8.0)).r;
			pool_ring = max(pool_ring, band_w * clamp(vis * (1.0 - age / pulse_b[i].y) * 1.6, 0.0, 1.0));
		}
	}
	if (in_water) {
		col = vec3(0.0);
	}
	col += line_color * pool_ring;
	ALBEDO = col;
	ALPHA = 1.0;
}
