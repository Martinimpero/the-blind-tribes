# Authored maps (Blender to terrain pipeline)

Status: pipeline and FOUR authored maps (the default set): The Cathedral, The Deep, The Warren, The Flooded Caverns.

## What it is

A map is modelled in Blender as plain closed meshes, then **baked** into the same data the cave generator produces: a signed
density sample and a material byte per 0.5 m sample (`TerrainVolume`). Nothing downstream knows the difference, so digging,
collision, navigation, hardness (masonry cannot be dug), sound propagation, the sonar and the textured sonar all work unchanged.
The generator is not replaced: procedural seeds still use it.

```
Blender meshes (art/maps/cathedral.blend, rebuilt by tools/blender/cathedral.py)
   -> tools/build_map.ps1  (headless Blender, about 10 s)
   -> maps/cathedral.btmap (about 145 KB: JSON header + zlib int8 density + material bytes)
   -> terrain/authored_map.gd (AuthoredMap.build) fills TerrainVolume + the TerrainGenerator fields (rooms, tunnels, niches)
```

Rebuild after editing a script: `./tools/build_map.ps1 -Name cathedral` (or deep, warren, flooded). Shared helpers live in `tools/blender/maplib.py`; `python tools/map_plan.py <name> <level>` draws a plan view of a baked map to check it (needs Blender; set `$env:BLENDER` if it is not under
`C:\Program Files\Blender Foundation`). The baked `.btmap` is committed, so nobody needs Blender to play or test.

## Authoring conventions

* Collection **Air**: closed meshes whose inside is open space (halls, tunnels, niches). The bake takes the union.
* Collection **Solid**: closed meshes added back into the air (pillars, galleries, stairs, rubble, a fallen column).
* One material slot per surface type, named `earth`, `sediment`, `soft_rock`, `hard_rock`, `masonry`. **Material identity survives
  voxelisation**: every rock sample takes the material of the nearest surface, so a masonry wall stays masonry (undiggable,
  purple on the sonar) while a collapsed bay painted `earth` can be dug out. Paint faces with `paint(object, material, test)`.
* Floors are flat at y = 2.0 in Blender (the game's standing row). The 3D axes are swapped: game (x, y, z) = Blender (x, z, y).
* The script also lists the rooms (position, radius, kind), tunnels (a, b, radius) and niches (hiding pockets). These are what the
  AI, spawns, markers, the den and the exit beacon are derived from, exactly as for generated caves.
* The bake decides inside/outside by the face normal and falls back to ray-crossing parity at edges (a plain normal test put
  holes below the floor next to tunnel end caps: found by the tests).

## Seeds and variation

`seed = 1000 * map id + variant`. Map 1 = the Cathedral, 2 = the Deep, 3 = the Warren, 4 = the Flooded Caverns. **Variant 0 is exactly as authored.** Any other variant (same on every
peer, from the seed) seals one or two of the four secret passages with earth plugs and drops up to six loose-earth mounds into
the halls. It never touches the nest, the crypts, the pillars, the galleries or the apse, and if a variation would cut any room
off from the nest it is discarded. So every variant is recognisably the same building (same landmarks) with different routes.
In the lobby: Map > "The Cathedral (authored)"; the Variant box then changes the variant.

## The Cathedral

80 m by 55 m, 16 m high. The nest (start) is a small chamber at the west end, joined by a crawl tunnel to the west crypt. Two crypts
flank a masonry antechamber that opens into the **nave**: two rows of seven pillars (an arcade) under a vault, with raised
galleries over both aisles (one broken: a gap in the south gallery, a stair up to the north one), a fallen column across the
floor, and rubble mounds to hide behind. The **crossing** has a transept to the north and south. East is the **apse**, a domed
round chamber with a ring of eight pillars and a hard-rock back wall (cannot be dug). Two chambers at the east corners (the
cloister: soft rock, the ossuary: earth) are reached by corridors from the transepts, with narrow secret passages from the apse
and back to the crypts. Collapsed bays in the nave walls are earth: the places to dig out of the building.

Verified automatically (`tests/cathedral_test`, `tests/cathedral_round_test`): all five materials exist, masonry is hardness 99
and the bay is diggable earth, floors are flat, every room is reachable by hiders and by the hunter, every marker is on open
ground, variants are deterministic and distinct, none cut off a room, the pillars are identical in all variants, and a real round
with the AI hunter runs on it (the hunter travels 45 m and stays on the floor).

## Known limits and risks

* Only one map is authored. The Deep (vertical shafts, ledges, climbing, gliding routes) needs the same pipeline plus real
  vertical routes; the nav grid and the AI hunter are built for floors, so a vertical map needs a design pass first.
* The generator's pools and ruin pass are not applied to authored maps (the Cathedral defines its own masonry).
* The Cathedral is a first-pass blockout: shapes are simple (boxes, cylinders, ellipsoids with noise), not sculpted architecture.
  Whether it is *fun* (hiding places, sightlines, how long a hunt lasts, balance of the gallery routes) needs people.
* Voxel size is 0.5 m, so fine detail (arches, carved edges) is lost; pillars and galleries survive, window tracery would not.
* Build time for the cave nodes was 2.7 s headless for this map (80 x 55 m); check on a weaker PC.

## The four default maps

All four keep the same rules (nest = start leaf, spawns, deposit, markers derived from the rooms; hider crawl tunnels, hunter-size
tunnels, hiding niches) and are selectable first in the lobby; the generated caves follow as "Generated: ...".

| Map | Size | Idea |
|---|---|---|
| The Cathedral (1) | 80 x 55 m | masonry nave with two pillar arcades, galleries, apse, crypts, secret passages, collapsed earth bays |
| The Deep (2) | 70 x 60 m | a great shaft and a ring of four tall shafts (14 m), hard-rock walls with sediment strata; 16 perches with stone ledges, a spiral of ledges up the great shaft, two skyway tunnels near the roof; floors stay level; two pool sumps |
| The Warren (3) | 60 x 60 m | eleven low earth chambers joined by winding tunnels and four straight crawl shortcuts; all soft ground, so digging is cheap; one buried old masonry wall in the den |
| The Flooded Caverns (4) | 65 x 65 m | five big domed halls with stalagmite columns, two grottos, four pool alcoves (ripples and splashes) and crawl shortcuts |

Pools are authored as positions in the map file (`pools`) and dug and filled by the existing pool code, so the water, splashes and
nav weights are the generated-cave ones. Checked by `tests/authored_maps_test` (all four) and one AI round per map.

Not yet verified by people: that The Deep's vertical routes are fun (perch reach, skyways, ledge spiral) and that the hunter's
reach into them is fair; the AI hunter only walks the floor of every map.

## Lakes (added)

Each map's `pools = [(x, z, r), ...]` (metres) are carved at load as smooth basins about 1.3 m deep at the middle and filled with water
(max 8 per map). Cathedral 7, Deep 4, Warren 6, Flooded 8. Creature spots (feeding, flee, predator waypoints) that land in a lake are
moved to its shore (`TerrainCave._shore_spot`). Structures (columns, arches, ledges, stairs, galleries) are painted `masonry`.

## Update: shapes and the cube

Lakes are no longer circles. `TerrainCave._shape_water` turns each authored/generated lake into a bent chain of overlapping lobes (`extra_water`,
same fields as `pools`; `all_water()` gives both) and winds up to four shallow rivers out of lakes across their hall. Everything that asks about
water (depth, wading, nav, the shader's `pool_a[64]`) goes through `all_water()`. Digging stops 3 m from the sides of the volume and 1 m from
the top and bottom (`TerrainVolume.SHELL`, `SHELL_Y`). The Cathedral source (`tools/blender/cathedral.py`) now builds square rooms and
square corridors (`corridor()`), columns, beams and ribs.
