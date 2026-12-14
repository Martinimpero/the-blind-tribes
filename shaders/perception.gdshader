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
uniform vec3 ping_color : source_color = vec3(1.0, 1.0, 1.0);
// Terrain material colouring: the outline of a surface takes the colour of the rock it is made of, so the map is not one white
// that sounds and players could be mistaken for (earth, sediment, soft rock, hard rock, masonry).
uniform sampler3D mat_tex : filter_nearest, repeat_disable;
uniform vec3 mat_dims = vec3(1.0);
uniform vec3 mat_offset = vec3(0.0, 2.0, 0.0);
uniform float mat_voxel = 0.5;
uniform float mat_on = 0.0;
uniform vec3 mat_col[5];
// Each material answers a pulse in its own way: earth absorbs (dimmer), sediment is granular (broken, dotted lines), soft rock is
// plain, hard rock reflects (brighter, longer), masonry has courses (banded). Water is cyan with ripples.
const float MAT_GAIN[5] = float[5](0.8, 0.9, 1.0, 1.3, 1.1);
uniform vec3 water_col : source_color = vec3(0.25, 0.85, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// A line of constant width on the screen: k is the distance (world units) to the nearest line, fw the world distance one
// pixel covers there. Width does not grow with distance or at grazing angles (that was the smear); where lines would be
// packed closer than a few pixels they fade out instead of turning into a haze (spacing / fw = pixels between lines).
float px_line(float k, float fw, float spacing, float width_px) {
	float f = max(fw, 0.00001);
	float line = 1.0 - smoothstep(width_px * 0.5, width_px * 0.5 + 1.0, k / f);
	float room = smoothstep(5.0, 12.0, spacing / f);
	return line * room;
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
		// a thin bright front (about 3 px) with a faint short glow behind it, not a wide soft band
		float fwd = fwidth(dist_o);
		float core = 1.0 - smoothstep(1.2, 2.4, abs(dist_o - front) / max(fwd, 0.00001));
		float glow = 0.22 * exp(-pow((dist_o - front) / (max(fwd, 0.00001) * 7.0), 2.0));   // about 7 px wide, whatever the angle
		sweep = max(sweep, vis * max(core, glow) * min(1.0, fade * 2.0));
		if (contour > 0.0) {
			float k = abs(fract(dist_o / contour_spacing + 0.5) - 0.5) * contour_spacing;
			float cl = px_line(k, fwd, contour_spacing, 1.8);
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
				float m = mix(mem_opacity, mem_floor, k);
				lines = max(lines, m);
				// a remembered place keeps its outline and a thin 2 m grid with height contours, so the shape of the cave stays in the mind
				float my = abs(fract((world.y + 0.25) / 0.5 + 0.5) - 0.5) * 0.5;
				float mx = abs(fract(world.x / 2.0 + 0.5) - 0.5) * 2.0;
				float mz = abs(fract(world.z / 2.0 + 0.5) - 0.5) * 2.0;
				float msteep = 1.0 - smoothstep(0.6, 0.85, abs(n.y));
				float mgy = px_line(my, fwidth(world.y), 0.5, 1.6) * msteep;
				float mgxz = 0.6 * max(px_line(mx, fwidth(world.x), 2.0, 1.6), px_line(mz, fwidth(world.z), 2.0, 1.6));
				cont = max(cont, max(mgy, mgxz) * m * 0.8);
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
		float fwp = max(fwidth(d), 0.00001);
		// a thin ring (about 3 px) with a faint glow, whatever the distance or angle (it used to smear into a wide band)
		float band = max(1.0 - smoothstep(1.2, 2.4, abs(d - ping_a[i].w * u) / fwp), 0.2 * exp(-pow((d - ping_a[i].w * u) / (fwp * 6.0), 2.0)));
		if (ping_b[i].w > 1.5) {
			if (abs(n.y) < 0.7) {
				continue; // tremor rides the floor only
			}
			float u2 = clamp(u - 0.2, 0.0, 1.0);
			band = max(band, 0.7 * max(1.0 - smoothstep(1.2, 2.4, abs(d - ping_a[i].w * u2) / fwp), 0.2 * exp(-pow((d - ping_a[i].w * u2) / (fwp * 6.0), 2.0))));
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
		float kx = abs(fract(world.x / 2.0 + 0.5) - 0.5) * 2.0;
		float kz = abs(fract(world.z / 2.0 + 0.5) - 0.5) * 2.0;
		float steep = 1.0 - smoothstep(0.6, 0.85, abs(n.y));
		float gy = px_line(ky, fwidth(world.y), 0.5, 1.8) * steep;
		float gxz = 0.6 * max(px_line(kx, fwidth(world.x), 2.0, 1.8), px_line(kz, fwidth(world.z), 2.0, 1.8));
		cont = max(cont, max(gy, gxz) * 0.5);
	}

	vec3 map_col = line_color;
	if (mat_on > 0.5) {
		vec3 vp = (world - n * 0.25 + mat_offset) / mat_voxel;
		// the 3D texture is width = x, height = z (the rows of each layer), depth = y (one layer per height)
		vec3 uvw = clamp(vec3((vp.x + 0.5) / mat_dims.x, (vp.z + 0.5) / mat_dims.z, (vp.y + 0.5) / mat_dims.y), vec3(0.0), vec3(1.0));
		int mi = int(texture(mat_tex, uvw).r * 255.0 + 0.5);
		map_col = mat_col[clamp(mi, 0, 4)];
	}
	float mat_pat = 1.0;
	float mat_gain = 1.0;
	if (mat_on > 0.5) {
		vec3 vp2 = (world - n * 0.25 + mat_offset) / mat_voxel;
		vec3 uvw2 = clamp(vec3((vp2.x + 0.5) / mat_dims.x, (vp2.z + 0.5) / mat_dims.z, (vp2.y + 0.5) / mat_dims.y), vec3(0.0), vec3(1.0));
		int mj = clamp(int(texture(mat_tex, uvw2).r * 255.0 + 0.5), 0, 4);
		mat_gain = MAT_GAIN[mj];
		if (mj == 1) {
			mat_pat = 0.35 + 0.65 * step(0.45, fract(world.x * 2.1 + world.z * 3.3 + world.y * 2.7));    // dotted
		} else if (mj == 4) {
			mat_pat = 0.5 + 0.5 * step(0.5, fract(world.y * 2.0));                                        // courses
		}
	}
	vec3 col = map_col * lines * edge * mat_pat * mat_gain + map_col * sweep * 0.9 * mat_gain + map_col * cont * mat_pat + ring_col * ring;

	// Water (M9.3): it swallows the sonar, so a pool is a black hole in the picture, but a click or a call
	// outlines the whole waterline at once, so you can tell it is water and where it ends.
	float pool_ring = 0.0;
	float water_glow = 0.0;
	bool in_water = false;
	for (int p = 0; p < 4; p++) {
		if (p >= pool_n) {
			break;
		}
		vec4 pa = pool_a[p];
		float d = length(world.xz - pa.xz);
		bool inside = world.y < pa.y + 0.12 && d < pa.w - 0.03;
		if (inside) {
			in_water = true;
		}
		float band_w = 1.0 - smoothstep(0.03, 0.11, abs(d - pa.w));
		bool near_band = band_w > 0.0 && abs(world.y - pa.y) <= 0.3;
		if (!inside && !near_band) {
			continue;
		}
		vec2 gp = (pa.xz - grid_origin) / grid_size;
		float pvis = 0.0;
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
			pvis = max(pvis, clamp(vis * (1.0 - age / pulse_b[i].y) * 1.6, 0.0, 1.0));
		}
		if (near_band) {
			pool_ring = max(pool_ring, band_w * pvis);
		}
		if (inside) {
			// water swallows the sonar, but a pulse that reaches it sets slow cyan ripples travelling outward
			float rp = 0.5 + 0.5 * sin(d * 5.0 - now * 2.5);
			water_glow = max(water_glow, pvis * (0.2 + 0.8 * smoothstep(0.8, 0.96, rp)));
		}
	}
	if (in_water) {
		col = vec3(0.0);
	}
	col += water_col * pool_ring + water_col * water_glow * 0.85;
	ALBEDO = col;
	ALPHA = 1.0;
}
