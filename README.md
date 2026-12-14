# THE BLIND TRIBES - prototype

Godot 4.4+ (GDScript). Built from *Prototype Implementation Specification v0.1.1*
(clarifications C1-C5 and assumptions A1-A8 accepted). Open `project.godot` and press F5.

## Week 1 status (grey-box cave, controller, perception, kill-gate scene)

Runs in Godot 4.7.2 and has been hand-tested. Week 2 (solo hunt loop) added:
`scripts/prey_brain.gd` (Spec H), `scripts/food.gd` (carry, drop, push per C5) and
`scripts/start_chamber.gd` (deposit area, food counter, win at 2 food, E hints).
Controls added: E picks up / drops food; while crawling, hold E to push a carcass.

| Spec | File |
|---|---|
| Tuning resource (all (T) values, radii, intervals) | `resources/tuning.gd`, `tuning.tres` |
| B Sensory events, SensoryBus (autoload) | `scripts/sensory_event.gd`, `autoload/sensory_bus.gd` |
| C Propagation | `scripts/propagation.gd` |
| C/D Tremor graph (autoload) | `autoload/tremor_graph.gd` (data built by `scripts/cave.gd`) |
| L NetSession (autoload) | `autoload/net_session.gd` |
| G PlayerController (+ C1 pounce) | `scripts/player_controller.gd` |
| SensoryEmitter | `scripts/sensory_emitter.gd` |
| F PlayerPerception, HUD, PerceptionRenderer + shader | `scripts/player_perception.gd`, `hud.gd`, `perception_renderer.gd`, `shaders/perception.gdshader` |
| M Grey-box cave, markers, landmarks | `scripts/cave.gd` (edit the `ZONES` table) |
| Placeholder sounds (test 5 dependency) | `scripts/sound_bank.gd` |
| DebugOverlay | `scripts/debug_overlay.gd` |
| Kill-gate scene (scripted emitters, C3 test exit) | `scenes/main.tscn`, `main.gd`, `scripted_emitter.gd`, `ambient_emitter.gd` |

Not started (Week 2+): PreyBrain, Food, StartChamber, Health, PredatorBrain, carcass pushing (C5),
multiplayer spawning, latency simulation, sound captions.

## Controls
WASD move - Shift run - Ctrl creep (hold) - C crawl (toggle) - LMB loud sonar - 1 quiet sonar - RMB dig (hold) -
Space pounce - Q dodge - Z/X tribe calls "here"/"danger" - Esc release mouse -
F1 full-bright (debug builds) - F2 hide debug overlay.

## Decisions made while building (please check)
- **Occluded-sound routing uses an A\* grid over the cave cells (`AStarGrid2D`), not
  `NavigationServer3D`.** Same result on both peers, no nav-mesh baking, testable headless.
- **Crawling shrinks the capsule radius to 0.2 m** (height 0.4). A capsule can't be shorter than
  twice its radius, so 0.3 m radius would not fit the 0.5 m crawlspaces.
- **Pounce "45 degree cone" is the full angle** (22.5 deg each side), tunable `pounce_cone_deg`.
- No step-up logic yet (the grey-box floor is flat); `max step height` is unused until needed.
- Pulse contour lines come from a depth-Laplacian edge detector in the post-process shader.
  Its sensitivity (`edge_threshold`) will need tuning by eye. Line visibility is gated by a CPU
  line-of-sight mask (raycasts from the pulse origin), so nothing behind walls is drawn.
- Layout deviation: the cave footprint is ~46 x 40 m, not 70 x 45. Walk distances
  (printed on startup) land near the spec's ~35 m (route A) and ~45 m (route B).

## Decisions from the status-report review (2026-12-04)

| Topic | Decision | Where |
|---|---|---|
| Creature outlines | Neutral colour in normal play. Faction colours (prey green, hostile red, tribe pale blue) and "rings on the true source" are dev-only (F3). | `perception_renderer.gd`, `player_perception.gd` |
| Pulse values (click 10 m / 8 s, call 26 m / 12 s, ghost 50% for 14 s, wave 20 m/s) | Kept, marked **provisional** in `tuning.gd`. Compare with the spec values with fresh players before accepting. | `resources/tuning.gd` |
| Live-following markers, replace-on-click | Kept; test carefully (possibly too much information). | `perception_renderer.gd` |
| Pounce (whole-body sweep, 0.8 m, any speed) | Kept until tested against the predator. | `player_controller.gd` |
| Prey hide timer | Only close sounds reset it (provisional). | `prey_brain.gd` |
| Map | Full cave is on (`SIMPLE_MAP = false`), 3 live prey. The static yellow dummy exists only in the simple map. | `cave.gd`, `scenes/main.gd` |
| Pathing | `AStarGrid2D` accepted provisionally; the predator needs a clearance-aware layer for crawlspaces. | `cave.gd` |
| Prey hearing | Reads an explicit `mode` field on events (creep / walk / run / crawl / carry / push), not the radius. | `sensory_event.gd`, `prey_brain.gd` |
| Pulse mask cost | Do not optimise yet. Measure with two players and the predator first. | - |
| Git | Repository initialised, baseline commit made. | - |

### Multiplayer architecture (implementation plan for Week 3)

- Player movement: the client predicts its own movement, the host validates it.
- Prey and predator AI: host authoritative.
- Food and carcass state: host authoritative.
- Sensory events: host generates and distributes them (already implemented).
- Interactions (pick up, drop, pounce, revive): clients request, the host validates and confirms.

### Order of work

1. Secure the project (done: git, tests).
2. Full cave on, prey verified after the sound-propagation fix (done).
3. PredatorBrain (Spec I): **done** (`scripts/predator_brain.gd`), tested with scripted noise events. It paths on a clearance-aware grid in `cave.gd` (cells under 1.2 m are closed to it) and, when the goal is unreachable, goes to the nearest reachable point. `PlayerController.take_hit` delegates to Health.
4. Health and rescue (Spec K): **done** (`scripts/health.gd`). Two hits down a player (first hit injures: food dropped, x0.75 speed; 10 s in the start chamber heals). Downed: distress call every 1 s, 60 s bleed-out, a hit kills. A teammate within 1.2 m holding interact for 4 s revives to Injured; releasing or taking a hit resets it. Session lost when both are dead. Spectator mode for dead players is deferred to multiplayer. Covered by `tests/test_runner.gd` (76 checks).
5. Two-player networking with a 100 ms latency simulation: **done, first version** (`autoload/net_sync.gd`, `autoload/net_session.gd`).
   - Run: `godot --path . -- --host --latency=100` on one machine, `godot --path . -- --join=IP --latency=100` on the other (`--latency` is the simulated round trip, applied to every outgoing message by `NetSession.later`). Player 1 is the host's, player 2 the client's.
   - Authority as decided: the client predicts its own movement and streams it at 20 Hz; the host rejects moves faster than ~8 m/s x 1.6 and snaps the client back. AI, food, health, rescue, deposits and the pounce sweep are host logic. The host sends a 20 Hz snapshot (creatures, players, food, food count); clients smooth toward it. Sensory events were already host generated and broadcast; the client's own pulses and sounds therefore come back one round trip late (about 118 ms measured at a simulated 100 ms). Predicting own-action feedback locally is the obvious next tweak if it feels laggy.
   - The test also covers a client's pounce killing prey (carcass deposited, counted on both sides) and a predator lunge injuring the client's player. Not covered: push-crawling food.
   - Simulated sessions: `./tests/run_sim.ps1` runs a headless host and client, each driven by a bot (`scripts/sim_bot.gd`: rescue, flee, heal, carry/push food, stalk and pounce) against the live predator and prey, 180 s cap, and prints a transcript. First findings (2026-12-04): no wins within 3 min across several runs; the predator patrols the junction at the tunnel mouth, so every trip out is a close call (3 injuries per player in one calm run, no deaths); the start chamber is a safe room (predator cannot enter and camps at the mouth while it hears noise); a carcass killed inside a crawl-only crevice is hard to push out. After tuning the bots (wait in the chamber until the predator patrols far from the tunnel mouth; fixes for pushing out of the tunnel and for the host bot's pickup), a 7-minute run was WON: 2/2 food in 396 s, both players ended healthy, 24 injury/heal transitions between the two peers, no deaths, no errors. A bot is not a player, so treat these as questions for the human playtest, not verdicts.
   - Solo human plus a bot: host with `./play_coop.ps1 host`, then `./play_coop.ps1 bot` starts a headless bot that joins as player 2 and plays until the host leaves (log in `%TEMP%\blindtribes_bot.txt`).
   - Play it by hand: `./play_coop.ps1 host`, then `./play_coop.ps1 join 127.0.0.1` (or the host's IP; add `-Latency 100` to either side).
   - Not done: wall validation of client positions (only speed), packet loss or jitter simulation, reconnects, spectator mode, a lobby (the IP is typed on the command line).
   - Test: `./tests/run_net_test.ps1 [-Latency 100]` starts a headless host and client and checks movement, validation and snap-back, click echo, creature and health replication, a client rescuing the host's downed player (4 s hold), and a client picking up a carcass and depositing it (count and food state agree on both sides). It caught one real bug: a stale interact press on the host could make a client's pickup instantly drop again.
6. One full cooperative session, then outside playtests.

## Changes after the first hands-on test (2026-12-04)

- Clicks (left mouse sonar) are no longer heard by predator or prey; only other players hear them. Calls still alert creatures. This overrides Spec E and C2 for clicks.
- Predator sensitivity lowered (see `resources/tuning.gd`, values marked PROVISIONAL with the old value). Design notes on the predator's character (ambusher, not loud pursuer; loud humanoids elsewhere) are in `docs/NOTES_FOR_LEAD.md`, for the lead to decide.

## Lead decisions on status report no. 2 (applied 2026-12-04)

1. **Predator = quiet stalking ambusher.** Footstep radii cut (walk 10/25 to 4/10, run 10/25 to 7/16), breath 6 to 2.5, sniff 8 to 3.5, the Hunt growl and the hit growl removed. The 0.8 s plant + inhale telegraph before a lunge stays as the one clear tell. Loud, heavy territorial creatures are a possible separate archetype later (not built).
2. **Clicks:** a single click never alerts creatures; the existing 2.5 s click recovery is the modest cost (calls: 6 s recovery, 40 m, +2 suspicion, still alert). Provisional until human tests; no new resource system.
3. **Predator sensitivity** stays provisional (values in `tuning.gd`); re-tune after the quieter predator has been played.
4. **Authority** unchanged (client-predicted movement, host validated). New: the host also rejects a client step that crosses solid cave geometry (ray against the cave layer), tested in the network test.
5. **Own-action latency:** a client shows its own click and call immediately; the host's echo of that pulse is dropped (reconciled), so there is no duplicate. Host still creates the authoritative event. The echo is matched by pulse type within 3 s.
6. **Start chamber = refuge.** The predator cannot enter and never hits a player inside it. If it stays stuck at the mouth for 8 s with a target inside the chamber it gives up (Search, then Patrol) and ignores noise from inside the chamber for 25 s. Healing and rescue unchanged.
7. **Carcass pulling:** crawl up to a carcass, hold E and move backward (S): it follows 0.6 m in front of you, so it can be dragged out of a dead end. HUD hint updated; covered by a test.
8. **Human validation next.** A tester package is built by `tools/make_tester_build.ps1` (output `build/BlindTribes-Playtest.zip`: one exe with the project embedded, `Host.bat`, `Join.bat`, `Solo.bat`, handout; `build/` is git-ignored). The exported exe was only checked to start; a two-peer session on the exported build has not been run. Not done: two-human session, Windows build for testers (see below), three external pairs, pulse profiling with two players (do it in the first human session).

## Tests

`./tests/run_tests.ps1` runs the headless suite (`tests/test_runner.gd`) and exits non-zero on any
failed assertion or engine error. It covers propagation (including the floor-level LOS bug), event
mode, prey reactions, pounce rules and the swept hit, food and deposit, the hide timer, leaving
hiding, and pulse clearing and marker colours. Add a test with every bug fixed.

## First things to check in the editor
1. Output panel: parse errors (all scripts were written without running them).
2. Startup prints tremor-graph size and route lengths.
3. Walk to the junction: drip should be audible; in the gallery, a patrolling heavy-step emitter
   should be felt through the floor when you stand still (overlay shows `s`).
4. LMB click near the grotto: contour lines and silhouettes should appear and fade.
5. Then run the Week 1 kill-gate test (spec test 9: find the beacon hum at the grotto west entrance).
