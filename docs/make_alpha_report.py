#!/usr/bin/env python3
"""Builds docs/alpha_report.html (and, with Edge, the PDF) from the screenshots in docs/alpha/.
   python docs/make_alpha_report.py   ->   docs/alpha_report.html
"""
import os, html
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "alpha_report.html")

CSS = """
@page{size:A4;margin:14mm 13mm}
body{font-family:'Segoe UI',Arial,sans-serif;font-size:10.3pt;color:#15151a;line-height:1.38}
h1{font-size:30pt;margin:0;letter-spacing:1px}
h2{font-size:16pt;border-bottom:2.5px solid #a67c3c;padding-bottom:3px;margin:22px 0 8px;page-break-after:avoid}
h3{font-size:12pt;margin:14px 0 4px;color:#5b3d12;page-break-after:avoid}
.pb{page-break-before:always}
.cover{background:#15110d;color:#f0dcb4;padding:34px 30px;border-radius:6px}
.cover p{color:#d9c9a8}
.small{font-size:9pt;color:#555}
table{border-collapse:collapse;width:100%;margin:6px 0 10px;font-size:9.3pt}
td,th{border:1px solid #bbb;padding:3px 6px;vertical-align:top;text-align:left}
th{background:#efe6d4}
.ok{color:#116b2f;font-weight:600}.part{color:#946200;font-weight:600}.no{color:#a11;font-weight:600}
figure{margin:6px 0 10px;page-break-inside:avoid}
figure img{width:100%;border:1px solid #888;display:block}
figcaption{font-size:8.8pt;color:#444;margin-top:2px}
.g2{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.g3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:6px}
.box{border:1.5px solid #a67c3c;background:#fbf6ea;padding:7px 11px;margin:8px 0;border-radius:4px;page-break-inside:avoid}
.warn{border-color:#a33;background:#fbeeee}
ul{margin:3px 0 6px 18px;padding:0}li{margin:2px 0}
"""

parts = []
def add(s): parts.append(s)
def fig(name, cap, cls=""):
    add(f'<figure class="{cls}"><img src="alpha/{name}"><figcaption>{html.escape(cap)}</figcaption></figure>')
def grid(items, n=2):
    add(f'<div class="g{n}">')
    for name, cap in items:
        fig(name, cap)
    add('</div>')
def h2(t, pb=True): add(f'<h2 class="{"pb" if pb else ""}">{t}</h2>')
def h3(t): add(f'<h3>{t}</h3>')
def p(t): add(f'<p>{t}</p>')
def ul(items): add('<ul>' + ''.join(f'<li>{i}</li>' for i in items) + '</ul>')
def table(head, rows):
    add('<table><tr>' + ''.join(f'<th>{h}</th>' for h in head) + '</tr>' +
        ''.join('<tr>' + ''.join(f'<td>{c}</td>' for c in r) + '</tr>' for r in rows) + '</table>')
def box(t, cls=""): add(f'<div class="box {cls}">{t}</div>')

DONE = '<span class="ok">DONE</span>'
PART = '<span class="part">PARTIAL</span>'
NOH = '<span class="part">NOT VERIFIED BY PEOPLE</span>'
MISS = '<span class="no">MISSING</span>'

# ------------------------------------------------------------------ cover
add('<div class="cover"><h1>THE BLIND TRIBES</h1>'
    '<p style="font-size:15pt;margin:4px 0 14px">Alpha report: the complete state of the game</p>'
    '<p>An asymmetric, blind hide-and-seek game under the earth. One hunter against one to three hiders, two to four players online, or solo against an AI hunter. '
    'Nobody sees in the conventional way: the world is drawn by sound and sonar.</p>'
    '<p class="small" style="color:#bba">Engine: Godot 4.7.2 (GDScript) &middot; Platform: Windows &middot; Repository: github.com/Martinimpero/the-blind-tribes &middot; '
    'Report date: 2026-12-17 &middot; Build: tester package built from the last commit before this report.</p></div>')
p('<b>How to read this report.</b> Every screenshot is a real capture from the running game (windowed render, 1280x720 unless noted). The only edits are black-outs of network '
  'addresses and the local player name in the lobby and of the microphone device name in settings. '
  'Each section separates four things the lead asked to keep apart: '
  '<b>implemented</b> (it exists in the game), <b>verified by automated tests</b> (a machine checked it), <b>not validated by human gameplay</b> (nobody has judged how it feels) '
  'and <b>unresolved technical problems</b>. '
  'Numbers marked PROVISIONAL are first guesses that only play sessions can settle.')
box('<b>The honest one-paragraph summary.</b> The code and the systems are in alpha shape: a complete loop (menu, lobby, hide, hunt, result, rotation), nine special abilities in two role '
    'pools, digging with consequences, four hand-built maps plus a generator, water, voice chat that changes with the role, an AI hunter, online play, and an automated suite of '
    '97 test scenes that passes. <b>The art is not at alpha quality.</b> The world is rendered by one sonar shader over grey-box geometry; surfaces are flat or blotchy, creatures are '
    'untextured blockouts without animation, there is no music, many sounds are synthesised placeholders and the UI is styled by code rather than drawn. Section 11 is entirely about '
    'what the art side still needs. No human playtest has been run on the current direction: every statement about how it feels is a hypothesis.')

h2("1. Maturity scorecard", pb=False)
table(["Area", "State", "Reading"], [
 ["Core round loop (host, lobby, hide, hunt, result, hunter rotation)", DONE, "Online and solo. Two-peer and four-peer network tests pass."],
 ["Hider toolkit (4 pool abilities, crawl, cling, glide, stones)", DONE + " " + NOH, "Two abilities chosen per role per game. Every move has a tell, a cost and a cooldown. Numbers are guesses."],
 ["Hunter toolkit (strike, 6 pool abilities incl. tongue, faster dig and cling)", DONE + " " + NOH, "Pursuit dig, tunnel collapse and tongue measured numerically, never played by humans."],
 ["Digging and tunnel chase", DONE + " " + NOH, "Hider tunnel 1.1 m, hunter body does not fit; pursuit dig breaks through."],
 ["Sensory rendering and map language", DONE + " " + NOH, "Colour by material, textured sonar (static texture), pulses, memory, silhouettes. Readability for newcomers is the open question."],
 ["Maps: 4 authored (Blender) + procedural seeds", DONE, "Both bots walk at least 95% of every map; nobody falls out at the start. Layout quality is not play-tested."],
 ["Water (lakes, rivers, fords, underwater blindness)", DONE, "Natural shapes, gentle basins, underwater: dim blue, silent, map forgotten."],
 ["Voice chat (hider voice, hunter chitter, hunter growl, spatial)", DONE + " " + NOH, "Tested for routing and DSP; the sound design was iterated by ear with the user, not with a group."],
 ["Audio (effects, ambience)", PART, "Real CC0 recordings for many groups; several special-move sounds are still synthesised. No music."],
 ["UI and menus", PART, "Game-style, responsive, scrollable, centred; drawn by code with a bronze/masonry theme. No painted art, no controller support, no key rebinding."],
 ["Creature and environment art", PART, "Blockout mole models, one arch, one boulder; no animation, no texture art, no props. See section 11."],
 ["Networking", DONE + " " + NOH, "Host-authoritative ENet. Never tested over a real link with four people."],
 ["AI hunter", DONE, "Uses the same sensory events as a player; tunnel awareness, pursuit dig, collapse stomp, climbs after clingers."],
 ["Automated quality", DONE, "97 test scenes, 82 entries in the full regression, last full run green (after one real bug was found and fixed that day)."],
 ["Tester package", DONE, "One zip with Play.bat, smoke-tested after export (two instances play a round)."],
])

# ------------------------------------------------------------------ game
h2("2. The game: identity, rules, round")
h3("2.1 Pitch")
p("A blind hide-and-seek and tag game under the earth, in the family of Prop Hunt and Witch It: simple to explain (&ldquo;one hunts, the rest hide; you cannot see, only hear and feel&rdquo;) "
  "with the depth coming from sound, digging and deception. The underground identity borrows from Deep Rock Galactic (tunnels, rock, material colours); the creature design from Grounded "
  "(small, readable animals in a large hostile space). It is deliberately not a survival sim: the older co-op food design is archived (git tag <code>coop-food-final</code>).")
h3("2.2 A round")
table(["Phase", "Length", "What happens"], [
 ["Lobby", "until ready", "The host picks the map (or a seed). Everyone readies up. One player per round is the hunter, rotating so everyone hunts once before anyone hunts twice. Each player brings two abilities per role (loadout)."],
 ["Line-up and hiding", "20 s", "A banner lists who is hunter and the two abilities each player brought (fixed for the round). Hiders start far from the hunter (about 35 m) and run, dig or crawl away. The hunter is held in place."],
 ["Hunt", "4 min (provisional)", "Hunter released. A strike has a 0.35 s committed wind-up. The first hit wounds (red screen edges), the second catches. Caught hiders become listeners through the hunter's ears."],
 ["Result", "until next round", "Score cards and a table: role, fate, points, running total, moves. Host chooses Play again or Return to the menu."],
])
h3("2.3 Scoring (PROVISIONAL)")
table(["Who", "Points", "Why"], [
 ["Hunter", "1 per hider caught", "Rewards catching, not just surviving the clock."],
 ["Hider", "2 for finishing free", "Survival is worth more than a capture, so hiding is not a losing role."],
 ["Hider", "+1 per close call (max 2)", "The hunter planted a strike within 4 m and the hider was unhurt 1.6 s later."],
 ["Hider", "+1 per decoy followed (max 2)", "A false call the hunter walked to within 4 m within 8 s. Spamming earns nothing."],
])
p("The hunter wins if everyone is caught; the hiders win if at least one is free when the timer ends. An optional lobby rule makes a hider who stays still for 30 s call out by itself (anti-camping).")

# ------------------------------------------------------------------ screens
h2("3. Every screen, in the order a player meets them")
p("The menu was redesigned to a game-style layout: centred, responsive to window size (scales and scrolls instead of cutting off), a carved title, bronze slab buttons, ornament dividers and an animated "
  "masonry-and-arch backdrop. It follows the lead's sketches in structure; it does not yet have painted art.")
grid([("ui_main.jpg", "Main menu: Play, Settings, Credits, Quit."),
      ("ui_play.jpg", "Play page: Host, Join, solo against the AI hunter, How to play, Abilities, Audio, microphone test.")])
grid([("ui_loadout.jpg", "Ability picker: two per role from the role's pool (hider shown: Screech, False call, Burrow, Hush). Saved to the profile."),
      ("ui_join.jpg", "Join: paste the host's address (port optional).")])
grid([("ui_settings.jpg", "Settings: seven audio buses, open mic or push-to-talk for voice chat, microphone picker. (Microphone device name replaced for this report.)"),
      ("ui_credits.jpg", "Credits page (placeholder text; asset credits are in the repository).")])
fig("lobby.jpg", "Lobby: four player cards with the abilities each brought, map plan thumbnail, map name and one-line gimmick, map dropdown (The Cathedral, The Deep, The Warren, The Flooded Caverns, generated), "
    "variant/seed, the idle-call option, ready and start buttons. Network addresses and the local player name were blacked out for this report.")
p("<b>State.</b> " + DONE + " Works and is covered by lobby tests (host, host lost, ready flow). " + PART + " No controller support, no key rebinding, no painted art, the credits page is minimal.")

h3("3.1 In the round")
grid([("lineup.jpg", "Round start, hider view: the line-up banner (who hunts, the two abilities each brought) over a near-black world; the ability bar at bottom right."),
      ("map1000_v1.jpg", "Hunt phase, hider view in the Cathedral after two loud sonar pulses: the nave and its archways. Banner shows the timer and how many hiders are caught.")])
grid([("hunter_nave.jpg", "Hunt phase, hunter view in the nave: loud sonar and a hider's silhouette caught by the pulse (right). The hunter bar has two more cards: strike (2) and the two loadout abilities."),
      ("hunter_small.jpg", "The same HUD at 960x540: the bar scales and stays readable.")])
grid([("hunter_listen.jpg", "Listening (hunter): cool blue edges; the hunter cannot move for 4 s but feels footsteps and digging much further."),
      ("clash.jpg", "Close-range sight: two players within 6 m, in line of sight and both making noise, see each other as models for a moment (any role).")])
grid([("hit_taken.jpg", "Hit feedback, hider wounded: red vignette (drawn and heard, no text)."),
      ("strike_hit.jpg", "Hit feedback, hunter strike: the strike flash.")])
grid([("st_hush.jpg", "Status cues are drawn and heard instead of written: here HUSH (blue edge)."),
      ("st_wounded.jpg", "Wounded: red heartbeat vignette; one more hit catches.")])
grid([("round_caught.jpg", "Caught: the player becomes a listener through the hunter's ears; panel with options."),
      ("result.jpg", "Round result: hider and hunter score cards, summary line, table, Play again / Return to the menu. (Numbers in this capture come from a harness filling the real structure; layout and text are real.)")])
fig("pause.jpg", "Pause menu with a help page generated from the same text as the tester handout (so the two cannot drift): every ability, its key and its cooldown. It does not pause an online game.")

# ------------------------------------------------------------------ controls
h2("4. Controls and every ability")
table(["Input", "Action", "Notes"], [
 ["W A S D", "Move", "Shift = run (loud), Ctrl = creep (quiet)"],
 ["Space", "Jump; next to a wall or ceiling again: cling and walk along it; hold while falling: glide", "A stomp breaks a cling (audible slip). The hunter climbs 1.6x faster."],
 ["Left mouse", "Loud sonar", "Reveals about 34 m, audible to everyone within 48 m. 6 s recharge. Seeing is a risk."],
 ["1", "Quiet sonar", "Short range, silent, 8 s recharge."],
 ["Right mouse (hold)", "Dig", "Earth, sediment, soft rock. Hard rock and masonry cannot be dug. Loud, shakes the ground."],
 ["Hider 2 and 3 / Hunter 3 and 4", "The two abilities brought for the role", "Hunter's 2 is the strike."],
 ["G", "Throw a stone", "3 in the pouch, one returns every 25 s; clacks where it lands (decoy)."],
 ["C", "Crawl through narrow crevices", "Hiders only."],
 ["V (optional)", "Push to talk", "Open mic is the default."],
 ["Esc / F4 / F6", "Menu / audio mixer / map memory on-off", ""],
])
h3("4.1 Hider pool (bring two)")
table(["Ability", "Cooldown", "What it does", "Cost / counter"], [
 ["Screech", "25 s", "A shriek that overwhelms a hunter who hears it for about 3.5 s (cannot hear or see); cuts a pursuit dig short.", "Everyone in earshot hears it."],
 ["False call", "10 s", "A decoy up to 14 m ahead that scuttles away making footsteps and chitters for 9 s; pays only if the hunter follows.", "Roar, listen, trail give the hunter independent evidence."],
 ["Burrow", "30 s", "Dig about 2.4x faster for 5 s: an emergency escape.", "Very loud; a stomp can collapse the fresh tunnel."],
 ["Hush", "20 s", "Stand still up to 7 s and make a fifth of the noise.", "Moving or digging ends it; a close hunter still feels you."],
])
h3("4.2 Hunter pool (bring two) and the fixed strike")
table(["Ability", "Cooldown", "What it does", "Cost / counter"], [
 ["Strike (fixed)", "about 1.4 s recovery", "Catch a hider within reach; two hits catch. 0.35 s wind-up with an audible thud.", "Committed: a hider that steps away takes no hit."],
 ["Stomp", "14 s", "Shakes hiders off walls and ceilings; collapses recently dug hider tunnels (up to 3 within 14 m) after a 1.4 s crack warning.", "Collapse never lands within 3 m of a player: no entrapment."],
 ["Roar", "18 s", "Nearby hiders cry out, giving their direction.", "Reveals the hunter's own position."],
 ["Listen", "10 s", "Feel footsteps and digging much further for 4 s.", "The hunter cannot move meanwhile."],
 ["Trail", "20 s", "Shows where hiders dug in the last 90 s.", "Digging only, not where the hider is now."],
 ["Pursuit dig", "22 s", "5 s of very fast claws that open a body-wide tunnel in a hider's narrow one.", "Rooted, very loud, cut short by a screech."],
 ["Tongue", "13 s", "Flicked along the view, it sticks to the first hider within 10 m almost straight ahead with nothing solid between and reels it in for 1.1 s; the hider drops off any wall. No damage: the strike still has to land.", "Needs a hider the hunter can sense (moving, digging, calling or within 3 m): no visual aiming. Cover snaps it. Three distinct sounds."],
])
p("<b>State.</b> " + DONE + " all of the above, covered by ability, AI-ability, loadout/tongue and dig-balance tests. " + NOH + " Balance (cooldowns, durations, ranges) and whether two abilities per role is the right amount.")
grid([("cling_wall.jpg", "Clinging to a wall (orange edge marks the cling state). Verified by tests: walls, ceilings, camera smoothness, seen by the other peer."),
      ("hunter_nave.jpg", "The hunter's ability bar: loud sonar, dig, quiet sonar, strike, and the two brought abilities (here Listen and Tongue).")])

# ------------------------------------------------------------------ sensory
h2("5. The sensory system: how a blind game is drawn")
p("The world is black. Everything perceived is a deliberate effect in one full-screen shader (a post-process on a quad parented to the camera). Geometry exists as depth and normals only, and the shader decides what to draw, "
  "which structurally guarantees no conventional vision. Creature models likewise are drawn only through an outline shader, depth-tested, and only when a pulse reveals them, when a sonar clash shows them, or when a noisy player is within 6 m in line of sight.")
table(["Channel", "What it does"], [
 ["Near field", "Faint outlines of surfaces close to you, always on."],
 ["Quiet sonar (1)", "A short pulse drawing walls to a short distance; silent."],
 ["Loud sonar (LMB)", "A long pulse (about 34 m); everyone within 48 m hears it. Creatures inside leave a short silhouette; no X-ray through rock."],
 ["Sound rings", "Every perceived sound leaves a ring on nearby surfaces: a direction hint, never the source."],
 ["Tremors", "Footsteps and digging travel through the ground (double rings on floors), further than air sound."],
 ["Map memory", "Everything a pulse showed stays as a faint drawing; the freshest is brightest. F6 turns it off. Water erases it."],
 ["Textured sonar", "Per-material surface texture (static, not animated: moving texture noise was a comfort problem) in natural ground colours. The default look."],
])
table(["Material", "Colour", "Gameplay meaning"], [
 ["Earth", "brown", "Diggable, the default fill of the cave"],
 ["Sediment", "yellow", "Diggable, quick"],
 ["Soft rock", "grey", "Diggable, slow"],
 ["Hard rock", "brighter cool grey", "Cannot be dug"],
 ["Ancient masonry", "purple (outline) / brick pattern (textured)", "Cannot be dug: ruin walls and chokepoints"],
 ["Water", "blue", "Wading; splashes audible; no digging"],
 ["Sound rings", "white", "Never confused with geology"],
])
grid([("map2000_v1.jpg", "Textured sonar on earth, sediment and soft rock in the Deep."),
      ("map3000_v1.jpg", "The Warren: earth texture. Note the camouflage-like blotches: an art issue (section 11).")])
p("<b>State.</b> " + DONE + " Covered by ring-merge, geology, map-memory, textured-terrain and material-lab tests. " + NOH + " Is grey rock distinguishable from white sound rings on a laptop? Does a new player learn within one round that brown means &ldquo;I can dig here&rdquo;?")

# ------------------------------------------------------------------ maps
h2("6. Maps, water and ruins")
p("Four maps are modelled in Blender as closed meshes and baked (tools/build_map.ps1) into the same density-and-material data the procedural generator produces, so digging, collision, navigation, hardness, sound propagation and the sonar work unchanged. "
  "Each has an authored layout (nest, rooms, tunnels, niches, secret passages), variants from the seed (secret passages sealed, earth mounds added, never cutting a room off), and its own ambience. Procedural seeds (1, 2, 3 &hellip;) still exist and are tested.")
table(["Map", "Seed", "What it is"], [
 ["The Cathedral", "1000", "80 x 55 x 16 m ruin: a nave of masonry pillars with raised galleries, apse, crypts, transepts, secret passages. Walls are undiggable masonry except collapsed bays."],
 ["The Deep", "2000", "Vertical: shafts, ring walkways and perches; earth and soft rock; tunnels to dig."],
 ["The Warren", "3000", "A mother burrow with many narrow earth passages and a den; soft earth: cheap digging and cheap collapses."],
 ["The Flooded Caverns", "4000", "Big open chambers with pillars, a Great Hall, lakes and a stream with dry crossings."],
])
grid([("plan_1000.png", "Cathedral plan (the thumbnail shown in the lobby)."), ("plan_2000.png", "The Deep plan.")])
grid([("plan_3000.png", "The Warren plan."), ("plan_4000.png", "The Flooded Caverns plan.")])
h3("6.1 The Cathedral")
grid([("map1000_v2.jpg", "The crossing."), ("map1000_v3.jpg", "The apse with a pool at the far end."),
      ("map1000_v4.jpg", "The transept: a pool, rubble mound and masonry."), ("map1000_overview.jpg", "Developer reveal-all overview: structure outlines.")])
h3("6.2 The Deep")
grid([("map2000_v2.jpg", "Hub, side view."), ("map2000_v3.jpg", "Ring shaft."), ("map2000_v4.jpg", "A tunnel in layered rock."), ("map2000_overview.jpg", "Developer overview.")])
h3("6.3 The Warren")
grid([("map3000_v2.jpg", "A burrow with a ground sound ring."), ("map3000_v3.jpg", "Tunnel."), ("map3000_v4.jpg", "The den."), ("map3000_overview.jpg", "Developer overview.")])
h3("6.4 The Flooded Caverns")
grid([("map4000_v1.jpg", "The Great Hall: masonry pillars, earth, stone floor."), ("map4000_v2.jpg", "A lake at the foot of fallen masonry."),
      ("map4000_v3.jpg", "An alcove."), ("map4000_v4.jpg", "A tunnel mouth."), ("map4000_overview.jpg", "Developer overview.")])
h3("6.5 Water")
p("Pools and lakes have natural, irregular shapes; rivers are shallow fords with deliberate dry crossings; basins have gentle sides (a test forbids any slope steeper than 30 degrees, so a puddle can never trap someone). "
  "Wading is slower and splashes are heard. <b>Under the surface</b> a hider is blind (the view turns a dim blue, no outlines), silent (no sonar, calls or voice leaves the water), and <b>forgets the explored map</b>. The hunter clings and climbs after clingers.")
grid([("water_bank.jpg", "At the bank of a lake in the Flooded Caverns after a call."), ("water_under.jpg", "Under water: dim blue, nothing else.")])

# ------------------------------------------------------------------ digging
h2("7. Digging, tunnels and the chase")
ul(["Hider tunnels are narrow (1.1 m). A bite takes 0.6 s in earth; hard rock and masonry cannot be dug.",
    "The hunter's body (0.42 m radius, 1.25 m high) does not fit. Measured: in 3 s the hunter walking into a hider tunnel gains 0.71 m while the hider digging gains 3.46 m.",
    "The hunter can dig, but slower per bite than a hider is quick; pursuit dig is the committed answer (0.25 s per bite for 5 s, very loud, rooted, 22 s recharge, cancelled by a screech).",
    "Stomp collapses recent tunnels after an audible crack; it never lands within 3 m of a player, so nobody is buried.",
    "Trail reads where hiders dug in the last 90 s: digging is never free of information."])
grid([("dig_mouth.jpg", "A hider digging into the earth in the Warren, as seen during the dig (orange edge)."),
      ("dig_inside.jpg", "Inside the freshly dug bore after a pulse (blurry: the new tunnel is a few samples wide).")])
p("<b>State.</b> " + DONE + " dig balance, collapse, dig sense, sonar-dig, dig bounds and two-peer terrain tests. " + NOH + " The actual chase: numbers say the hider keeps ahead in a tunnel and the hunter needs pursuit dig, a screech or a collapse to change that; whether it is exciting rather than a chore is exactly what sessions must show.")

# ------------------------------------------------------------------ audio / voice
h2("8. Audio and voice chat")
h3("8.1 Sound")
p("Sound is the main sense, so audio is a gameplay system: the SoundBank chooses a sound per event type and variant. Real CC0 recordings (credited in <code>assets/audio/real/CREDITS.txt</code>) are used for footsteps, stone landings, drips, water laps, "
  "stream, ruin creaks, cave-ins and rock breaks, ambience and crickets; the rest is synthesised. The master bus has a reverb whose size follows the openness around the listener (ten horizontal rays and one upward), so a tunnel sounds tight and a cavern large. Each map has its own ambience. "
  "Eliminated players hear only shared ambience.")
table(["Group", "Source", "State"], [
 ["Footsteps, stone landings, drips, laps, stream, ambience", "Real recordings", DONE],
 ["Ruin creaks, cave-ins, rock breaks", "Real recordings", DONE],
 ["Dig sounds", "Real plus synthesis", PART],
 ["Screech, false call, strike, plant, grip-loss slip, burrow, listen, hush, tongue (3 sounds)", "Synthesised", PART + " (placeholders)"],
 ["Music", "none", MISS],
])
h3("8.2 Asymmetric voice chat")
ul(["<b>Hiders hear each other's real voice</b>, directional and attenuated by distance and by rock in between; open mic by default with a noise gate (keyboard clicks do not open it); push-to-talk optional.",
    "<b>The hunter's voice reaches hiders as a growl</b>: the speech is vocoded onto a real CC0 animal growl so it is barely intelligible behind it. Low and guttural.",
    "<b>Hiders' voice reaches the hunter as a chitter</b>: only loudness and a coarse pitch band survive, shaped like bat sonar clicks. No words get through.",
    "Voice is cut under water. Nothing is recorded or saved. A voice lab (<code>--voice-lab</code>) and a dev audio test room let one person hear all three voices."])
p("<b>State.</b> " + DONE + " DSP, routing, distance/direction and mic-pick tests. " + NOH + " Intelligibility, comfort and whether the growl and chitter sound right to a group; sound design was tuned by ear with one tester.")

# ------------------------------------------------------------------ network / AI
h2("9. Multiplayer, host authority and the AI hunter")
ul(["ENet over UDP 24680, host-authoritative: the host runs the round, validates every ability request against the player's loadout, applies terrain edits and broadcasts them; guests are shown the same world (same map, same edits, same rings).",
    "Lobby shows the home-network address and a VPN (Tailscale) address with a Copy button; a session setup guide (docs/SESSION_SETUP.md) covers friends far away (VPN or a tunnel service, no router changes).",
    "Two to four players; with a single player an AI hunter hunts. Hunter rotation is random but fair; players can leave; host loss is handled.",
    "The AI hunter uses the same sensory events as a human (no privileged positions): it follows sounds and evidence, is aware of narrow tunnels, uses pursuit dig and the collapse stomp, intercepts exits, is deafened by a screech and climbs after clinging hiders.",
    "Local telemetry per round (duration, result, first detection, abilities used, chase outcomes) is written for analysis in playtests."])
p("<b>State.</b> " + DONE + " Two-peer, four-peer, rotation, respawn, voice, terrain and cling tests all pass. " + NOH + " Never tested across a real internet link with four people.")

# ------------------------------------------------------------------ quality
h2("10. Quality evidence: what the machine has verified")
p("Verified on 2026-12-17 on the exact commit this report ships with.")
table(["Check", "Result"], [
 ["Full regression (82 entries: solo, terrain, network, lobby, rounds, abilities, AI, audio, voice, authored maps, water, climbing, digging, UI, telemetry&hellip;)", "All pass. The first run found a real bug (an @rpc annotation separated from its function by a new helper, which would have left online guests unplaced); fixed, the four affected two-peer tests re-run and pass."],
 ["Bot walkability: a hider bot and a hunter bot per map, moving everywhere without digging; a map must reach 95% of its standable surface within 20 minutes of game time", "All 12 maps x 2 bots pass, 98.9% to 100%, no falls (table below)."],
 ["Spawn safety: hider and hunter bodies placed at every start, feeding and patrol point of 16 maps", "0 bad of 714 placements: nobody falls off the map or lands in the air."],
 ["Exported-build smoke test: two instances of the exported exe play a round through lobby, hunt and result", "Passes."],
])
h3("10.1 Walkability, per map")
table(["Map", "Hider bot", "Hunter bot"], [
 ["Cathedral (1000)", "100.0%  (19 stuck, 1136 s)", "99.9%  (11 stuck, 1016 s)"],
 ["Deep (2000)", "100.0%  (2, 460 s)", "100.0%  (3, 395 s)"],
 ["Warren (3000)", "98.9%  (14, 432 s)", "100.0%  (2, 293 s)"],
 ["Flooded Caverns (4000)", "99.8%  (7, 773 s)", "98.9%  (7, 665 s)"],
 ["Generated 1", "100.0%", "99.5%"], ["Generated 2", "100.0%", "100.0%"], ["Generated 3", "100.0%", "100.0%"], ["Generated 4", "100.0%", "100.0%"],
 ["Generated 5", "99.8%", "100.0%"], ["Generated 6", "99.7%", "100.0%"], ["Generated 7", "99.5%", "100.0%"], ["Generated 8", "100.0%", "99.4%"],
])
p("&ldquo;Surface&rdquo; means standable ground: gentle floor where the role's capsule fits (hiders may also crawl). The bots found real map faults that were fixed in code: a start chamber connected to the rest only through a half-metre slit (tunnels are now opened to body width, 0.84 m, still narrower than the hunter), "
  "a rubble mound steeper than a body can climb (steep floors are eased into ramps, only for rises under 1.05 m), and start places sitting half a metre inside the rock (the cause of players falling out of the map at the start: starts are now snapped to the real ground, and a safety net returns anyone below the map to the last ground they stood on).")
box("<b>Caveat.</b> The bots still report stuck events (0 to 19 per run). Many come from the bot's crude steering (wedging on a ledge, zig-zagging at a lake bank) rather than from the map, but the data cannot tell them apart. "
    "The rule agreed with the lead is that a map that cannot reach 95% in 20 minutes is the map's fault; none failed.", "warn")

# ------------------------------------------------------------------ art
h2("11. Where the art needs to improve")
p("The code and systems are in good shape for an alpha; the presentation is not. The game currently looks like a technical demo, and the sonar concept gives the art direction a hard brief: <i>every visible thing has to read as sound or touch</i>. This is the work that now has the most leverage.")
grid([("map4000_v2.jpg", "Flooded Caverns: textures stretch on curved rock, the hexagon floor pattern repeats, and masonry blocks do not follow the shape of the fallen wall."),
      ("map3000_v1.jpg", "Warren: the earth pattern reads as camouflage noise, not as soil. No sense of scale, depth or lighting.")])
grid([("creatures.jpg", "The creatures when a pulse shows them: untextured blockouts (here the hunter in the dev red). Hard to read at a glance, no animation."),
      ("lab_art.jpg", "The model art we do have: a mole, an arch and a boulder (left: the physical world; right: what the sonar shows). Blockout quality.")])
table(["Area", "Today", "What it needs"], [
 ["Art direction", "No style guide; palette chosen for gameplay readability (brown earth, yellow sediment, grey rock, purple masonry, blue water).", "A written direction: mood, palette beyond the debug colours, shape language, references, what the sonar look should feel like (organic and eerie rather than a grey tech view)."],
 ["Surface materials", "One shader with procedural patterns; flat grey masonry, blotchy earth, stretched mapping on curves, repeating hexagon floors.", "Hand-made or sculpted texture sets per material (tileable, triplanar-safe), normal detail, wear, moss, cracks; a consistent texel density."],
 ["Level art", "Authored maps are Blender primitives (pillars, arches, boxes, stairs). No props, no dressing, no landmarks that tell maps apart at a glance.", "Dressing pass per map: broken statuary, roots, bones, nests, fungus, rubble variety, hero landmarks readable through sonar."],
 ["Lighting and atmosphere", "No lighting model: the picture is a sonar overlay on flat colour. No fog, dust, particles, light shafts or depth cues.", "A mood layer that respects the blind rule: dust motes in the ping front, a glow that follows the pulse, depth falloff, subtle colour shifts per zone."],
 ["Creatures", "Two blockout glb models (hunter mole, tribe mole). No rig, no animation, no textures. Hard to read at distance.", "Final characters: silhouette design that reads when lit by a pulse, rig, animation (idle, run, creep, crawl, dig, cling, strike, caught), distinct hunter and hider families."],
 ["Effects", "Rings, pulses, vignettes and a few flashes.", "VFX pass: sonar front, dig dust and debris, stomp wave, collapse, tongue, screech, hit and catch feedback, water splashes."],
 ["UI and branding", "Code-drawn theme (bronze, masonry backdrop), simple glyph icons, no logo art, no key art, no icons for maps or players.", "Painted or illustrated UI kit following the sketches, logo, key art, per-ability icon set, map cards, avatars, controller glyphs."],
 ["Audio", "Real recordings for ambience and steps; synthesised placeholders for most abilities; no music.", "A sound pass for every ability and creature, per-map ambience beds, a score (or none by design, but then a deliberate silence), UI sounds."],
 ["Readability", "Is the colour language readable for a first-time player? Unknown.", "Tests with newcomers, then tune pulse look, ring contrast and the sound-to-picture mapping."],
])
box("<b>Recommendation.</b> Freeze scope and spend the next phase on art and audio rather than on features. Order of leverage: (1) an art direction page and a texture set for the four materials; (2) final hunter and hider characters with a minimal animation set; "
    "(3) a dressing pass on the Cathedral as the reference map, then copy the method to the others; (4) ability VFX and sounds; (5) UI illustration and logo; (6) music.")

# ------------------------------------------------------------------ gaps
h2("12. Known gaps, defects and placeholders (complete list)")
h3("12.1 Not validated by human gameplay")
ul(["Whether the chase is fun; whether the hunter is too strong or too weak; every cooldown, range and duration.",
    "Whether the sonar colour language and sound rings are readable for a first-time player; whether two abilities per role is the right choice.",
    "Online play across a real internet link with 3 or 4 people; latency feel.",
    "The collision feel against walls (a jitter fix was measured numerically, not confirmed by a person).",
    "The sound design of voice chat with a group; the new water look in a long session."])
h3("12.2 Unresolved technical problems")
ul(["The bots report stuck events (see 10): some may be real ledges about 1 m high or lake-bank mounds a player could also get stuck on. The 95% rule passes everywhere; the stuck events are not zero.",
    "One AI test (<code>ai_tunnel_test</code>) failed intermittently in earlier runs, including with the latest terrain changes switched off; it passed in the full regression. It is a flake, not a known bug.",
    "The tongue pull could not be captured in a convincing screenshot; it is covered by tests only.",
    "The AI hunter never fires the tongue in a scripted chase.",
    "A human hunter's cling was not reproduced by hand; it works in tests (the AI hunter got a climb ability instead).",
    "The lobby's seed box shows 1000 for variant 0 (cosmetic).",
    "The repository has no licence file yet."])
h3("12.3 Placeholders and missing features")
ul(["Controller support, key rebinding, a proper settings page for graphics.", "Music; most special-move sounds; creature animation; texture art.", "Account/friends/matchmaking: sessions are by address (VPN or tunnel).",
    "Mid-round loadout changes do not exist by design (fixed once the round starts)."])

# ------------------------------------------------------------------ roadmap
h2("13. Proposed next steps (no change to core design)")
table(["Step", "Why", "Who"], [
 ["Closed session of 3 to 4 people with the tester package", "Answer the feel questions in 12.1; one balance pass", "Team and friends"],
 ["Art direction page, texture sets, characters (section 11)", "Biggest remaining gap for an outside audience", "Art"],
 ["Sound pass: ability sounds, per-map ambience, music decision", "Sound is the main sense", "Audio"],
 ["Add the map-coverage bots to continuous checks", "Any new or edited map must still reach 95%", "Engineering"],
 ["Licence and public-repository hygiene", "The repository is now public", "Lead"],
])
p("Per the lead's rules: no new abilities, roles, modifiers, objectives or progression until these steps are done.")

# ------------------------------------------------------------------ appendix
h2("14. Appendix")
h3("14.1 Run and build")
ul(["Open the project in Godot 4.7.2 and press F5, or run the exported <code>TheBlindTribes.exe</code>. <code>Play.bat</code> starts it.",
    "Tester package: <code>tools/make_tester_build.ps1</code> builds <code>build/BlindTribes-Playtest.zip</code> (exe, Play.bat, handout, session setup, voice notes).",
    "Full regression: <code>tests/run_all.ps1</code>. Bot walkability: <code>tests/map_coverage_test.tscn</code> (about 40 minutes for all maps). Spawn safety: <code>tests/spawn_safety_test.tscn</code>.",
    "Screenshots in this report: <code>tests/alpha_shots.tscn</code> and <code>tests/round_shots.tscn</code> (windowed). Report generator: <code>docs/make_alpha_report.py</code>.",
    "Authored maps: <code>docs/MAPS.md</code> (Blender to baked <code>.btmap</code>)."])
h3("14.2 Repository map")
table(["Folder", "Contents"], [
 ["scripts/, autoload/", "Players, round manager, AI hunter and prey, sensory bus, perception renderer, voice chat, HUD, UI theme"],
 ["terrain/", "Voxel volume, cave generator, authored-map loader, navigation, digging, pools, ruins"],
 ["scenes/, shaders/", "Menu, lobby, main scene, labs; the perception, terrain and water shaders"],
 ["maps/, art/maps/, tools/blender/", "Baked maps, Blender sources and bake scripts"],
 ["assets/", "Audio (CC0 recordings with credits), models, UI images"],
 ["tests/", "97 test scenes, run scripts, screenshot and bot tools"],
 ["docs/", "Handouts, design notes, earlier reports (PDF) and this report"],
])
h3("14.3 Credits")
p("Real recordings are CC0 / public domain from OpenGameArt (see <code>assets/audio/real/CREDITS.txt</code> and <code>assets/audio/voice/CREDITS.txt</code>). Engine: Godot 4.7.2.")

doc = '<html><head><meta charset="utf-8"><title>The Blind Tribes - Alpha report</title><style>' + CSS + '</style></head><body>' + '\n'.join(parts) + '</body></html>'
with open(OUT, "w", encoding="utf-8") as f:
    f.write(doc)
print("wrote", OUT, len(doc))
