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
