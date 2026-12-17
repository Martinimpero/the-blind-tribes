# Presentation phase: audit and plan

Source: *Presentation & Experience Production Brief* (17 Dec 2026), steps 1 and 2.
Audited against the checkout at commit `5ac6edf` (and the working tree after it), not against old reports.
Evidence labels: **I** implemented, **A** automated-tested, **V** visually/audio inspected, **H** human-validated, **P** placeholder.

## 1. Inventory (what is really there)

| Area | State | Evidence |
|---|---|---|
| Menu | Play / Settings / Credits / Quit exist (`scenes/menu.gd`, 446 lines), themed through `ui_theme.gd`, `ui_ornament.gd`. Map picker with 4 plan thumbnails. | I, V (alpha report screenshots) |
| Settings | Audio sliders (master, effects, ambience, voice), mic selection, PTT/open mic, advanced toggle (`audio_panel.gd`, `audio_prefs.gd`). Video and accessibility options: none found. | I, V |
| Controls | Bindings are built in code (`player_controller.gd` 214-233). **No remap UI.** | I; remapping missing |
| Lobby | Players, host, map, role, loadout panel, ready state, connection info (`scenes/lobby.gd`, `loadout_panel.gd`). | I, A, V |
| HUD | `hud.gd`, `ability_bar.gd`, `ability_glyph.gd`, `voice_hud.gd`, `hit_fx.gd`. Timer, role, abilities, cooldowns, voice state. | I, V |
| Pause / results / errors | Pause, end-of-round, peer-left and host-lost modals in `session_ui.gd`. | I, A (net tests), V |
| Round-start / role reveal / loading | No dedicated screen found. Role is shown through the HUD. | missing |
| Tutorial / onboarding | None (no tutorial code in the project). | missing |
| Music | None. No music files, no music bus. | missing |
| Audio assets | 21 files in `assets/audio/real` (CC0, credited in `CREDITS.txt`): footsteps by material, 3 ambience loops, crickets, rock fall/break. Creature voices, ability sounds, UI sounds are procedural in `sound_bank.gd` (599 lines) and `voice_dsp.gd`. | I, V; creature identity is **P** |
| Spatial audio | Propagation through geometry (`propagation.gd`), reverb in `player_perception.gd`, voice attenuation and occlusion. Per-map acoustic identity: not distinct. | I, A |
| Characters | `hunter_mole.glb`, `tribe_mole.glb`: about 7.5k tris each, 4 materials, **0 skins, 0 animations**. Movement is code-driven (no AnimationPlayer anywhere). | I; animation missing |
| Props | `ruin_arch.glb` (700 tris), `rock_a.glb` (1,280 tris). | P |
| Maps | 4 authored `.btmap` from Blender plus generated seeds; masonry/rock/earth/water materials via shaders. | I, A, V |
| Sensory rendering | `perception.gdshader`, `perception_renderer.gd`, `outline.gdshader`; materials distinguished by colour and pattern per `docs/MATERIALS.md`. | I, V; colour-blind check not done |
| Automated tests | 82 regression entries, map coverage, spawn safety, exported build smoke. | A |
| Human validation | None. | H: none |

## 2. Gaps against the brief, ranked by player impact

1. **No onboarding.** A new player gets no guided sequence. Biggest comprehension gap.
2. **Creatures have no animation.** Static meshes, no skeleton. Walk, dig, climb, glide, strike all read as sliding blocks.
3. **No round-start / role-reveal screen**, no loadout confirmation moment.
4. **No remappable controls** and no video/accessibility settings page.
5. **No music**, and creature/ability sound is procedural placeholder.
6. **Maps share one acoustic identity**; Cathedral does not sound large and hollow, Warren not close and muffled.
7. **Material cues rely mostly on colour**; pattern differences exist but were never checked for colour-blind readability.
8. **Props and level dressing are sparse** (two prop meshes).

## 3. Plan (dependency-ordered, no new mechanics)

| Phase | Milestone | Acceptance |
|---|---|---|
| 1 UI/UX | 1a. Round-start screen (map name, role reveal, two-ability confirmation, countdown). 1b. Controls page with remapping and reset; video (resolution/fullscreen/UI scale) page. 1c. Short interactive tutorial room (move, pulse, materials, dig, climb, abilities, win). 1d. Error-state wording pass (failed join, host lost, bad settings). | Every screen reachable by keyboard; scales cleanly at 1280x720 to 2560x1440; tutorial completable by an unfamiliar player |
| 2 Visual identity | 2a. Rigged hider and hunter (shared mole anatomy) with idle, walk, run, crawl, dig, climb, cling, glide, fall, strike, hit. 2b. Cathedral benchmark chamber: block-by-block masonry, arches, pillars, broken floor, props, lighting. 2c. Sensory material patterns for colour-independent reading. | One integrated Cathedral scene at gameplay camera and lighting |
| 3 Audio | 3a. Creature vocal set and ability tells replace placeholders (CC0 sources, credited). 3b. Per-map ambience and reverb presets. 3c. Menu/lobby music and stingers after the cues are clear. 3d. Overlap mix test. | Full round with no masked critical cue; credits file complete |
| 4 Integration | Regression on the exact final commit, performance check, one small real 1v3 validation gate, report with evidence kept separate. | Documented |

Risks: character rigging and animation is the largest unknown (needs Blender work and retargeting inside Godot); audio sourcing is limited to CC0 material; UI scaling touches every scene.

## 4. First vertical slice

Round-start screen (1a) plus a rigged hunter and hider with an idle/walk/run set in the Cathedral (2a, 2b). It exercises UI, art, animation and lighting together and is cheap to review.
