# Textured sensory terrain (prototype)

Status: implemented as a **prototype, off by default**. Not applied across the maps until people have judged it. The player is still blind: this is a way for a pulse to tell you what a surface is made of, not ordinary vision.

## What it does

A pulse reveals the terrain it hits. With the prototype on, each material answers with its own **colour and pattern**, so you can tell them apart even without the colour:

| Material | Colour | Pattern |
|---|---|---|
| Earth | soil brown | granular soil: small bright grains over a dark body |
| Sediment | sand | horizontal layers of different brightness with dark seams |
| Soft rock | limestone grey-beige | rough, irregular lumps, pits and veins, no straight lines |
| Hard rock | slate blue-grey | large angular facets of flat tone with sharp bright ridges |
| Ancient masonry | weathered grey-lilac stone | individual blocks in running bond, dark mortar, hairline cracks, chipped corners, missing blocks; flagstones on floors |
| Water | cyan | it still swallows the sonar (a dark pool), but a pulse that reaches it sets broken, drifting ripples and the waterline is outlined |

What stays as before: the strong outline of silhouettes and creases, scan illumination and fading, contour lines (now fainter), white rings for sound events (so sounds and terrain are not confused), creature silhouettes, and the sensory memory.

## What keeps it a sense and not a picture

- The texture is **brightest right behind the sonar front**, weaker far from the source, and fades faster than the outline.
- Where the sensing is weak it comes in **patches that dissolve and reappear a few times a second**. Nothing is ever fully, permanently visible.
- **Memory** of explored places shows only the faint outline and sparse fragments of texture, decaying as before.
- Patterns fade to their average when their details are smaller than about two pixels, so far surfaces do not shimmer into noise.

## How to see it

- Menu: **Material lab (textured sonar prototype)**: the flooded-caverns map with the surroundings repainted by compass sector (earth, sediment, soft rock, hard rock, masonry, going round) and a pool nearby. Press the left mouse button for a loud pulse, 1 for a quiet one.
- Or switch **Textured sonar (prototype)** on in Audio settings and play a normal game.
- Screenshots in `docs/img/materials_*.png` were taken from the lab with a pulse a fraction of a second earlier.

## Technical

- `shaders/perception.gdshader`: `tex_on` uniform and the `pat_*` functions. Procedural, world-space, nothing to import. Patterns run only where there is something sensed.
- `scripts/perception_renderer.gd`: `set_textured(on)`, material colours. `scenes/material_lab.gd`: the lab and `MaterialLab.repaint`.
- A preference (`textured` in `user://audio.cfg`), default ON (it was an off-by-default prototype before; the old `tex_terrain` key is ignored).
- Automated: `material_lab_test` (default off, all five materials present, switching, repaint never changes the shape). The shader itself can only be compiled and looked at in a window, so the headless suite cannot see compile errors in it: it was run in a window and rendered.

## What still needs people

1. Can you tell the materials apart by pattern alone (try with the colour off or just look for a second)? Which patterns are confusable (soft rock versus earth is my guess)?
2. Does it still feel like sensing and not like a lit world? Too much, too little? (The strength knobs are in the shader: `tex_fill` and the `gate` line.)
3. Contrast and comfort when pulses are fired often; any shimmer or flicker that is tiring.
4. Masonry on curved pillars: the block grid is aligned to world axes, so a round pillar shows stretched blocks on diagonal faces.
5. Performance on weaker graphics cards (hard rock does a 27-cell voronoi per sensed pixel).
6. Whether it should become the default on all maps.

## Static texture (tester feedback)

The dissolve patches and the water noise used to re-roll or drift with time, which tired the eyes. They are now fixed in the world: the same spot always dissolves first, so the only things that change over time are the sonar front and its fade. Water ripples still travel outward from the pulse.

**Calmer look (after the second test):** colours are now natural ground tones (soil brown, sand, limestone grey-beige, slate blue-grey,
grey-lilac stone) instead of saturated hues (the green soft rock was the worst), the texture has less contrast between its light and
dark, fewer dissolve holes, and a lower weight, so surfaces read as a faint ground material rather than noise.
