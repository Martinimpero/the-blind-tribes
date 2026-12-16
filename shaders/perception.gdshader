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
uniform vec4 pool_a[64]; // x = centre x, y = water surface y, z = centre z, w = radius of the waterline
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
uniform vec3 water_col : source_color = vec3(0.1, 0.85, 1.0);

// ---- Textured sensory terrain -------------------------------------------------------------------------------------------
// Each material answers a pulse with its own PATTERN (not only its own colour), so the player reads what a surface is made of
// from its texture: grains (earth), layers (sediment), rough lumps and pits (soft rock), sharp facets (hard rock), blocks with
// mortar, cracks and chipped corners (masonry). Nothing is permanently visible: the texture exists only where a pulse reached
// (or memory remembers), it dissolves into patches as it fades, and it shimmers a little (imperfect, temporary, incomplete).
uniform float brightness = 0.9;  // the whole picture is a notch dimmer: a dark cave, not a lit screen
uniform float blind = 0.0;        // 1 = under water: no new sight; the map you know is kept only faintly and the sound rings remain
uniform float tex_on = 0.0;       // 1 = the textured look (a player setting while it is a prototype); 0 = the outline-only look

float h13(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}
vec3 h33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm3(vec3 p) {
	return vnoise(p) * 0.5 + vnoise(p * 2.03) * 0.3 + vnoise(p * 4.1) * 0.2;
}
// features smaller than ~2 pixels fade to their average instead of shimmering into noise
float detail_fade(float size, float aa) {
	return smoothstep(1.5, 4.0, size / aa);
}

// earth: granular soil, small bright grains over a soft dark body
float pat_earth(vec3 w, float aa) {
	float body = 0.5 + 0.18 * vnoise(w * 3.0);                        // an even body: no large dark patches
	float g = vnoise(w * 13.0) * 0.6 + vnoise(w * 29.0 + 7.3) * 0.55;
	float grains = smoothstep(0.52, 0.8, g);
	return clamp(mix(body + 0.15, body * 0.7 + grains * 0.85, detail_fade(0.07, aa)), 0.0, 1.0);
}

// sediment: horizontal strata of different brightness with dark seams and a fine horizontal grain
float pat_sediment(vec3 w, float aa) {
	float y = w.y * 3.0 + 2.2 * vnoise(vec3(w.x * 0.45, 0.0, w.z * 0.45)) + 0.1 * vnoise(w * 5.0);
	float id = floor(y);
	float f = fract(y);
	float tone = 0.5 + 0.45 * h13(vec3(id, 1.7, 4.1));
	float seam = smoothstep(0.0, 0.1, f) * (1.0 - smoothstep(0.9, 1.0, f));
	float grain = vnoise(vec3(w.x * 12.0, w.y * 38.0, w.z * 12.0));
	float fine = mix(1.0, 0.75 + 0.5 * grain, detail_fade(0.03, aa));
	return clamp(mix(0.55, tone * seam, detail_fade(0.12, aa)) * fine, 0.0, 1.0);
}

// soft rock: rough, irregular lumps with pits and veins, no straight lines
float pat_soft(vec3 w, float aa) {
	float lumps = smoothstep(0.3, 0.7, fbm3(w * 2.4));
	float pits = smoothstep(0.64, 0.76, vnoise(w * 8.5 + 3.1));
	float vein = 1.0 - smoothstep(0.0, 0.07, abs(vnoise(w * 4.6 + 9.0) - 0.5));
	float v = 0.42 + 0.4 * lumps - 0.18 * pits + 0.2 * vein;
	return clamp(mix(0.45, v, detail_fade(0.1, aa)), 0.0, 1.0);
}

// hard rock: large angular facets of flat tone with bright crisp ridges between them (a 3D voronoi)
float pat_hard(vec3 w, float aa) {
	vec3 p = w * 1.25;
	vec3 ip = floor(p);
	vec3 fp = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec3 cid = vec3(0.0);
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 r = g + h33(ip + g) - fp;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					cid = ip + g;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float facet = 0.1 + 0.62 * h13(cid + 11.0);
	float ridge = 1.0 - smoothstep(0.0, 0.08, edge);
	return clamp(mix(0.4, facet + ridge * 0.9, detail_fade(0.1, aa)), 0.0, 1.0);
}

// ancient masonry: individual blocks in running bond, dark mortar, hairline cracks, chipped corners, the odd missing block.
// On floors the same idea becomes flagstones.
float pat_masonry(vec3 w, vec3 n, float aa) {
	bool wall = abs(n.y) < 0.7;
	float ch = 0.5;
	float bw = 1.15;
	float v = wall ? w.y : w.z;
	float u = wall ? (abs(n.x) > abs(n.z) ? w.z : w.x) : w.x;
	float row = floor(v / ch);
	float off = (mod(row, 2.0) * 0.5 + h13(vec3(row, 3.0, 4.0)) * 0.35) * bw;
	float uu = (u + off) / bw;
	float col = floor(uu);
	vec2 f = vec2(fract(uu), fract(v / ch));
	float bh = h13(vec3(col, row, wall ? 1.0 : 2.0));
	float de = min(min(f.x, 1.0 - f.x) * bw, min(f.y, 1.0 - f.y) * ch);
	float chip = vnoise(w * 16.0) * (bh > 0.55 ? 1.0 : 0.25);
	float mw = 0.045 + 0.03 * chip;                                    // clear mortar joints between the blocks
	float mortar = 1.0 - smoothstep(mw, mw + 0.02, de);
	float bevel = smoothstep(mw, mw + 0.12, de) * (1.0 - smoothstep(mw + 0.12, mw + 0.3, de)) * 0.18;   // a lit edge on each block
	float ridged = 1.0 - abs(vnoise(vec3(f * vec2(7.0, 4.0), bh * 17.0)) * 2.0 - 1.0);
	float crack = smoothstep(0.955, 0.99, ridged) * step(0.62, bh);
	float face = 0.68 + 0.25 * bh + 0.1 * (vnoise(w * 9.0) - 0.5) + bevel;   // each block its own tone, never black
	float v_out = face * (1.0 - 0.6 * crack) * (1.0 - mortar * 0.88);
	return clamp(mix(0.55, v_out, detail_fade(0.07, aa)), 0.0, 1.0);
}

float mat_pattern(int m, vec3 w, vec3 n, float aa) {
	if (m == 0) {
		return pat_earth(w, aa);
	} else if (m == 1) {
		return pat_sediment(w, aa);
	} else if (m == 2) {
		return pat_soft(w, aa);
	} else if (m == 3) {
		return pat_hard(w, aa);
	}
	return pat_masonry(w, n, aa);
}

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
	float tex_fill = lines;       // how strongly the surface texture is sensed here (see pat_* above)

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
		// the texture is sharpest right behind the sonar front, weaker far from the source, and gone quickly: it is a flash of touch,
		// not a lit surface
		float prox = 1.0 - clamp(dist_o / max(pulse_a[i].w, 0.001), 0.0, 1.0);
		float behind = exp(-(front - dist_o) * 0.9);
		tex_fill = max(tex_fill, vis * pow(fade, 1.3) * (0.4 + 0.6 * prox) * (0.5 + 0.5 * behind));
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
				tex_fill = max(tex_fill, m * 0.8);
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
	int mj = 2;
	float mat_dom = 1.0;          // how clearly one material owns this spot (1 = deep inside it, 0.5 = on a border)
	float blend_gain = 1.0;
	if (mat_on > 0.5) {
		// Materials blend: the lookup is bent by a slow noise (so a border wanders like a real seam instead of following the voxel grid)
		// and the colour and loudness are interpolated between the 8 surrounding voxels (a soft transition, never a hard square).
		vec3 jit = (vec3(vnoise(world * 1.3), vnoise(world * 1.3 + vec3(13.1, 3.7, 8.9)), vnoise(world * 1.3 + vec3(27.3, 9.1, 1.7))) - 0.5) * 2.2;
		vec3 vp = (world - n * 0.25 + mat_offset) / mat_voxel + jit;
		vec3 base = floor(vp);
		vec3 f = fract(vp);
		f = f * f * (3.0 - 2.0 * f);
		ivec3 tdim = ivec3(int(mat_dims.x), int(mat_dims.z), int(mat_dims.y));     // the 3D texture is width = x, height = z, depth = y
		vec3 csum = vec3(0.0);
		float gsum = 0.0;
		float wm[5] = float[5](0.0, 0.0, 0.0, 0.0, 0.0);
		for (int c = 0; c < 8; c++) {
			ivec3 o = ivec3(c & 1, (c >> 1) & 1, (c >> 2) & 1);
			ivec3 q = ivec3(base) + o;
			ivec3 tc = clamp(ivec3(q.x, q.z, q.y), ivec3(0), tdim - ivec3(1));
			int m = clamp(int(texelFetch(mat_tex, tc, 0).r * 255.0 + 0.5), 0, 4);
			float w = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y) * (o.z == 1 ? f.z : 1.0 - f.z);
			csum += mat_col[m] * w;
			gsum += MAT_GAIN[m] * w;
			wm[m] += w;
		}
		float best = -1.0;
		for (int k = 0; k < 5; k++) {
			if (wm[k] > best) {
				best = wm[k];
				mj = k;
			}
		}
		map_col = csum;
		blend_gain = gsum;
		mat_dom = best;
	}
	float mat_pat = 1.0;
	float mat_gain = 1.0;
	float surf = 0.0;
	if (mat_on > 0.5) {
		mat_gain = blend_gain;
		if (tex_on > 0.5) {
			if (tex_fill > 0.02) {
				float aa = max(fwidth(world.x) + fwidth(world.y) + fwidth(world.z), 0.00001);
				float pat = mat_pattern(mj, world, n, aa);
				// where the sensing is weak the texture comes in patches; the patches are fixed in the world (static, never animated:
				// the same spot always dissolves first), so only the sonar front and its fade change over time
				float gate = (vnoise(world * 2.4) * 0.7 + vnoise(world * 7.0 + vec3(5.2, 1.3, 9.1)) * 0.3) * 0.1;   // nearly no holes: the picture fades with time and distance, it does not break into dark patches
				float show = smoothstep(gate, gate + 0.18, clamp(tex_fill, 0.0, 1.0));
				surf = show * mix(mj == 4 ? 0.12 : 0.3, pat, mj == 4 ? 0.9 : 0.5) * smoothstep(0.3, 0.7, mat_dom);       // the texture fades where two materials meet     // a calmer texture: less contrast between its light and dark
			}
		} else if (mj == 1) {
			mat_pat = 0.35 + 0.65 * step(0.45, fract(world.x * 2.1 + world.z * 3.3 + world.y * 2.7));    // dotted
		} else if (mj == 4) {
			mat_pat = 0.5 + 0.5 * step(0.5, fract(world.y * 2.0));                                        // courses
		}
	}
	vec3 col;
	if (tex_on > 0.5 && mat_on > 0.5) {
		// the outline (silhouette and creases) stays strong; the texture fills the surface inside it; contour lines are fainter
		col = map_col * (lines * edge * 1.1 + surf * 0.42) * mat_gain + map_col * sweep * 0.9 * mat_gain + ring_col * ring;   // no contour / grid lines: texture and outline only
	} else if (tex_on > 0.5) {
		col = map_col * lines * edge * mat_gain + map_col * sweep * 0.9 * mat_gain + ring_col * ring;     // textured look on a map without materials: outline only, no grid
	} else {
		col = map_col * lines * edge * mat_pat * mat_gain + map_col * sweep * 0.9 * mat_gain + map_col * cont * mat_pat + ring_col * ring;
	}

	// Water (M9.3): it swallows the sonar, so a pool is a black hole in the picture, but a click or a call
	// outlines the whole waterline at once, so you can tell it is water and where it ends.
	float pool_ring = 0.0;
	float water_glow = 0.0;
	bool in_water = false;
	for (int p = 0; p < 64; p++) {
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
			float rp = 0.5 + 0.5 * sin(d * 5.0 - now * 2.5 + 2.2 * vnoise(vec3(world.xz * 1.3, 0.0)) + 0.6 * sin(world.x * 3.1));
			water_glow = max(water_glow, pvis * (0.2 + 0.8 * smoothstep(0.8, 0.96, rp)));
		}
	}
	if (in_water) {
		col = vec3(0.0);
	}
	col += water_col * pool_ring + water_col * water_glow * 0.85;
	// under water: no sight at all (the map was forgotten when you went under), only the hearing rings over a dim, drifting blue that says "water"
	vec3 under_col = ring_col * ring * 0.7 + water_col * 0.09 * (0.55 + 0.45 * vnoise(vec3(world.xz * 0.7, now * 0.35)));
	col = mix(col, under_col, blind);
	ALBEDO = col * brightness;
	ALPHA = 1.0;
}
