# Builds docs/report14.html (the full game-state report). Run from the project root: python docs/make_report14.py
H = []


def a(x):
    H.append(x)


def fig(name, cap, w=100):
    a(f'<figure style="width:{w}%"><img src="report14/{name}.jpg"><figcaption>{cap}</figcaption></figure>')


def row2(n1, c1, n2, c2):
    a(f'<div class="two"><figure><img src="report14/{n1}.jpg"><figcaption>{c1}</figcaption></figure>'
      f'<figure><img src="report14/{n2}.jpg"><figcaption>{c2}</figcaption></figure></div>')


def table(head, rows, cls=""):
    a(f'<table class="{cls}"><tr>' + ''.join(f'<th>{h}</th>' for h in head) + '</tr>')
    for r in rows:
        a('<tr>' + ''.join(f'<td>{c}</td>' for c in r) + '</tr>')
    a('</table>')


def tag(t, k):
    return f'<span class="tag {k}">{t}</span>'


OK = tag("DONE", "ok")
PART = tag("PARTIAL", "part")
NO = tag("MISSING", "no")
UNV = tag("NOT VERIFIED BY PEOPLE", "unv")

a('''<!DOCTYPE html><html><head><meta charset="utf-8"><title>The Blind Tribes - Full Game State Report</title><style>
@page{size:A4;margin:14mm 13mm}
body{font-family:Segoe UI,Arial,sans-serif;font-size:10.3pt;line-height:1.42;color:#1d1d22}
h1{font-size:25pt;margin:0 0 4px;color:#3b2a10}h2{font-size:16pt;border-bottom:2px solid #c9a15a;padding-bottom:3px;margin-top:22px;color:#4a3414;break-after:avoid}
h3{font-size:12pt;margin:15px 0 4px;color:#5a4220;break-after:avoid}h4{font-size:10.5pt;margin:10px 0 2px;break-after:avoid}
p{margin:5px 0}ul,ol{margin:4px 0 6px 18px;padding:0}li{margin:2px 0}
figure{margin:8px 0;break-inside:avoid}img{width:100%;border:1px solid #888;display:block}figcaption{font-size:8.6pt;color:#444;margin-top:2px}
.two{display:flex;gap:8px}.two figure{flex:1;margin:6px 0}
table{border-collapse:collapse;width:100%;margin:7px 0;font-size:9pt;break-inside:auto}th{background:#efe3c8;text-align:left}td,th{border:1px solid #bbb;padding:3px 5px;vertical-align:top}tr{break-inside:avoid}
.tag{font-size:7.5pt;font-weight:700;padding:1px 5px;border-radius:3px;color:#fff;white-space:nowrap}.ok{background:#2d7d3a}.part{background:#b87a10}.no{background:#b02a2a}.unv{background:#5a4aa0}
.box{border:1px solid #c9a15a;background:#fbf5e6;padding:7px 10px;margin:8px 0;break-inside:avoid}.warn{border-color:#b02a2a;background:#fbeaea}
.cover{height:240mm;display:flex;flex-direction:column;justify-content:center}.pb{break-before:page}
code{background:#eee;padding:0 3px;font-size:9pt}.small{font-size:8.6pt;color:#444}
.score td:nth-child(2){font-weight:700}
</style></head><body>''')

# ---------------- cover
a('''<div class="cover"><div class="small">Prototype status report 14 &middot; full game-state report for the lead</div>
<h1>THE BLIND TRIBES</h1><div style="font-size:15pt;margin-bottom:14px">Complete state of the game, screen by screen, and what is left before outside beta testers</div>
<p>Engine: Godot 4.7.2 (GDScript) &middot; Platform: Windows &middot; Mode: one hunter against one to three hiders, two to four players, host-authoritative online (ENet) or solo against an AI hunter.</p>
<p>This report covers everything that exists today: every screen, every ability, the sensory system, digging, the four maps, water, ruins, the creature models, audio, networking, the AI hunter, the automated test suite and the tester package. For each part it says what it is, how it works, what is verified by automated tests and what is <b>not</b> verified by people yet. Every screenshot is a real capture from the running game (windowed render); the exceptions are flagged in the captions and in section 14.3.</p>
<div class="box"><b>Reading guide.</b> ''' + OK + ''' means built and covered by automated tests. ''' + PART + ''' means built but incomplete or placeholder quality. ''' + NO + ''' means not built. ''' + UNV + ''' means no human has judged feel, balance or readability yet; that is separate from whether it works technically. Numbers marked PROVISIONAL are first guesses that only play sessions can settle.</div>
<div class="box warn"><b>Standing rule for this whole report:</b> no playtest has been run on the new direction yet. Every statement about how the game <i>feels</i> is a hypothesis. Section 12 lists what must be checked by people before an outside beta, and section 13 the decisions we need from the lead.</div></div>''')

# ---------------- 1 exec summary
a('<h2 class="pb">1. Executive summary</h2>')
a('''<p><b>What the game is now.</b> An asymmetric hide-and-seek party game in a lightless underground. Nobody sees in the conventional way. One player is the <b>hunter</b> (big, strong, slow to dig, armed with stomp, roar, ground listening, trail reading and a pursuit dig); up to three are <b>hiders</b> (small, quick, able to dig narrow tunnels, crawl through crevices, cling to walls and ceilings, glide, throw stones, screech, send false calls, burrow in an emergency and hush). Everyone perceives the world through sound rings, ground vibration and short sonar pulses that draw the rock in colour by material. A round is 20 s of hiding plus a 4 minute hunt. Two hits catch a hider; caught hiders keep listening through the hunter's ears. Points reward captures, survival, close calls and decoys.</p>
<p><b>Where we are, honestly.</b> The game is a <b>complete, playable vertical slice</b>: menu, lobby, rounds, rotation of the hunter, scoring, end screen, four named maps, digging with consequences, nine special abilities, a sensory renderer, real audio in part, an AI hunter, online play, an automated suite of 58 test entries and an exportable tester package. It is <b>not yet a tested game</b>: the whole direction reset (digging imbalance, pursuit dig, stomp collapse, hush, new controls, new palette, models in the world) was built in a few days and verified by automated tests only. The biggest risk is not missing features but unknown feel: is the chase fun, is the hunter too strong or too weak, is the sonar colour language readable for a first-time player.</p>''')
a('<h3>Maturity scorecard</h3>')
table(["Area", "Rating", "Short reading"], [
    ["Core round loop (host, lobby, hide, hunt, result, rotation)", "Solid " + OK, "Works online and solo, covered by two-peer tests. Rotation is fair by construction; scoring provisional."],
    ["Hider toolkit (screech, false call, burrow, hush, stones, crawl, cling, glide)", "Feature complete " + OK + " " + UNV, "Every move has a tell, a cost and a cooldown. Balance numbers are guesses."],
    ["Hunter toolkit (strike, stomp, roar, listen, trail, pursuit dig)", "Feature complete " + OK + " " + UNV, "Pursuit dig and tunnel collapse are new; measured numerically, never played by humans."],
    ["Digging and tunnel chase", "Implemented " + OK + " " + UNV, "Hider tunnel 1.1 m wide, hunter body does not fit; pursuit dig breaks through. Needs a live chase to judge."],
    ["Sensory rendering and map language", "Implemented " + OK + " " + UNV, "Colour per material, pulses, memory, silhouettes. Readability for newcomers is the open question."],
    ["Maps and gimmicks", "Four themes " + PART, "Themes differ by generator parameters (pool count, ruin count, room shape, rock mix). They are variations of one generator, not hand-designed arenas."],
    ["Creature and environment art", "Blockout in the game " + PART, "Mole silhouettes and ruin pieces are integrated but are untextured blockouts; no animation."],
    ["Audio", "Mixed " + PART, "Real CC0 recordings for several groups; many special-move sounds are still synthesised placeholders. No music, no voices."],
    ["UI and menus", "Usable " + PART, "Themed HUD, ability bar, overlays. Menu is functional, not designed. No key rebinding, no player names."],
    ["Networking", "Solid " + OK + " " + UNV, "Host-authoritative, tested with two headless peers. Never tested over a real link with four people."],
    ["AI hunter", "Basic " + PART, "Uses the same sensory events as a player (no privileged positions). Does not use pursuit dig or collapse yet."],
    ["Automated quality", "Strong " + OK, "58 suite entries; last full run: 57 passed, 1 failed (caused by the new scoring; test fixed and re-run: passes). The whole suite has not been re-run after that one fix."],
    ["Tester package", "Ready " + OK, "One zip, Play.bat, smoke-tested after export."]], "score")
a('''<div class="box"><b>Recommendation in one paragraph.</b> Do not widen scope. The step that moves maturity most is <b>a small closed session of 3 to 4 people</b> (internal, not an external beta) to answer the five open feel questions in section 12, then one balance pass, then a real art and audio pass. An external beta before that would mostly generate feedback about things we already know are provisional (placeholder sounds, blockout art, untuned numbers) and would hide the feedback we actually need (is the chase fun, is the sonar readable).</div>''')

# ---------------- 2 identity
a('<h2 class="pb">2. Identity, rules and round structure</h2>')
a('''<h3>2.1 Pitch</h3><p>A blind hide-and-seek and tag game under the earth, in the family of Prop Hunt and Witch It: simple to explain (&ldquo;one hunts, the rest hide; you cannot see, only hear and feel&rdquo;), with the depth coming from sound, digging and deception. The underground identity borrows from Deep Rock Galactic (tunnels, rock, material colours) and the creature design from Grounded (small, readable animals in a large hostile space). It is deliberately <b>not</b> a survival sim: the old co-op, food, lineage and rescue design is archived (git tag <code>coop-food-final</code>, branch <code>archive/coop-food</code>) and is not part of this game.</p>''')
a('<h3>2.2 A round, step by step</h3>')
table(["Phase", "Length", "What happens"], [
    ["Lobby", "until ready", "Host picks the cave seed (which also picks the map theme). Everyone presses ready. Each round one player is chosen as hunter, rotating so everyone hunts once before anyone hunts twice."],
    ["Hiding", "20 s", "Hiders spawn far from the hunter (about 35 m in tests) and run, dig or crawl away. The hunter is held in place and cannot hear anything."],
    ["Hunt", "4 min (provisional; the lead asked for 3 to 5)", "Hunter released. A strike has a 0.35 s committed wind-up, then hits where aimed. First hit wounds (red screen edges), second hit catches. Caught hiders become spectators listening through the hunter's ears."],
    ["Result", "until next round", "Table with role, fate, points, running total, leader. Host chooses next round, rematch (scores zeroed) or back to lobby. Guests mark ready."]])
a('<h3>2.3 Scoring (PROVISIONAL)</h3>')
table(["Who", "Points", "Why"], [
    ["Hunter", "1 per hider caught", "Rewards catching, not just surviving the clock."],
    ["Hider", "2 for finishing free", "Survival is worth more than one capture, so hiding is not a losing role."],
    ["Hider", "+1 per close call (max 2 per round)", "The hunter planted a strike within 4 m and the hider was still unhurt 1.6 s later (judged after the strike resolves, so a landed hit never counts)."],
    ["Hider", "+1 per decoy followed (max 2 per round)", "A false call that the hunter walked to within 4 m within 8 s. Deception that works is rewarded; spamming false calls earns nothing because of the cap and the requirement that the hunter actually follows."]])
a('<p class="small">Win condition: the hunter wins if everyone is caught; the hiders win if at least one is free when the timer ends. Scoring and timer are provisional and unverified by people.</p>')

# ---------------- 3 screens
a('<h2 class="pb">3. Every screen, in the order a player meets them</h2>')
a('<h3>3.1 Main menu</h3>')
fig("menu", "Main menu. Host, Join, solo against the AI, How to play, Audio settings, Advanced options (developer features), Quit.", 70)
a('''<p><b>What it does.</b> Host opens a lobby and shows the address to give friends. Join asks for the host address. Solo drops you in a round as a hider against the AI hunter. How to play is a help page generated from the same text as the playtest handout (so the two cannot drift apart). Audio settings open the mixer (also F4 in game). Advanced options reveal developer-only items (handcrafted reference cave, developer labels).</p>
<p><b>State.</b> ''' + PART + ''' Functional and consistent with the HUD theme, but there is no logo, no background, no music, no animation. It tells a first-time player what to press but not what the game is.</p>''')
row2("join", "Join screen: address field, port optional.", "adv", "Advanced options expanded: developer toggles hidden from normal players.")
a('<h3>3.2 Lobby</h3>')
fig("lobby", "Lobby with four slots, readiness per player, the map's name and one-line gimmick, the cave seed, the idle-call option and the host's Start button. (The network addresses on the first two lines were blacked out for this report; the real lobby shows them with a Copy button.)", 78)
a('''<p><b>What it does.</b> Shows the address friends need (home network, and a VPN such as Tailscale for friends far away), four player slots (&ldquo;waiting for someone to join&rdquo; until filled), who is ready, the map theme for the chosen seed, an optional rule (&ldquo;a hider who stays still for 30 s calls out by itself&rdquo;, an anti-camping rule), and the buttons. The host can start only when everyone present is ready. If the host starts alone, an AI hunter hunts them.</p>
<p><b>State.</b> ''' + OK + ' ' + PART + ''' Works and is tested. Missing: player names (slots are numbers), a map list to choose from (maps are chosen by seed number; seed mod 4 selects the theme).</p>''')
a('<h3>3.3 Hiding phase (hider view)</h3>')
fig("hiding", "Hider during the 20 s hiding period. The top banner explains the phase; the bottom bar states the role and the two most important hints; the ability bar shows loud sonar (LMB), dig (RMB), quiet sonar (1), screech (2), false call (3), burrow (4), hush (5). The black screen with brown outlines is the normal view: only the nearby walls are traced.", 100)
a('''<p><b>What you see.</b> Almost nothing, by design. A faint trace of the surfaces right around you (the &ldquo;near field&rdquo;), drawn brown because this is earth. Everything else you must find by listening and by spending a sonar.</p>''')
a('<h3>3.4 The hunt (hider view)</h3>')
fig("hunt_hider", "Hunt phase, hider view, in a cave with grey rock. The banner changes to the countdown. Sound rings and labels give direction hints, never the source's exact position. The blue disc is a pool.", 100)
a('<h3>3.5 The hunt (hunter view)</h3>')
fig("hunter_hud", "Hunter HUD at 1280x720: nine cards (LMB loud sonar, RMB dig, 1 quiet sonar, 2 strike, 3 stomp, 4 roar, 5 listen, 6 trail, 7 pursuit dig). A number on a card is the seconds until it can be used again. The coloured outlines are the geology seen through a loud sonar pulse.", 100)
fig("hunter_small", "The same HUD at 960x540: the bar scales down and stays readable.", 70)
a('''<p><b>Design rule behind the bar.</b> Every ability shows on its card what it is, which key triggers it and when it will be ready again, so a player never has to look at a manual mid-round. Cards the role does not have are hidden, so the hider bar has seven cards and the hunter bar nine.</p>''')
a('<h3>3.6 Overlays that report your own state</h3>')
row2("listen", "Listening to the ground (hunter, key 5): cool blue edges and slow rings from the centre. The hunter cannot move for 4 s but feels footsteps and digging much further.", "overload", "Senses overwhelmed (a hunter that heard a screech): the screen flashes and the label explains why you can neither hear nor see for a moment. The flash fades over the last 40 % of its duration. (Capture taken at the start of the flash: nearly white.)")
a('<h3>3.7 Being caught</h3>')
fig("caught", "A hider that was caught: title, round stats and buttons. Behind the panel the world continues, dimmed. Caught hiders keep listening through the hunter's ears until the round ends. (In this capture the stats panel is empty because the capture harness forced the state; real rounds fill it, see 3.8.)", 80)
a('<h3>3.8 Result screen</h3>')
fig("result", "Result screen of a four-player round. Title, summary line, one row per player: role, fate, points earned, running total, moves used. The host also gets Next round, Rematch and Back to lobby; guests get a readiness button. <b>The numbers in this capture are illustrative</b> (the harness filled the real report structure with sample data so the layout of a full round can be shown); the layout and the text come from the real code.", 86)
a('''<p><b>Known nits.</b> &ldquo;1 close calls&rdquo; should read &ldquo;1 close call&rdquo; (singular not handled). The panel is plain text, not a table, so columns do not align. There is no winner highlight. ''' + PART + '</p>')

# ---------------- 4 controls & abilities
a('<h2 class="pb">4. Controls and every ability</h2>')
a('<h3>4.1 Controls</h3>')
table(["Input", "Action", "Notes"], [
    ["W A S D", "Move", "Shift = run (loud), Ctrl = creep (quiet)"],
    ["Space", "Jump; again next to a wall or ceiling: cling and walk along it; hold while falling: glide", "Cling can be broken by a stomp (audible slip)"],
    ["Left mouse", "Loud sonar", "Reveals 34 m, audible to everyone within 48 m. 6 s recharge. Seeing is a risk."],
    ["1", "Quiet sonar", "Short range, silent, 8 s recharge"],
    ["Right mouse (hold)", "Dig", "Not an ability: no cooldown. Earth, sediment, soft rock. Hard rock and masonry cannot be dug. Digging is loud and shakes the ground."],
    ["2", "Hider: screech. Hunter: strike", "Strike: 0.35 s wind-up, about 1.4 s recovery, 3 m lunge while running"],
    ["3 4 5", "Hider: false call, burrow, hush. Hunter: stomp, roar, listen", "Hunter also 6 trail and 7 pursuit dig"],
    ["G", "Throw a stone", "3 in the pouch, one returns every 25 s. Clacks where it lands: a decoy sound."],
    ["C", "Crawl through narrow crevices", "Hiders only; the hunter does not fit"],
    ["Esc / F4 / F6 / F3", "Menu / audio mixer / map memory on-off / developer labels", "The menu does not pause an online game"]])
a('<h3>4.2 Hider moves</h3>')
table(["Move", "Key", "Cooldown", "Purpose", "Tell", "Cost / risk", "Counter"], [
    ["Screech", "2", "25 s", "Interrupt a chase: a hunter that hears it is overwhelmed (cannot hear or see) for a few seconds. Also cuts a pursuit dig short.", "A loud ring and sound: your position is roughly revealed to everyone in earshot.", "Long cooldown; gives away where you are.", "A hunter out of range is unaffected; one that arrives before the effect ends strikes where the sound was."],
    ["False call", "3", "10 s", "Send a fake hider sound ahead of you to pull the hunter the wrong way.", "Sounds like a hider call, placed up to 14 m away.", "Cheap, but earns points only if the hunter follows.", "Roar, listen and trail give the hunter independent evidence."],
    ["Emergency burrow", "4", "30 s", "Dig about 2.4x faster for 5 s to escape a cornered position.", "Very loud digging and heavy ground shake.", "Everyone in range hears and feels it; you are committed to a direction.", "Stomp can collapse the fresh tunnel (with warning); pursuit dig follows."],
    ["Hush", "5", "20 s", "Disappear while the hunter passes: a fifth of the noise for up to 7 s.", "Nothing, which is the point. The HUD shows HUSHED.", "Cannot start while moving or digging; ends the moment you move or dig. Does not silence sonar, calls or screech.", "A hunter standing close still feels you; trail and listen read earlier noise."],
    ["Stone throw", "G", "25 s per stone", "Decoy sound, a way to seem to be elsewhere.", "A clack where it lands.", "Limited to 3 stones.", "A hunter that waits learns nothing new."],
    ["Crawl, cling, glide", "C, Space", "none", "Reach places the hunter cannot: crevices, ceilings, long drops.", "Different step sounds; clinging is quiet.", "Slow in crevices; clinging is broken by a stomp.", "Stomp, roar, hunter sonar down a crevice."]])
a('<h3>4.3 Hunter moves</h3>')
table(["Move", "Key", "Cooldown", "Purpose", "Tell", "Cost / risk", "Counter"], [
    ["Strike", "2", "about 1.4 s recovery", "Catch a hider within reach; two hits catch.", "Audible thud at the start of the 0.35 s wind-up; half speed during it.", "Committed: a hider that steps away takes no hit; long recovery.", "Move aside after the thud; tunnels too narrow for the hunter."],
    ["Stomp", "3", "14 s", "Shake hiders off walls and ceilings; collapse recently dug hider tunnels (up to 3 within 14 m) after a warning.", "Heavy impact sound; a crack warning 1.4 s before a collapse.", "Loud; collapse never lands within 3 m of a player (re-checked at collapse time), so no entrapment.", "Leave the tunnel on hearing the crack; do not cling in the open."],
    ["Roar", "4", "18 s", "Make nearby hiders cry out, giving their direction.", "A large sound every hider in range hears.", "Reveals the hunter's own position.", "Stay out of range."],
    ["Listen", "5", "10 s", "Feel footsteps and digging much further for 4 s.", "Hunter freezes; blue edges on its screen.", "Cannot move for 4 s: vulnerable to a screech or a decoy that wastes it.", "Stand still or hush while it listens."],
    ["Trail", "6", "20 s", "Investigate old digging: shows where hiders dug in the last 90 s.", "A short sound and marker.", "Shows digging only, not where the hider is now.", "Dig and then move elsewhere; false calls."],
    ["Pursuit dig", "7", "22 s", "Follow a hider into a narrow tunnel: 5 s of very fast claws that open a body-wide tunnel.", "A plant sound and a very loud dig (1.8x radius).", "Rooted while digging, loud, long recharge. Cut short by a screech.", "Screech; switch tunnels; have a second route."]])

# ---------------- 5 sensory
a('<h2 class="pb">5. The sensory system: how a blind game is drawn</h2>')
a('''<p>The world is black. Everything you perceive is a <b>deliberate effect</b> in one full-screen shader (a post-process on a quad parented to the camera). That is what guarantees there is no conventional vision: art assets exist as depth and normals only, and the shader decides what to draw from them.</p>
<h4>The channels</h4><ul>
<li><b>Near field.</b> Faint outlines of surfaces close to you, always on.</li>
<li><b>Quiet sonar (1).</b> A short pulse that draws walls to a short distance; silent.</li>
<li><b>Loud sonar (LMB).</b> A long pulse (34 m); everyone within 48 m hears it. Creatures inside it leave a short silhouette; pulses show only what the pulser could see (no X-ray through rock).</li>
<li><b>Sound rings.</b> Every sound a creature perceives leaves a white ring on nearby surfaces (a direction hint, not the source). Labels such as CRICKET or WORLD AMBIENT say what class of sound it was.</li>
<li><b>Tremors.</b> Footsteps and digging travel through the ground: double rings on floors only, to a much longer distance than airborne sound. This is why the hunter's listening move is useful.</li>
<li><b>Map memory.</b> Everything a pulse has shown is kept as a very faint drawing (per cell, last seen), so a player builds a mental map. F6 switches it off.</li></ul>''')
a('<h3>5.1 Colour language (changed to the lead\'s palette in this milestone)</h3>')
table(["Material", "Colour", "Gameplay meaning"], [
    ["Earth", "brown", "Diggable, the default fill of the cave"],
    ["Sediment", "yellow", "Diggable, soft, quick to dig"],
    ["Soft rock", "grey", "Diggable, slow"],
    ["Hard rock", "brighter, cooler grey", "Cannot be dug: a wall for everyone"],
    ["Ancient masonry", "purple", "Cannot be dug: ruin walls, chokepoints"],
    ["Water", "blue (filled disc with ripple rings)", "Wading; splashes are audible; no digging in water"],
    ["Sound rings", "white", "Never confused with geology"]])
row2("sonar1", "A loud sonar pulse in the hider view: the bright front travelling over the walls; brown contour lines for earth.", "sonar2", "The same view a moment later: the contour language is consistent, so a player learns to read slope and distance from line spacing.")
row2("mem1", "Map memory, step 1: a call has just been made; the nearby tunnel is drawn (cave with grey rock).", "mem2", "Step 2, after walking and waiting: the earlier drawing persists faintly with the freshest parts brightest; the label CRICKET is the last heard noise.")
a('''<p><b>State.</b> ''' + OK + ' ' + UNV + ''' The language is consistent and the colours now match the lead's brief. Questions only people can answer: is grey rock distinguishable enough from white sound rings on a laptop screen? Does a new player understand within one round that brown means &ldquo;I can dig here&rdquo;?</p>''')
a('<h3>5.2 Creatures: silhouette effects only</h3>')
fig("creatures", "The creature models as the player sees them: the hunter mole (red, ridged back, big claws) and the tribe mole, rendered through an outline shader that is depth-tested, so walls still hide them. A silhouette appears only when a pulse reveals it or when a creature is within 1 m (contact sense). In this capture they were placed close, with the developer view off; the tribe mole is dim by design.", 100)
a('''<p>The hunter and tribe mole models (mole-like, heavy digging forelimbs, vestigial wing membranes, sensory snout) are <b>integrated in the real game</b>: they replace the earlier capsules as the silhouette mesh. They are blockouts without animation or texture; the glowing-rim shader hides that, which is also a deliberate art choice, and the lead's requirement that models never grant conventional vision is satisfied structurally.</p>
<p><b>Not checked:</b> whether the model faces the direction of travel in every case (facing follows the creature's yaw, but the model's forward axis was never visually verified); whether the hunter's silhouette reads as clearly bigger than a hider's at typical distances; in this capture the shapes are hard to read at a glance, which suggests the outline shader needs tuning for readability.</p>''')

# ---------------- 6 digging & tunnels
a('<h2 class="pb">6. Digging, tunnels and the chase</h2>')
a('''<p>The lead's first priority was the digging imbalance: a hider that can dig away was too safe. The solution is a set of coupled rules rather than one number:</p><ul>
<li><b>Hider tunnels are narrow</b> (1.1 m wide). A bite takes 0.6 s in earth; hard rock cannot be dug.</li>
<li><b>The hunter's body does not fit</b> (a bigger capsule: radius 0.42 m, height 1.25 m). Measured: in 3 s the hunter walking into a hider tunnel gains 0.71 m while the hider digging gains 3.46 m.</li>
<li><b>The hunter can dig, but slowly.</b> Plain digging takes 1.8 s per bite (1.88 m in 5 s) and carves a wide tunnel.</li>
<li><b>Pursuit dig (key 7)</b> is the committed answer: 0.25 s per bite for 5 s (8.19 m in 4.5 s), very loud (9 m air radius against 5 m for a hider's dig), rooted, 22 s recharge, cancelled by a screech.</li>
<li><b>Stomp collapses tunnels.</b> After an audible crack and 1.4 s, up to three recent hider dig points within 14 m are filled with sediment. The collapse never lands within 3 m of any player (checked again at collapse time), so nobody is ever buried: no entrapment, no griefing.</li>
<li><b>Disturbance trail.</b> Hider digs are recorded for 90 s and the hunter's Trail move reads them. Digging is never free of information.</li></ul>''')
row2("tun1", "Loud sonar from the mouth of a freshly dug hider tunnel (hider view): the new passage is a ring of outlines, much narrower than the natural tunnels.", "tun2", "Inside the tunnel: the octagonal cross-section shows the narrow bore; the near field traces the walls just ahead.")
fig("tun3", "Overview of the dug tunnel with a side branch, in the Crossroads map (hider view at the tunnel mouth). The branch is how a hider makes an alternate route, and why a pursuing hunter has to guess which way.", 80)
row2("tunb3", "A second seed (3, flooded caverns): the same tunnel in a different rock mix; grey outlines show harder rock around the bore.", "tunb1", "The same tunnel from its mouth after a loud call.")
a('''<p><b>Tests.</b> <code>dig_balance_test</code> (bite times, advance distances, loudness, recharge, screech cancels pursuit dig), <code>collapse_test</code> (12 checks: crack warning, safety, no burial), <code>dig_sense_test</code>, <code>sonar_dig_test</code>, <code>dig_bounds_test</code>, and the two-peer terrain network test (digs and collapses replicate identically). ''' + OK + '''</p>
<p><b>Not verified:</b> the actual chase. The numbers say the hider keeps ahead in a tunnel and the hunter needs the pursuit dig, a screech or a collapse to change that; whether this makes a chase <i>exciting</i> rather than a chore is exactly what a session must show. The AI hunter does not yet use pursuit dig or collapse, and its behaviour in narrow tunnels has not been analysed.</p>''')

# ---------------- 7 maps
a('<h2 class="pb">7. Maps, water and ruins</h2>')
a('''<p>The map is generated from a seed and is identical on every peer. The seed also picks a <b>theme</b> (seed mod 4); each theme changes the generator's parameters so the four maps feel different. The lobby shows the theme name and a one-line gimmick. The captures below are from the developer reveal-all view (geometry visible without a pulse) unless the caption says otherwise.</p>''')
table(["Theme", "Seeds", "Generator character", "Pools", "Ruins", "Gimmick for players"], [
    ["Crossroads (classic)", "1, 5, 9&hellip;", "100x100 cells, 8 rooms, loops and a long run", "2", "2", "Balanced reference map."],
    ["Burrow warren", "2, 6, 10&hellip;", "120x120, 10 small rooms, winding passages, 3 loops, soft rock mix", "1", "1", "Soft earth: digging shortcuts and escape tunnels are cheap, and so are collapses."],
    ["Flooded caverns", "3, 7, 11&hellip;", "130x130, 7 rooms with big open chambers, pillars, harder rock", "4", "2", "Four pools: splashes and ripples mislead the ears."],
    ["Ancient ruins (galleries)", "4, 8, 12&hellip;", "140x100, long galleries, many decorations, harder rock", "2", "5", "Five masonry walls that cannot be dug and that creak: natural chokepoints."]])
a('<h3>7.1 Crossroads (seed 1)</h3>')
row2("geo1_0", "A chamber with several exits.", "geo1_2", "A passage junction in brown earth.")
fig("pool1", "A grotto pool in the Crossroads map after a loud call (real view): the blue disc with ripple rings is water; the yellow-green lines on the wall are sediment.", 90)
a('<h3>7.2 Burrow warren (seed 2)</h3>')
row2("geo2_1", "Narrow passages typical of the warren; sediment (yellow) is common.", "geo2_2", "A junction with long straight passages: several options to double back.")
fig("pool2", "The single pool of the warren, with grey harder rock around the basin (real view).", 90)
a('<h3>7.3 Flooded caverns (seed 3)</h3>')
row2("geo3_0", "A large open chamber: more room to run, less cover.", "geo3_2", "A passage opening into a cavern, with a ruin fragment in purple at the top.")
fig("pool3", "One of four pools of the flooded caverns (real view).", 90)
a('<h3>7.4 Ancient ruins (seed 4)</h3>')
row2("geo4_1", "A ruin gallery: purple masonry walls (cannot be dug) and a broken arch drawn only as outline.", "ruin_2", "Reveal-all view: the ruin arch with two pillars, a boulder and decorations. The bright white cones are stalagmites, bright only in this developer view.")
row2("ruin_0", "A ruin wall stretch with the arch in front.", "ruin_4", "Another ruin of the same map.")
a('''<h3>7.5 How water works</h3><ul><li>Pools are side chambers dug into the floor, closed to path-finding for creatures but wadeable by players.</li><li>Wading is slower and splashes are heard (<code>ambient_lap</code> emitters on every pool); digging in water is not possible.</li><li>On sonar water is a blue filled disc with ripple rings, so it can never be confused with rock.</li><li>Creatures wade; this is covered by <code>water_gen_test</code> and the wading suites.</li></ul>
<h3>7.6 Ruins</h3><p>Ruins are stretches of wall in several rooms where the rock is replaced by masonry: it cannot be dug and is drawn purple. At each one stands a real arch model (about 2.5 m wide, 3 m tall) and a boulder, both solid (trimesh collision; the arch's doorway can be walked through) and drawn black, so they exist only in the sensory pass. Each ruin also emits a slow creak (a real recording pitched down) every 24 s as an ambient landmark that is <b>not</b> a beacon: it only says &ldquo;a ruin is there&rdquo;, and hunters and hiders hear it equally.</p>
<h3>7.7 What the maps still lack</h3><ul>
<li>The four themes are <b>parameter variations of one generator</b>. They have no hand-designed set pieces and no guaranteed number of alternate routes per room; junctions and loops come from the generator's &ldquo;loops&rdquo; parameter, not from design intent.</li>
<li>The lead's <b>vertical cavern</b> (climbable surfaces, gliding focus) exists only as the general cling and glide movement; no map is built around it.</li>
<li>The <b>flooded cavern gimmick</b> (misleading disturbances) relies on four pools and ambient laps; there is no special ripple-decoy behaviour yet.</li>
<li>No theme-specific ambience (the reverb adapts to room openness on every map, but themes share the same ambient bed).</li></ul>''')

# ---------------- 8 audio
a('<h2 class="pb">8. Audio</h2>')
a('''<p>Sound is the main sense, so audio is a gameplay system. The <code>SoundBank</code> chooses a sound for every event by type and variant; real CC0 recordings (credited in <code>CREDITS.txt</code>) are used where they exist and synthesised sounds elsewhere.</p>''')
table(["Group", "Source today", "State"], [
    ["Footsteps, stone landings, drips, water laps, stream", "Real recordings", "Real " + OK],
    ["Ruin creaks", "Real door-hinge recording pitched down", "Real " + OK],
    ["Dig sounds, rock impacts", "Mix of real recordings and synthesis", "Partly real " + PART],
    ["Cave-in and rock-breaking recordings", "Downloaded, credited, not yet connected to an event", "Not wired " + PART],
    ["Screech, false call, hider calls", "Synthesised", "Placeholder " + PART],
    ["Hunter roar, strike thud, plant", "Synthesised", "Placeholder " + PART],
    ["Grip-loss slip, burrow, listen, hush", "Synthesised", "Placeholder " + PART],
    ["Music", "None", "Missing " + NO],
    ["Creature voices", "None", "Missing " + NO]])
a('''<p><b>Room reverb.</b> The master bus gets a reverb whose size follows the openness around the listener (ten horizontal rays and an upward ray, 24 m maximum, updated every 0.4 s), so a tunnel sounds tight and a cavern sounds large. It is a real cue about where you are in the map. ''' + OK + ' ' + UNV + '''</p>
<p><b>What the lead asked for and we do not have yet:</b> a distinct hider voice and screech, a hunter voice and roar with identity, digging per material at final quality, water and cave ambiences per theme. This needs either more CC0 sources (a hunt for creature vocals) or a recording session; it is an art-pipeline item, not a code item.</p>''')

# ---------------- 9 net & AI
a('<h2 class="pb">9. Multiplayer, host authority and the AI hunter</h2>')
a('''<h3>9.1 Networking</h3><ul>
<li>ENet, host-authoritative. The host runs the round, validates every ability request, applies terrain edits and broadcasts them (<code>TerrainSync</code>: sphere, capsule and fill edits kept in a log so late joiners converge).</li>
<li>All special moves, cooldowns and effects (screech overload, pursuit dig, hush) are validated and timed on the host; a guest cannot shorten a cooldown.</li>
<li>Hunter rotation, scoring and the end summary are produced by the host and sent to all peers.</li>
<li>Tested with two headless Godot instances (<code>run_net_round_test.ps1</code>: host and guest see the same roles and placement, stomp stagger, screech overload, hit and catch, summary, spectating). Terrain network and dig race tests also pass.</li></ul>
<div class="box warn"><b>Not tested:</b> a real two-machine session over a LAN or VPN; a four-player round; latency or packet loss; a guest disconnecting mid-round; the host leaving. A &ldquo;connection to the host was lost&rdquo; screen exists but only the headless cases are tested.</div>
<h3>9.2 The AI hunter</h3><p>Used when someone plays solo. It reacts to the same sensory events a human hunter perceives (no privileged coordinates), follows loud sounds and tremors, strikes when close, and uses stomp, roar, listen and trail on its own judgement (<code>ability_ai_test</code>). Weaknesses: it does not use the pursuit dig, it does not exploit collapse, and with the narrower tunnels its navigation has not been re-examined. Solo is therefore the <i>weakest</i> way to experience the game; a beta should be played with humans.</p>''')

# ---------------- 10 quality
a('<h2 class="pb">10. Quality evidence: what the machine has verified</h2>')
a('''<p>The suite (<code>tests/run_all.ps1</code>) has 58 entries, about 70 test scripts in all: every ability, every sensory channel, terrain generation and edits, water, ruins, digging balance, collapse, scoring, controls, menu layout, audio assignment, network rounds and terrain replication.</p>''')
table(["Run", "Result"], [
    ["Full suite after the last major feature batch", "57 passed, 1 failed: the two-peer human-vs-human round test (it expected zero bonus points for a caught hider; the new close-call scoring had awarded one after a swing that missed, which is correct behaviour)."],
    ["After fixing the test and the scoring timing", "Two-peer round test PASSED; round test and bonus-score test PASSED."],
    ["Not yet done", "A complete second full-suite run after that fix. Everything else in the suite was unaffected by it, but until it is re-run this report does not claim 58 of 58."],
    ["Tester build", "Exported, zipped (<code>BlindTribes-Playtest.zip</code>) and smoke-tested (the exported game starts, runs a short round and reports a result)."]])
a('''<p><b>What automated tests cannot say:</b> whether anything is fun, readable, fair or too hard; whether sounds are pleasant; whether the HUD is understood without explanation; whether a friend who has never seen the game can play the first round. Those are the subject of section 12.</p>''')

# ---------------- 11 gaps
a('<h2 class="pb">11. Known gaps, defects and placeholders (complete list)</h2>')
table(["#", "Item", "Type", "Severity for a beta"], [
    ["1", "No human playtest of the new direction (controls, digging chase, hush, pursuit dig, scoring, 4-minute length)", "Verification", "Blocks balance decisions; not a blocker for a closed internal session"],
    ["2", "Real two-machine and four-player network sessions not run", "Verification", "Blocker for an external beta"],
    ["3", "AI hunter does not use pursuit dig or collapse; behaviour in narrow tunnels unchecked", "Gameplay", "High for solo players, none for human sessions"],
    ["4", "Many special-move sounds are synthesised placeholders; no music, no creature voices", "Audio", "High (audio identity is a stated goal)"],
    ["5", "Creature and ruin models are blockouts, no animation, facing unverified, silhouettes hard to read at a glance", "Art", "Medium"],
    ["6", "Maps are parameter variations; no designed set pieces, no vertical cavern, no per-map ambience", "Design", "Medium to high (the lead asked for memorable gimmicks)"],
    ["7", "No key rebinding, no player names, no map picker (seed number only)", "UX", "Medium"],
    ["8", "Menu has no identity (no logo, background, music)", "UX", "Low to medium"],
    ["9", "Result screen: plural nit, plain text, no winner highlight", "UX", "Low"],
    ["10", "Cave-in and rock-breaking sounds are not wired to any event", "Audio", "Low"],
    ["11", "Windows only; no installer; testers unzip and run Play.bat; UDP port 24680 must be open", "Distribution", "Medium (friends behind routers need a VPN)"],
    ["12", "No crash reporting or in-game feedback form; testers must send notes by hand", "Tooling", "Medium"],
    ["13", "No tutorial beyond the How to play page; a first-time player meets about 13 inputs", "UX", "Medium"],
    ["14", "All numeric balance values are PROVISIONAL", "Balance", "Expected; the session exists to tune them"]])
a('<h3>Risks I would watch most</h3><ul><li><b>Information overload.</b> Thirteen inputs and a new visual language is a lot for a first round. A guided first round, or unlocking the advanced moves from the second round, may be needed.</li><li><b>Hunter too strong or too weak.</b> The hunter gets sonar, listening, trail and pursuit dig; hiders get decoys, screech, hush and tunnels. On paper each has a counter; only play shows which side wins more often.</li><li><b>Camping.</b> Hush plus stillness could let a hider sit in a corner. The optional &ldquo;stay still 30 s and you call out&rdquo; rule and the 4 minute limit are the guard; both are untested.</li><li><b>Readability</b> of white sound rings against grey rock on a laptop screen in daylight.</li></ul>')

# ---------------- 12 before beta
a('<h2 class="pb">12. What must be refined before outside beta testers</h2>')
a('<h3>12.1 Stage A: internal closed session (3 to 4 people we know), now</h3><p>Goal: answer the open feel questions. No art or audio work is needed first.</p><ol>')
for t in ["<b>Is the chase fun?</b> A hunter chases a hider into a tunnel; do pursuit dig, stomp and screech create an exciting 20 seconds or a frustrating one?",
          "<b>Is the sonar colour language readable</b> to someone who has not been told? After one round, ask them what brown, yellow, grey, purple and blue mean.",
          "<b>Do the numbers feel right?</b> Cooldowns, the 4-minute hunt, 20 s hiding, two hits, hush length, collapse range. Record who wins each round.",
          "<b>Does the HUD carry the game?</b> Count how often testers ask what a key does.",
          "<b>Does networking hold</b> over a real connection (home LAN and one VPN friend)?"]:
    a(f'<li>{t}</li>')
a('</ol><h3>12.2 Stage B: work between sessions (my estimates)</h3>')
table(["Work", "Why", "Effort"], [
    ["One balance pass from session notes", "Numbers are guesses", "1 to 2 days"],
    ["Guided first round or staged ability unlock", "Reduce the onboarding load", "1 to 2 days"],
    ["Player names in lobby and result", "Everyone is a number today", "0.5 day"],
    ["Map picker by theme name instead of seed", "Players should choose Ancient ruins, not seed 4", "0.5 day"],
    ["AI hunter: pursuit dig and collapse awareness", "Makes solo credible", "1 to 2 days"],
    ["Wire cave-in and rock-breaking sounds; replace screech, roar, voices", "Audio identity", "2 to 5 days, depending on sources"],
    ["Per-theme set pieces and a vertical cavern", "Memorable maps", "3 to 6 days"],
    ["Silhouette readability pass and final-quality mole models, ruin kit, animation", "Art direction", "depends on the art resources the lead can provide"],
    ["Menu identity (logo, background, music)", "First impression", "1 to 2 days"],
    ["Key rebinding, sensitivity, graphics options", "Comfort", "1 day"],
    ["Feedback form or log upload", "Collect beta feedback", "1 day"]])
a('<h3>12.3 Stage C: external beta gate (all must be true)</h3><ul><li>Stage A completed twice with different people and no blocker bugs.</li><li>A 4-player online round completed on a real network without desync.</li><li>The first round is understandable without a person explaining it.</li><li>The loudest audio placeholders (screech, roar, strike) replaced.</li><li>A short, documented list of known issues given to testers.</li><li>The full automated suite green on the exact build that ships.</li></ul>')

# ---------------- 13 decisions
a('<h2 class="pb">13. Decisions needed from the lead</h2>')
table(["#", "Decision", "My recommendation"], [
    ["1", "Is the current direction (accessible party game, pursuit dig, hush, four themed maps) accepted as the basis for the next phase?", "Yes; freeze features."],
    ["2", "Hold an internal closed session now, before more content?", "Yes (section 12.1). It is the largest uncertainty."],
    ["3", "Hunt length: keep 4 minutes or move to 3 or 5?", "Keep 4 until the session; tune from data."],
    ["4", "Art: who produces final creature and ruin assets? The blockouts are placeholders by design.", "Agree a reference sheet and a budget before more engineering on visuals."],
    ["5", "Audio: approve a recording or sourcing pass for creature voices?", "Yes; it is the cheapest large identity gain."],
    ["6", "Map direction: designed set pieces per theme (more work, better) or keep parameter variants?", "Designed set pieces for two themes first (ruins and a vertical cavern)."],
    ["7", "Beta size and platform: Windows only, 8 to 12 external testers in groups of 3 or 4?", "Yes, after Stage A."]])

# ---------------- 14 appendix
a('<h2 class="pb">14. Appendix</h2>')
a('''<h3>14.1 Project figures</h3><ul><li>About 11,700 lines of game code (GDScript in scripts, autoloads, terrain and scenes); about 70 test scripts; 58 suite entries.</li><li>125 commits; 11 are local and not pushed to the shared repository; everything in this report is in them.</li><li>Real CC0 audio files with credits; 4 prototype 3D models (two creatures, a ruin arch, a rock).</li><li>Repository: <code>Martinimpero/the-blind-tribes</code>, branch main. Old co-op design archived (tag <code>coop-food-final</code>, branch <code>archive/coop-food</code>).</li></ul>
<h3>14.2 Key systems and where they live</h3><table><tr><th>System</th><th>Files</th></tr>
<tr><td>Round manager (phases, scoring, bonus)</td><td><code>scripts/round_manager.gd</code></td></tr>
<tr><td>Sensory events, abilities, collapse, hush</td><td><code>autoload/sensory_bus.gd</code>, <code>scripts/sensory_event.gd</code>, <code>resources/tuning.gd</code></td></tr>
<tr><td>Player movement, digging, effects</td><td><code>scripts/player_controller.gd</code></td></tr>
<tr><td>Perception renderer and shader</td><td><code>scripts/perception_renderer.gd</code>, <code>shaders/perception.gdshader</code>, <code>shaders/outline.gdshader</code></td></tr>
<tr><td>Terrain generation, themes, edits, sync</td><td><code>terrain/terrain_generator.gd</code>, <code>terrain_cave.gd</code>, <code>terrain_world.gd</code>, <code>terrain_sync.gd</code></td></tr>
<tr><td>Audio</td><td><code>scripts/sound_bank.gd</code>, <code>autoload/audio_prefs.gd</code>, <code>assets/audio/real</code></td></tr>
<tr><td>UI</td><td><code>scripts/ui_theme.gd</code>, <code>ability_bar.gd</code>, <code>session_ui.gd</code>, <code>scenes/menu.gd</code>, <code>scenes/lobby.gd</code></td></tr>
<tr><td>AI hunter</td><td><code>scripts/predator_brain.gd</code></td></tr>
<tr><td>Screenshots for this report</td><td><code>tests/round_shots.gd</code> (modes menu, lobby, default round flow, sonar, memory, geo, tunnel, ruin, creature, hunter, result); report built by <code>docs/make_report14.py</code></td></tr></table>
<h3>14.3 How the screenshots were made</h3><p>Every image is a real window capture of the running game by the capture harness, one frame after the situation was set up. Exceptions: the result screen is filled with sample data (flagged in 3.8); the map overviews, the tunnel branch and the ruin close-ups use the developer reveal-all switch so that geometry is visible without a pulse (flagged in the captions); the lobby had the host's network addresses covered.</p>
<h3>14.4 Glossary</h3><p><b>Near field</b>: always-on faint outlines of nearby surfaces. <b>Pulse</b>: a sonar wave. <b>Ring</b>: marker for a heard sound. <b>Tremor</b>: ground-carried sound. <b>Collapse</b>: a stomp filling a recent tunnel. <b>Pursuit dig</b>: the hunter's 5 s fast dig. <b>Hush</b>: the hider's reduced-signature stillness. <b>Theme</b>: the map's generator profile (seed mod 4).</p>''')
a('</body></html>')
open('docs/report14.html', 'w', encoding='utf-8').write('\n'.join(H))
print("ok")
