# THE BLIND TRIBES

An asymmetric, blind hide-and-seek game under the earth. One hunter against one to three hiders (two to four players, online, host-authoritative),
or solo against an AI hunter. Nobody sees in the conventional way: the world is drawn by sound rings, ground vibration and short sonar pulses that
colour the rock by material. Hiders dig narrow tunnels, crawl, cling, glide and deceive; the hunter is big, strong and listens.

**Status: alpha.** The systems are complete and covered by automated tests; the art and audio are still blockout/placeholder quality
(no animation, no texture art, no music). No human playtest has been run on the current direction. See the full report:
[`docs/The Blind Tribes - Alpha Report.pdf`](docs/The%20Blind%20Tribes%20-%20Alpha%20Report.pdf) (screenshots of every screen and feature,
test evidence, known gaps and the art improvement plan).

![Main menu](docs/alpha/ui_main.jpg)
![Hunt, hider view](docs/alpha/map1000_v1.jpg)

## Run

Godot **4.7.2** (GDScript). Open `project.godot` and press F5, or export with the "Windows Desktop" preset.
`tools/make_tester_build.ps1` builds the tester zip (`build/BlindTribes-Playtest.zip`: exe, `Play.bat`, handout).
Playing with friends: `docs/SESSION_SETUP.md`. Playtest handout: `docs/PLAYTEST.md`.

## Controls

WASD move (Shift run, Ctrl creep, C crawl) - Space jump / cling / glide - Left mouse loud sonar - 1 quiet sonar - Right mouse dig -
2 hunter strike, hider's and hunter's two chosen abilities on the next numbers - G throw a stone - Esc menu. Voice chat is open mic (optional push to talk).

## Maps

Four authored maps (Blender, baked to `maps/*.btmap`): The Cathedral (seed 1000), The Deep (2000), The Warren (3000), The Flooded Caverns (4000);
plus procedural caves from any other seed. Details: `docs/MAPS.md`.

## Tests

`tests/run_all.ps1` runs the whole regression (97 test scenes). Bot walkability per map: `tests/map_coverage_test.tscn`
(a hider bot and a hunter bot must reach 95% of the standable surface in 20 minutes). Spawn safety: `tests/spawn_safety_test.tscn`.

## Layout

`scripts/`, `autoload/` gameplay, sensory bus, rendering, voice - `terrain/` voxel caves, digging, navigation, authored-map loader - `scenes/`, `shaders/` -
`maps/`, `art/maps/`, `tools/blender/` map sources - `assets/` audio (CC0, credited), models, UI - `tests/` - `docs/` design notes and reports.

Sound recordings are CC0 (credits in `assets/audio/real/CREDITS.txt` and `assets/audio/voice/CREDITS.txt`). No licence has been chosen for the code yet.
