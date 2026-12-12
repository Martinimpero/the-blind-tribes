# Editable terrain prototype (freeform digging foundation)

Direction (owner, confirmed): freeform digging through suitable terrain. This is a small technical
prototype in `terrain/`; it is NOT wired into the playable cave and no player-facing digging exists.

## Architecture
1. **Data**, `TerrainVolume`: signed-distance density grid (0.5 m cells) + a material per sample
   (earth, sediment, soft rock, hard rock, masonry; provisional). Carving is `density = min(density, sdf)`,
   allowed only if the tool's power >= the material's hardness (earth/sediment 1, soft rock 2, hard rock and masonry 99).
2. **Systems**, `TerrainWorld`: 16-cell chunks, one mesh + one trimesh collision body (layer 1, like cave walls) per chunk.
   `dig_sphere` / `dig_capsule` edit the data, mark only the touched chunks dirty, rebuild them and emit `terrain_changed(aabb)`.
   Navigation / AI / sound propagation are meant to subscribe to that signal and re-read the data
   (`TerrainVolume.reachable`, `is_empty_at` are the examples; the existing cave graph is not yet connected).
3. **Presentation**, `TerrainMesher`: surface nets (smooth) and a blocky mesher kept for comparison. Marching cubes and dual contouring were not built.
`TerrainGenerator` makes a seeded logical layout (rooms, tunnels) and carves it with the same calls digging uses.

## Measured (headless, this PC, 40 x 16 x 40 m world, 12k triangles)
| | surface nets | blocky |
|---|---|---|
| whole-world meshing | 155 ms | 409 ms |
| triangles | 12,204 | 12,204 (equal by construction) |
Dig of a 7 m tunnel: 4 of 32 chunks rebuilt, 20 ms. Small dig: 2 chunks, 6 ms (GDScript, single thread, synchronous).
Decision: surface nets (organic, faster here). Marching cubes / dual contouring not compared.

## Known limits
- One surface-nets pinch (an edge shared by 4 triangles, 0.07 m long) exists in the seed-42 world; no cracks.
- GDScript meshing is fine at this size; a large world needs threaded rebuilds or a GDExtension.
- Not done: multiplayer sync of terrain edits (host would apply edits and send them reliably), predator/prey path-finding on the volume, sound and tremor propagation on the volume, a visual check by a person.
- Try it: open `res://terrain/terrain_proto.tscn` (left click digs, right click digs hard rock, M mesher, R new seed).
- Tests: `tests/run_terrain_test.ps1` (23 checks).

## Multiplayer sync (`terrain/terrain_sync.gd`)
Host authoritative; the network carries edits, not terrain. Seed + ordered edit log rebuild identical terrain on any peer.
Client sends a dig *request* (reliable); host validates (client radius <= 2 m, power <= 2 so no hard-rock tool, inside the world,
finite numbers, 8 edits/s token bucket, optional `reach_check(peer, pos)` hook for "is the player close enough") and broadcasts a numbered
reliable edit; late join and gap recovery resend seed + log. Tested by `tests/run_terrain_net_test.ps1` (two processes, 100 ms and 0 ms):
late join gets earlier edits, valid client dig round-trips, 4 kinds of abusive request rejected, a 40-dig flood is capped, and host and client
volume checksums are identical after every edit and at the end.
Not done: client-side prediction of its own dig (it appears after one round trip), the reach check is not wired to a player (no players in this scene),
terrain is not yet in the playable game, creatures do not path over it, and no packet loss test (ENet reliable channel only).

## Navigation on terrain (`terrain/terrain_nav.gd`, `terrain_creature.gd`)
Built from the volume data, not from meshes or the cave grid. A node is a standing spot: an empty sample with solid ground right below and
head room above (small creature 0.5 m, big creature 1.5 m; same split as the cave's crawlspace rule). Moves: 8 lateral neighbours, +-1 sample
(0.5 m) up or down, no corner cutting. `path_points(a, b, big)` has the same contract as `Cave.path_points` (a sealed goal ends at the nearest
reachable point), so a brain can use either. It subscribes to `terrain_changed` and re-evaluates only the samples around the dig.
Measured: full build 350 ms for a 40x16x40 m world; update after a dig 8-11 ms (GDScript). Incremental update gives the same node counts as a full rebuild.
Shown by tests: a creature stuck at a wall re-plans by itself the moment a crawl tunnel is dug and walks through; a big creature still cannot
use that tunnel and can after it is widened; seeds 42/1/2/3: small creatures reach every generated room.
The generator was changed so this is possible (rooms on near-level floors, tunnels meeting the floors): the first version made steep tunnels
that nothing could walk. About 30% of tunnels are crawl-size, so the big creature reaches only 2-4 of 6 rooms. That is a design question (the
predator should probably be able to reach most of the cave).
Found on the way: surface nets had a winding bug when a sample's density is exactly 0 (flat floors); fixed and covered by the floor-ray test.
Not done: the real PredatorBrain/PreyBrain still use `Cave.path_points` (swapping them is the integration step); no line-of-sight/steering over
the volume; no climbing, falling or swimming; the nav is host-only in the net test (clients do not need it).

## Sound and tremor on terrain (`terrain/terrain_acoustics.gd`)
Same formula and result shape as `Propagation.evaluate` (`s = clamp(1 - d_eff / (R * k), 0, 1)`), so a SensoryBus could use either provider.
- **Air**: line of sight is a ray marched through the density data (agrees with the physics ray on 320 of 321 random pairs in a generated cave).
  If blocked, the route is an A* over empty samples, string-pulled, so the length is the real detour; d_eff = length x 1.3 (the existing
  `occluded_path_mult`), direction = the opening the sound comes through. A sealed pocket gets silence, not a leak through rock.
- **Ground**: tremor follows ground that physically connects (the walkable graph of `TerrainNav`), each step weighted by the material under the
  feet: stone 1.0, soft rock 1.25, earth 1.5, soil/sediment 2.5 (the cave's multipliers). Soil vs stone over the same corridor measured x2.50.
  No ground connection = INF = no tremor.
- **Reacts to digging**: on `terrain_changed` the route cache is dropped and the ground graph re-synced around the dig. Test: two sealed pockets are
  silent; dig an L-shaped corridor and the sound arrives from the corridor's direction, with strength from the new route length (27.8 m vs 21.2 m straight).
- Measured (GDScript, 40x16x40 m world): air route query about 17-21 ms (cached per cell pair), ground query small. Not optimised.
Not done / differences from the cave: the random tremor direction blur is not applied here; tremor goes only along walkable ground (not through rock,
not up walls); the cave's hand-placed zones and their materials are replaced by the per-sample material; SensoryBus and the creature brains still
use `Propagation` + `Cave`, so none of this is audible in the game yet. Wiring both brains and the bus to a terrain provider is the next integration step.

## The game on generated terrain (`terrain/terrain_cave.gd`, `--terrain[=SEED]`)
`TerrainCave` exposes the same interface as `scripts/cave.gd`, so the predator and prey brains, Propagation, Food, StartChamber, the pulse renderer
and the bots run on it unchanged. The generated flat floor is shifted onto y = 0; the 2D grid the renderer and AI read is a projection of the volume
(a column is open when TerrainNav has a standing node there, big or small). Game-mode generator: 8 rooms on one floor level, the 3.8 m start chamber
is a leaf joined by ONE 0.7 m crawl tunnel (big creatures cannot enter: the refuge), all other tunnels 2 m, three crawl-only niches for hiding prey,
den = farthest room, test exit = next farthest. `Propagation` asks the cave for `ground_d_eff` when it has one. Both peers must pass the same seed.
Off by default; the handcrafted cave and its 85 tests are untouched (85/85, 53 terrain checks, terrain net test and the original net test all still pass).
Status: it starts and runs with two peers over the 100 ms link, the predator hunts and injures players there, and bots catch prey; **no bot session has
been won on a generated cave yet** (two 420 s runs, seed 1: 0/2 food). The stalls seen so far are in bot logic written for the handcrafted map (it drops and
re-picks the carcass in a loop, or fails to start crawling for a push, close to the start tunnel). Nobody has looked at the generated cave on screen or played it.
Also: this world is only 50 x 50 m, so the predator patrols close to the start tunnel at all times (a design/scale question, not a bug).

## Bot sessions and rendering on generated terrain

- Two-bot sessions at 100 ms simulated latency win on seeds 1, 2 and 3 (58 / 76 / 112 s). After the
  nearest-node shell search the air path costs ~0.2 ms per call (was ~13 ms), so the sim runs at real time.
- Visual check (`tests/shots3.gd`, seed 1, screenshots `docs/report_assets/t1..t7`): the pulse visibility
  mask is correct (157 of 182 open cells within 3 m seen from the start chamber). The problem was the
  shader: lines are depth-crease edges, and smooth surface-nets rock has no creases, so calls revealed
  almost nothing. Fix: `contour` uniform (on only for terrain caves) adds sonar contour rings, iso-distance
  lines from the pulse origin that wrap over the surface and show its shape. The handcrafted cave is unchanged.
- Calls have a cooldown; a screenshot taken too soon after a previous call shows nothing (not a bug).

## Prey stuck on generated terrain (fixed)
Prey walked by a straight-line shortcut checked with a ray at 0.2 m, and refused any step into a cell the
walkable grid marks closed. On smooth rock the ray passes wall corners the grid does not contain, so prey froze
mid-room. `tests/prey_route_test.gd` (every trip between feeding spots, flee nodes and crevices): 168 / 264 trips
failed on seed 1 before (161 and 158 on seeds 2 and 3, counted after a partial fix), 0 / 264 on all three seeds
now. Prey on terrain follow the navigation path (as the predator does); the handcrafted cave is unchanged apart
from a slide-along-the-wall fallback when a step is blocked.

## M3 groundwork: terrain inside the playable game (2026-12-09)
No digging input exists; this is plumbing and measurements, behind the generated cave only.
- **Sync wired in**: `main.gd` adds a `TerrainSync` (host authoritative) to a generated-cave session and `adopt()`s the `TerrainCave` world, so both peers
  rebuild the same terrain from the seed and the network carries only edits. A guest asks the host for any edit it missed while its world was loading
  (`_c_catchup`). The host's reach check refuses a guest dig farther than 4 m from that guest's player.
  Test: `tests/run_terrain_game_test.ps1` (two instances through the lobby: host digs a wide tunnel into the start chamber, guest digs near and far,
  checksums equal after every edit, nav sees the tunnel on both peers, nav update 35 ms).
- **Creatures on edited terrain**: the real predator cannot enter the start chamber (crawl tunnel only; closest 8.1 m in 20 s); after a 2 m tunnel is dug
  it walks in (closest 0.1 m). `tests/terrain_creature_test.tscn`. Consequence for design: digging can destroy the start chamber's refuge.
  Creatures still move on the flat y = 0 grid, so only floor-level digging works for them; vertical routes need the later traversal work.
- **Collision smoothing only for generated rock**: the jitter fix smooths the collision mesh, but chunks touched by an edit keep the raw mesh. With smoothing a
  1.4 m dug tunnel jammed a body at a bend (a 2 cm perturbation was enough), so a dug passage must stay as passable as it was dug (`TerrainWorld.dug`).
- **Tunnel size probe** (`tests/tunnel_probe.tscn`, real player controller, round tunnel carved into solid rock, 3 m flat run then a 6 m incline;
  `stand/crawl`, X = did not get through in 14 s):

| angle | r 0.35 | r 0.45 | r 0.55 | r 0.70 | r 0.85 | r 1.0 |
|---|---|---|---|---|---|---|
| 0 | X / X | X / ok | ok / ok | ok / ok | | |
| 10 | X / X | X / X | X / X | ok / ok | | |
| 15 | | | | X (stand) | | |
| 20 | X / X | X / X | X / X | X / X | ok (stand) | ok (stand) |
| 30 | X / X | X / X | X / X | X / X | | X (stand, also X at r 1.4) |
| 40-50 | X | X | X | X | | X (r 1.4) |

  Reading: a level tunnel needs radius >= 0.55 (crawling alone: 0.45). Climbing needs a wider tunnel the steeper it is (0.7 up to 10 deg, 0.85 up to 20 deg) and
  a plain round tunnel cannot be climbed at 30 deg at all: its floor is a V trough, so the sideways tilt adds to the slope and exceeds the controller's 40 deg floor limit.
  So steep excavation needs a flatter dug floor profile or a real climbing mode (the planned steep-surface traversal), not just a bigger radius.

## M4: digging (first version, 2026-12-09)
Hold **R** (lead-approved control map, M4.1; left mouse is melee and never digs) to claw at rock where you look, any direction.
- A bite is a capsule from the body to the surface point (so digging up or down leaves a walkable ramp), radius 0.65 m, one per 0.6 s x material hardness (earth, sediment 1; soft rock 2). Claws have power 2: hard rock cannot be dug and the HUD says so. Material is read from the solid sample nearest the bite point (empty samples also carry a material).
- Requests go through `TerrainSync` (host validates; both peers apply). Each bite also emits a `DIG` sensory event: dull and short-range in earth, sharp and farther in soft rock (radii and the placeholder sounds are provisional).
- Steep floors: inside dug terrain the player's floor limit is 70 degrees (generated rock keeps 40), because a round dug tunnel has a V floor that adds sideways tilt (see the tunnel probe). `TerrainWorld.is_dug_near` tracks dug 1 m cells.
- Tests: `tests/dig_test.tscn` (solo: bites, terrain removed, sounds, navigation update, then digs up at 35 degrees and climbs 1.4 m until hard rock stops it). Two-player dig requests: `run_terrain_game_test.ps1`.
- Not done: dig performance target, client-side prediction of its own bite (appears after one round trip), a distinct control scheme, creatures moving up and down dug slopes (they still walk on the flat grid), cave-ins (unscheduled).
- Tuning (this pass): bite every 0.6 s in earth (1.2 s in soft rock), so a tunnel grows about 0.8 m/s in earth; the owner wants digging to "take a while and make noise" (C3). Measured per bite on this PC (GDScript, synchronous): chunk rebuild about 13 ms for 2 chunks (up to 30 ms for 4) plus navigation update 7-11 ms, avg 32 ms, worst 44 ms. Performance target set in `dig_test`: avg under 45 ms and worst under 80 ms per bite. A bite is a visible hitch (about 2 frames) on the peer doing the rebuild; threaded rebuilds are the next step if that is felt.
- Profile of continuous digging (M4.3, `tests/dig_profile.tscn`, headless, 11 bites over 40 s, this PC): per bite total about 37 ms avg, 44 ms p95. Breakdown: surface-nets mesher 21.5 ms (58%), terrain_changed listeners 12 ms (nav 9.9 ms, 27%), collision trimesh shape 2.5 ms (7%), mesh build 0.9 ms, carve 0.3 ms, collision smoothing 0 (dug chunks are raw). Frames: idle p95 16 ms; while digging every bite is one hitch of 35-63 ms (11 frames over 33 ms in 5100). The guest pays the same cost (same `_apply`): mesher 37 ms and listeners 42 ms for a 0.8 m sphere in the two-peer test; its own dig shows up 22 ms after the request on localhost, plus that hitch. Mesher and navigation are the two costs worth attacking; the mesher is pure computation on the volume (thread-able), navigation mutates AStar3D (not thread-safe, so it should be time-sliced instead).
- Budgeted rebuild (M4.3 fix, 2026-12-09): in the game (`TerrainCave` sets `terrain.budgeted = true`) an edit only carves the data, marks chunks dirty and returns. `TerrainWorld._process` then rebuilds ONE dirty chunk per frame and runs queued jobs while under `WORK_BUDGET_MS` (4 ms); `TerrainNav` refreshes its region in 3-sample z slabs as such jobs and emits `nav_updated` after the last slab. Tests and tools keep the synchronous path (budgeted off); `flush()` finishes everything, `pending()` says what is left. Measured with `tests/dig_profile.tscn` (40 s of continuous digging, 11 bites): worst frame while digging 63 ms -> 22 ms, frames over 33 ms 11 -> 0, worst single frame of dig work 10 ms; total work per bite is unchanged (about 32 ms) but spread over several frames (mesher 18.6, collision 2.2, mesh 0.8, navigation and other jobs 10.4). Trade-off: collision and navigation of a bite catch up a few frames later (the dug space is walkable about 4 to 10 frames after the bite). Next step only if still felt: mesher on a worker thread.
- Dig feedback by material (M4.4, `tests/dig_sense_test.tscn`; radii air/ground in m, provisional): earth 5/10 (muffled low scrape), sediment 6/8 (granular grains), soft rock 12/22 (sharp cracks), failed strike on hard rock or masonry 11/16 (hard ring, one per 0.8 s while R is held, no terrain edit). The predator hears all of it through the ordinary `Propagation.evaluate` path as tribe events: there is no digging special case (tested: perceived at 4 m, a faint sediment dig at 40 m is not). Sounds are generated placeholders (`SoundBank`), distinct by zero-crossing rate and RMS. Opening a tunnel changes how sound travels because acoustics and navigation are re-synced after each edit (see the M3 tests).
- Where the predator fits (refuge check, `tests/predator_fit_test.tscn`): the predator's body is now data (`Tuning.predator_body_height` 1.5 m, `predator_body_width` 1.0 m, provisional) and the big navigation class tests it against the real surface (`TerrainNav._predator_fits`: floor-to-ceiling distance and the open span across the node at torso height, from the interpolated density zero crossings), after the old whole-sample prefilter. Before this, 3 empty samples could be only 1.0 m of real height (a 0.55 m radius tunnel passed, 0.65 did not) and width was never checked (a tall 0.6 m slit passed). Now, for a round tunnel at floor level: the predator needs a radius of 0.80 m (1.6 m wide), monotonic above that; small creatures pass from 0.35 m. **A single player bite (radius 0.65) is predator-proof; a second pass or a wider bite is needed to let the predator in.** The generated cave keeps the same room connectivity as before (seeds 1-6: identical rooms reachable; 4% fewer big nodes, away from walls). Creature, terrain (53), two-peer and net tests pass.
- Simultaneous digging (`tests/run_dig_race_test.ps1`, two headless instances): host and guest each request 24 bites (one per 0.2 s) around the guest player, aimed at the nearest wall within the 4 m reach, and the host cuts a capsule across a chunk border. Passes (3 of 3 runs): all 48 edits reach both peers, no bite refused, 48 guest checksum reports with no desync, the two final terrains have the same checksum, all queued work finishes, worst frame of dig work about 12 ms on each peer (budget 4 ms; one chunk rebuild is about 10 ms). Not covered: simulated network latency, and more than two peers.
- World edge (found 2026-12-09, `tests/dig_bounds_test.tscn`): nothing used to stop a dig (or a hostile client request inside the volume's bounds) from carving the outermost samples, which opens the cave to the void; the test showed 2146 empty samples in the outer shell after carving through all faces. Fix: `TerrainVolume.SHELL` = 2 samples (1 m); `TerrainWorld.dig_sphere/dig_capsule` pass it to the carve calls, so player and network edits never touch it. Generation passes 0 and its output is unchanged (checksums for seeds 1, 2, 3, 42 identical before and after, and its shell was already closed). Also: `tests/run_dig_race_test.ps1 -Latency N` plays the two-player simultaneous dig under simulated delay (passes at 100, 250 and 400 ms; the host now waits longer at the end so a delayed guest finishes first).

## M7: cave styles

The cave style is a function of the seed (`TerrainGenerator.profile_for(seed)`, `(seed - 1) mod 4`), so every peer builds the same cave from the seed alone. Seed 1 is the classic cave and generates exactly as before.

| Style | Seeds | World | Rooms | What is different |
|---|---|---|---|---|
| classic | 1, 5, 9 ... | 50 x 50 m | 8 | the original algorithm, unchanged |
| warren | 2, 6, 10 ... | 60 x 60 m | 10 | many small rooms, winding tunnels, 3 loops, softer rock |
| caverns | 3, 7, 11 ... | 65 x 65 m | 7 | a few very big rooms (radius 4.6 to 6 m) with rock pillars, wide halls, harder rock |
| galleries | 4, 8, 12 ... | 70 x 50 m | 8 | long gallery rooms and lobed rooms, three-bend tunnels, harder rock |

Rules every style keeps (checked by `tests/cave_styles_test` over 20 seeds and `tests/cave_markers_test` over 12):
- the start chamber is a leaf joined to the rest only by one crawl tunnel (the predator cannot enter), and no other tunnel passes within a body width of it;
- every room is an open spot inside the world and every room is reachable for small creatures;
- the predator reaches every non-refuge room from its den;
- one **refuge** room per non-classic cave: a leaf room whose only passage is a 0.55 to 0.65 m crawl tunnel (the predator cannot follow). It is never the den or the exit beacon;
- every marker (spawns, deposit, feeding spots, flee nodes, hiding crevices, predator waypoints) is on open ground; the predator waypoints are on ground the big class can stand on.

`TerrainCave` reads the world size from the style (`GW`, `GH` are now per-cave), and the perception renderer already read them from the cave. `TerrainVolume.fill_cylinder` makes the pillars. Generation cost is 0.7 s (classic) to 1.2 s (caverns).

The tunnel out of the start chamber is always straight (carcasses are pushed through it and jam on bends) and never leads into the refuge. Hiding pockets in the new styles are kept only if their marked spot has standing room. Classic seeds (1, 5, 9 ...) generate byte-identical terrain to before M7.

Bot sessions in the new styles are not validated: of 11 sessions on seeds 2, 3, 4, 6, 7, 8 and 10, one was won (seed 3). Most recent runs on seeds 6, 8 and 10 end with the predator killing the bots in 45 to 112 s. Classic seed 1 also fails some sessions (best-of-3 is needed), so these results say little about human play.

## M8.1: clinging to walls and ceilings

V toggles clinging (`PlayerController._cling_step`). It grabs the nearest rock surface within 1.1 m (rays in eight directions from the body), and from then on the body's up vector is the surface normal: movement, mouse yaw and the camera all use it. Each tick it picks the surface to follow: a wall ahead that turns away from the current up (inside corner), else the surface under the feet, else the face beyond the edge (outside corner); with none in reach the grip is lost. The up vector follows the surface at 6 per second, so corners are taken in a smooth turn, and the camera eases over for 0.4 s after grabbing or letting go. Speed is 0.6 of the current mode. Letting go keeps the body's centre in place (so a ceiling drop starts where you hung) and resets the up vector. Collision uses the normal CharacterBody3D with `up_direction` set to the surface normal and a floor angle of 100 degrees.

Test: `tests/climb_test` (all eight wall directions of the start chamber, `CLIMB_YAW=0..7`): grab, climb up the wall, reach the ceiling (up.y below -0.4), never inside rock, let go, fall to the floor.

M8.3 (network): the guest's state packet carries the clinging flag, the up vector and the facing; the host applies them to its copy of the guest (the position check offsets along the up vector, so a ceiling step is not mistaken for a wall crossing) and the snapshot carries the same three values for every player, which the other side eases into (`PlayerController.apply_net_orientation`). Test: `tests/run_net_cling_test.ps1` (two instances; each side watches the other climb to the ceiling and let go; no position corrections).

M8.4 (sound): a clinging player who moves emits `player_cling` events (`Type.CLING`, own claw-scrape sound, every 0.55 s, radii 4 m in the air and 9 m through the rock; PROVISIONAL) in place of footsteps; hanging still only breathes. The predator hears it through `Propagation` like everything else (no special case). Test: `tests/cling_sense_test`.

M8.5 (gliding): hold G in the air. The fall slows to a steady sink (1.6 m/s level; looking down dives to 4 m/s and faster forward, looking up flares to 1 m/s and slower) and the horizontal speed heads to 5.5 m/s along the facing (A/D strafe at half, S brakes). There is no lift: vertical speed is never positive, so a glide can only trade height for distance and there is no free flight. It does nothing on the floor, is refused while clinging, carrying or pushing, ends on landing, and makes `player_glide` wind events (air only, 5 m, no footsteps). The flag travels in the state packet (bit 128) for the host's sound. Fixed on the way: the guest's movement-mode bits were being read wrong whenever the clinging bit was set. Test: `tests/glide_test` (a 4 m drop lasts 0.87 s in free fall and 2.4 s gliding, carrying 3.5 m forward, never above the drop point).

Still open in M8: creatures cannot cling or glide (players only), and digging while clinging or gliding is untested. All the M8 numbers and keys (V, G) are first guesses that nobody has tried by hand.

Camera while clinging (jitter fix): the clinging camera first followed the raw physics position and basis, so at 240 frames per second half the frames showed the same picture as the one before (60 physics ticks a second) and the view stuttered. It now interpolates the body position and the up vector between ticks like the floor camera, while mouse turning stays instant. `tests/cling_camera_test` counts identical consecutive frames (50 % before, 0 % after).

## M9.1: prey respawn

`scripts/prey_director.gd` (host only, added to the world by `main.gd` in the generated-cave game): when fewer than `prey_target` (3) prey are alive, one new prey appears `prey_respawn_s` (90 s, PROVISIONAL) after the population dropped, and again after each new one, until it is back at the target. It appears at the feeding spot farthest from every living player, never closer than `prey_respawn_min_dist` (12 m), never in the start chamber and never where another prey already feeds; if no spot qualifies it looks again after 5 s. The new prey is an ordinary `PreyBrain`. The guest is told with a reliable message (`NetSync.prey_added` / `_h_prey_spawn`) carrying the entity id and the feeding spot, so both peers use the same id; the existing snapshot then moves it and `_h_entity_gone` removes it when caught. All three numbers are in `Tuning` ("Prey respawn"). Tests: `tests/prey_respawn_test` (population returns and stops at the target, timing, distance rule, unique ids) and `tests/run_net_respawn_test.ps1` (the guest sees the drop and the replacements with the host's ids, on open ground).

Not covered: a guest who joins after prey have respawned (the lobby starts both peers together, so this cannot happen today), and whether 90 s is the right pace: it has never been played.

## M9.2: crickets (ambient creatures)

`scripts/cricket.gd`: six harmless cave crickets (`Tuning` "Crickets", all PROVISIONAL), host only, placed at random feeding spots outside the start chamber. A calm cricket chirps every 2.5 to 5.5 s as an ordinary AMBIENT event (`ambient_cricket`, signature CRICKET, own sound, 7 m through the air, no tremor, in the player's "ambience" volume group) and every 12 to 25 s hops 2 to 5 m to another open spot. It goes **silent** when it hears something loud within mid range (it uses the prey's hearing: a tribe member walking or running, a call, a dig, a lunge) for 8 s, and for 15 s when the predator is near. Silence is the gameplay: the crickets near you stop when you are loud, and the ones ahead of you stop when something is coming. Crickets have no body to catch, and the predator and the prey only react to tribe sounds, so neither reacts to them (no special case). The guest builds no cricket nodes: it hears the chirps as events, like the drip. Tests: `tests/cricket_test` (placement, chirps, hushing and recovery, predator silence, no reaction, hopping) and `tests/run_net_cricket_test.ps1` (the guest hears them, from open ground, and has no cricket nodes).

Not covered: the chirp sound and radius have never been heard by a person; the silence times are guesses; crickets do not yet react to digging through the world's chunks in any special way (a dig is just a loud event).

## M9.4: first feedback round (controls, sonar, demo level, sounds)

- **Controls moved** (the lead's tester asked): left mouse = melee, left mouse while running (Shift + moving) = lunge, **hold right mouse = dig** (R is free), Space = jump (4.2 m/s, about 0.9 m), **Space again within 0.6 s in the air next to a surface = cling** (nearest surface within 1.1 m), Space while clinging = let go without jumping, **hold Space while falling = glide**, dodge moved to Alt. V and G are gone. After a grab or a release, holding Space does not start a glide until Space has been let go. The follow-the-surface rays now prefer the surface that was grabbed, so a mid-air grab no longer lets go on the same tick. Tests: `tests/jump_test` (real input actions: jump height, glide, no cling on one press, double-press cling, Space lets go without jumping or gliding), `controls_test` updated.
- **Sonar and dug tunnels:** the renderer's per-click visibility grid only looked at the original floor row, so any dug ramp or raised or sunken tunnel stayed black while the parts at the old floor level lit up. `TerrainCave.sight_points(i, j, y)` now gives a sight point above the floor of every stretch of open air within 3 m of the listener's height, and the renderer uses it for generated caves. Test: `tests/sonar_dig_test` (a raised tunnel dug into rock: the old grid calls it closed, every column now has a visible sight point and the renderer marks it).
- **Demo level** (menu button, dev): classic, warren, caverns and galleries (seeds 1 to 4, generated exactly as in a game) in a 2 x 2 block with a 5 m rock wall between them and one corridor joining each neighbouring pair. No predator, prey, food, crickets or ambient sound; the whole level is outlined all the time (shader `reveal_all`: depth edges at full strength plus height contours every 0.5 m and a 2 m floor-plan grid). Keys 1 to 4 jump to a style's start chamber. It takes about 9 s to build (one-time). Test: `tests/demo_level_test`.
- **Crickets were inaudible:** their radius was 7 m and a quiet walk within mid range hushed them, so they were silent whenever the player was near. Now 16 m, +6 dB, only loud things (run, call, lunge, dig, the predator) hush them from mid range and a quiet walk only when almost on top of them, and the two nearest spots to the start always get a cricket.
- **Sounds:** the procedural sounds were all pure-sine beeps. Rebuilt from filtered noise and soft thumps (steps are pads and thuds, the sonar click is a dry tongue knock with a dark echo instead of a 1.3 kHz ping, the drip is a falling-water bloop, digging and clawing are scrapes and cracks, calls are breathy hoots, the growl is a rattling low voice), with a gentle low-pass and edge fades, and default volumes lowered (steps 0.55, voices 0.55, sonar 0.5). They are still synthesised placeholders: real recordings are the next step and need files (licence and download to be agreed).


## M9.3: water (PROVISIONAL)

Grotto pools. `TerrainCave._build_pools()` runs after the generator, from the seed alone (so both peers build the same
pools and the generator's own output is unchanged). `pool_count` (2) ordinary rooms, never the start, a refuge, the den
or the exit room, each get a small side chamber (radius 3 m, a 2 m wide tunnel from the room, kept clear of every other
room, tunnel and niche), and the chamber floor is dug into a smooth basin (depth `pool_depth` 1 m, radius 55% of the
chamber). A dark water disc sits at world y `pool_surface` (-0.15 m). The chamber is a dead end, so nothing the creatures need is under water.

* **Wading** (`water_depth` on the player, from `cave.water_depth_at`): over `wade_depth` the speed is ×0.8; over
  `swim_depth` (0.55 m) it is at most walking speed ×0.55, with no sprint and no jump.
* **Sound:** stepping in makes a splash (`player_splash`, radius 20 m air); moving in water makes `player_wade_*`
  events instead of footsteps (a creep, walk or run in water, so the predator's and prey's mode rules still apply);
  each pool has a quiet lap (`ambient_lap`, 9 m). All synthesised, none heard yet.
* **Digging:** `TerrainSync.protected_zones` (a cylinder per pool, radius + 1.2 m) refuses every edit that touches it
  on the host; the player sees "Water: you cannot dig here".
* Tests: `water_gen_test` (8 seeds: pools exist, basin dug, closed to path-finding, rim reachable, every room still
  reachable, same seed = same pools), `water_test` (depth, speeds, splash, no jump, dig refused).
* Not done: creatures do not swim or wade; no dedicated two-peer pool test; sonar look of the water not checked by eye.

## M9.5: creatures in water (PROVISIONAL)

The basin was never closed to creatures: its floor steps down by at most one sample, so path-finding has walkable nodes
at the bottom (only the standard-height row, `is_open`, sees the pool as closed). M9.5 makes that deliberate.
* **Cost:** `TerrainNav.water` (set from the pools before the nav is built) gives every node inside a waterline a
  weight of `pool_nav_weight` (4x), so routes go round a pool when the way round is not much longer, and wade through
  when it is.
* **Speed:** `predator_wade_mult` 0.7 and `prey_wade_mult` 0.6 while over a pool (`cave.in_pool`, by floor plan: creatures
  walk at y = 0).
* **Sound:** steps in a pool become `prey_wade` (air 5 m, ground 1 m) and `predator_wade` (air 13 m, ground 3 m): the
  predator is heard further through the air in water and less through the rock, so prey hear it coming sooner.
* Test: `creature_water_test`. Not done: prey do not hide in pools, creatures do not swim or avoid deep water
  differently, no behaviour that uses water on purpose (crossing to shake pursuit).

## M6: explored-area memory (PROVISIONAL, switchable prototype)

A simple per-player record of what you have already looked at, so a cave you have explored does not go back to
nothing between clicks.
* **What it stores:** per grid cell, the clock time you last saw it with your OWN click or call (`PerceptionRenderer._mem_image`,
  one float per cell, local to each peer so it is per player by construction). Other players' clicks never mark it.
  The cells are the ones the pulse could see (the same line-of-sight set as the pulse, after its one-cell dilation).
* **What it draws:** in remembered cells, the ordinary depth-edge outline at `memory_opacity` (0.32) fading to
  `memory_floor` (0.07) over `memory_fade_s` (150 s); a click is 1.0. It is not refreshed except by looking again.
* **After you leave:** a tunnel dug where you have not looked has no marked cells, so it stays black until you
  come and click there. The edge case: a wall removed inside a remembered area shows its new geometry in that area
  (the shader draws the current depth, not a snapshot).
* **Switch:** "Remember explored areas" in the audio panel (F4 in game, and the start menu), or F6 in game; saved with the
  audio settings (`AudioPrefs.get_flag("memory")`, default on).
* Test: `memory_test`. Not done: the other M6 items (cleaner contour lines, source distinction, audio refinement) need
  your call on what is wrong; memory is not shared between players; not judged by a person yet (the roadmap asks for a
  session before it becomes permanent).

## M9 Throwable stones (PROVISIONAL)

* G throws a stone along the view with a little loft (`PlayerController.throw_stone`, `SensoryBus.request_throw`). The host
  owns the pouch (`stone_pouch` 3, one found again every `stone_regain_s` 25 s) and the `stone_cooldown` 0.8 s, and refuses a
  throw that starts more than 3 m from the thrower or from a downed player.
* The stone is invisible (`scripts/thrown_stone.gd`, host only): a ballistic arc at `stone_speed` 13 m/s checked with a ray
  against the terrain each physics tick. First landing: a clack (`stone_impact`, 22 m in the air, 5 m through the ground) and
  a bounce; the second landing is `stone_second_clack` (0.5) as loud and ends it. In a pool it is a plop (`stone_splash`,
  14 m, no tremor) and stops.
* A landing is a WORLD-faction event with no source: the other player hears it as an ordinary direction cue, prey and
  crickets ignore it. The predator (`_on_stone`) walks over to look (Investigate) with no suspicion gain; one that is
  already hunting or attacking is not drawn away.
* Test: `stone_test`. Open: no on-screen count of stones left and no sound for an empty pouch; prey do not react to stones
  (they could bolt from a clack); stones do not hit creatures; pouch refill is a time rule, not found stones in the cave.

## M9 The burrower (PROVISIONAL)

* One per cave (`burrower_count`), host only (`scripts/burrower.gd`, spawned by `Main._spawn_burrower`; `BT_NO_BURROWER=1`
  turns it off for A/B runs). It starts inside diggable rock, at least `burrower_min_start_dist` (16 m) from the start chamber,
  chosen from the seed. The guest has no copy: it gets the tunnels as ordinary host-accepted terrain edits and hears the
  events.
* It feels only GROUND noise from the tribe (and a stone landing): footsteps, dragging, digging. A click or a call has no
  tremor and never draws it; noise from inside the start chamber is ignored. Strength is `1 - distance / (ground radius x
  burrower_k_ground)`, so a run is felt at about 18 m, a walk at 8 m, rock digging at 22 m, a creep at 3 m.
* It tunnels in a straight line at floor height (`BODY_Y` 1 m, radius `burrower_radius` 1 m) towards the latest tremor, steering
  up to 80 degrees round what it cannot enter. It digs with power 2 through the same `TerrainSync.request_dig` any tool uses,
  so hard rock stops it, pools and the start chamber (plus 2 m) are off limits, and its tunnels are walkable by every creature
  that fits (navigation rebuilds from the edits). Speed: 0.9 m/s in earth, 0.5 in soft rock, 1.6 in open air.
* Warning: each dig step is a heavy grind (`burrower_dig`, 10 m in the air, 30 m through the ground) every 0.9 s, so the
  tremor is the tell. With no new tremor for 15 s it goes dormant again.
* Attack: a standing player within 2 m (outside the start chamber): telegraph (`burrower_surge`, a loud crack, 1 s), then one
  hit on everything within 2 m, then 8 s of rest. A step or dodge out of range during the telegraph avoids it.
* Test: `burrower_test`. Open: it does not hunt the predator or prey; it does not return to hard-rock-free ground to pick
  a smarter route (greedy steering can stall at a wall, then it gives up after 3 s); one burrower per cave regardless of
  size; sound is synthesised only; it has not been tried by a person.
