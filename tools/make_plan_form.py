"""Builds docs/The Blind Tribes - Development Plan Decision Sheet.pdf (a fillable PDF form).
Content lives in ITEMS below. HTML -> PDF with Edge headless, then pymupdf adds form fields
over the boxes the HTML draws (each box holds a short white token that marks it).
Read the answers back with:  python tools/read_plan_form.py <filled.pdf>
"""
import os, subprocess, sys, html
import pymupdf

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCS = os.path.join(ROOT, "docs")
OUT = os.path.join(DOCS, "The Blind Tribes - Development Plan Decision Sheet.pdf")
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

SECTIONS = [
 ("A", "Direction and process", "Where we are going and how we tell the lead."),
 ("B", "Session flow: start screen, lobby, play, end", "What a complete session looks like from launch to exit."),
 ("C", "Digging and terrain deformation", "The mechanic itself, its consequences, and what it needs underneath."),
 ("D", "Entities in the world", "What kinds of things live in the cave and how we build them."),
 ("E", "Perception, presentation, settings", "How the player reads the world."),
 ("F", "Quality and process", "How we keep it working while it grows."),
 ("G", "Roadmap order", "Milestones in the order I would build them."),
]

# id, section, blocking?, title, question, context, suggestion
ITEMS = [
 ("A1","A",True,"What is the next milestone?",
  "Is the next milestone a complete playable loop (menu, lobby, session, end, back to lobby) before any new mechanic?",
  "Menu and core loop exist; there is no lobby, the end banner leads nowhere, and there is no way to leave a session cleanly.",
  "Yes. Call it <b>Session Flow</b>. It is small, and every later feature (digging, new creatures) needs the flow to be testable by a human."),
 ("A2","A",False,"Telling the lead",
  "The lead asked for human validation first and for no new design documents. How do we report this change of order?",
  "This sheet is a decision record, not a design document. Report No. 5 and the excavation proposal are already approved.",
  "Summarise the approved order in two lines in the next status report and say validation moved to after Session Flow."),
 ("A3","A",False,"When do humans test?",
  "When should the first two-human session happen?",
  "You want testing deferred until there is a playable loop. The observer sheet and tester zip already exist.",
  "First session right after Session Flow (both caves, current mechanics). Second session after digging ships. Nothing else is tested by humans in between."),
 ("A4","A",False,"Project scope statement",
  "Is the product still a 2-player cooperative, sound-and-pulse stealth game in caves, where players are blind and hunted?",
  "The README spec describes a prototype. Features below assume this stays true.",
  "Yes. Write it as one paragraph in the README so every later decision can be checked against it."),

 ("B1","B",True,"Lobby scope",
  "What must the lobby do?",
  "Now: Host starts straight into the cave, the guest joins mid-game, the IP is typed or comes from the menu.",
  "Minimum lobby: host chooses cave (handcrafted / generated + seed) and options (digging on/off), guest connects and sees the host, both press <b>Ready</b>, host presses <b>Start</b>. Solo skips the lobby."),
 ("B2","B",False,"Player count",
  "Stay at exactly 2 players, or design for 3 to 4?",
  "AI, food goal, rescue timing and the perception budget are tuned for two. More players multiplies network and balance work.",
  "Stay at 2. Keep the player list generic in code so more is possible later, but do not tune for it."),
 ("B3","B",False,"Player identity",
  "Do players need names or colours?",
  "Currently the two players are only Player 1 and Player 2.",
  "A name field in the menu, shown in the lobby and on the end screen. Skip colours (players are blind; the world is not drawn for them to see each other)."),
 ("B4","B",True,"Win and lose rules",
  "Confirm the end conditions.",
  "Today: Win = food goal deposited in the start chamber (goal is 2). Lose = both players dead. No timer.",
  "Keep both, no timer. Add: a player who leaves is out; the other continues. If the host leaves, the guest returns to the menu with a message."),
 ("B5","B",False,"End screen and what follows",
  "What happens after Won or Lost?",
  "Today: a banner and nothing else.",
  "End screen with result, time, food, deaths and hits. Buttons: <b>Back to lobby</b> (host also: new seed) and <b>Main menu</b>. Both peers see the same result (host sends it)."),
 ("B6","B",False,"Pause and leaving",
  "What does Esc do?",
  "Esc only frees the mouse today. The world cannot pause in multiplayer.",
  "Esc opens an overlay: Resume, Settings, Leave session, Quit. The world keeps running while it is open (in solo too, to match multiplayer)."),
 ("B7","B",False,"Dead players",
  "What does a dead player do for the rest of the session?",
  "Spectator mode was deferred. Perception is per-player, so spectating is not free.",
  "Dead player sees black and hears what the teammate's sound events produce, with a message. No camera follow. Cheap, thematic, and avoids new rendering work."),
 ("B8","B",False,"Online play",
  "How will two people on different networks connect?",
  "Direct IP over UDP 24680 needs port forwarding. A relay or platform service would remove that.",
  "Keep direct IP until the loop is validated. Revisit a relay only if testers cannot connect. Which platform do you target (itch.io, Steam, none yet)?"),

 ("C1","C",True,"Dig scope",
  "Confirm the approved scope for digging.",
  "Approved by the lead: horizontal or gently sloping tunnels (about 15 degrees up or down), earth, sediment and soft rock diggable, hard rock never. No cave-ins, no stamina, no progression.",
  "Keep exactly this for version 1. Vertical shafts are out. Revisit ramps only after a human test of version 1."),
 ("C2","C",True,"How the player digs",
  "What is the control and feel of digging?",
  "LMB is the sonar click, E is interact, C is crawl, Space is pounce. A dig must not clash with these.",
  "Hold <b>F</b> while facing diggable material within 1.2 m. Works standing or crawling, but not while moving fast. Carves a 0.9 m tunnel at about 0.4 m/s in soft material, slower in harder. The brush follows the camera direction, clamped to the slope limit."),
 ("C3","C",False,"What digging costs",
  "If there is no stamina, what stops digging from being free?",
  "The lead ruled out stamina and progression.",
  "Time and noise. Every second digging is a loud, localised sound and ground vibration the predator can hear. The cost is risk, not a meter."),
 ("C4","C",False,"Digging sensory feedback",
  "How loud and what sounds?",
  "Terrain has material types, a sound-propagation module (TerrainAcoustics) and the tremor system.",
  "Scrape sound per material (earth soft, soft rock loud, sediment gritty), falling grains, dust particles, ground vibration at about walking-run level. Predator hears it like any other loud action. All cosmetic, nothing damages the player."),
 ("C5","C",True,"Multiplayer digging",
  "Who can dig and how is it kept in sync?",
  "TerrainSync exists and passed tests (seed plus ordered edit log, host validation, rate limit 8 per second, checksums) but is not yet wired into the playable game.",
  "Both players can dig; the host validates and orders edits, clients see them after the host confirms. Carving only removes material, so simultaneous digs commute. Digging off by default; lobby checkbox turns it on."),
 ("C6","C",True,"Creatures and dug tunnels",
  "Do creatures use tunnels the players dig?",
  "Creatures move on a 2D grid at height 0. Digging can open slopes and tunnels that grid cannot represent.",
  "Yes, by moving creatures onto the 3D navigation graph already built in TerrainNav. The predator needs 1.2 m clearance, so a 0.9 m tunnel is a player-only refuge. Prey use anything they fit in. This is the biggest technical prerequisite of digging."),
 ("C7","C",False,"Handcrafted cave",
  "Should the handcrafted cave stay long-term?",
  "It uses a separate cave class and cannot be dug. It is also the baseline for validation.",
  "Keep as the baseline and tutorial until digging is validated. Decide retirement after the second human session. Digging only in generated caves."),
 ("C8","C",False,"Other terrain changes",
  "Any deformation beyond digging: filling or sealing tunnels, creatures breaking walls, water?",
  "Lead forbade collapse, and the generator is frozen.",
  "None in version 1. Back-filling (sealing a tunnel behind you) is the most promising next candidate; park it."),
 ("C9","C",False,"Persistence and performance",
  "Do edits last, and what is the performance budget?",
  "The engine coalesces rebuilds per frame; the F2 HUD shows worst frame time.",
  "Edits last for the session only and reset on Play again. Budget: no frame above 25 ms during active digging on the test PC, 60 FPS steady."),
 ("C10","C",False,"Generator status",
  "Keep the cave generator frozen?",
  "The lead said not to expand it.",
  "Yes: bug fixes only until digging has been human-tested. New cave types or features wait."),

 ("D1","D",True,"Entity categories",
  "Which kinds of entities should the world have, and which do we build next?",
  "Exist: players, prey (3), one ambush predator, food carcass, ambient emitters (drip, stream).",
  "Categories: <b>Tribe</b> (players), <b>Prey</b>, <b>Predators</b>, <b>Ambient fauna</b> (harmless sound sources that add texture and false leads), <b>Objects</b> (food, throwable stones as sound decoys), <b>Environment</b> (water, drip). Next: ambient fauna and throwable stones, before any new predator."),
 ("D2","D",True,"Shared entity framework",
  "Introduce a common Creature base before adding more creature types?",
  "Prey, predator and players each carry their own movement, senses and sound signature code.",
  "Yes. One base: identity, faction, size, sound signature, senses, mover on the navigation graph, data-driven tuning. Refactor prey and predator onto it with the existing tests as the safety net."),
 ("D3","D",False,"Second predator",
  "Build a second predator archetype (for example the loud, slow, territorial one noted for the lead)?",
  "Current predator is a quiet ambusher. Notes for the lead mention a loud heavy territorial type as possible later.",
  "Defer until digging is in and tested; a second predator changes balance and should be tuned with human data."),
 ("D4","D",False,"Burrowing creatures",
  "Creatures that dig their own tunnels?",
  "The carve operation is generic (position, radius, tool power) and any entity can call it.",
  "Not now. Keep the dig API entity-neutral so a burrower is possible later without rework."),
 ("D5","D",False,"Prey and food loop",
  "Should prey respawn and how scarce is food?",
  "Three prey, goal of two food. Bot sessions win in 1 to 6 minutes.",
  "No respawn for now. Tune count and goal from human session data, not guesses."),
 ("D6","D",False,"Population targets",
  "How many of each entity per cave?",
  "Currently 3 prey, 1 predator, 2 to 3 ambient emitters.",
  "Keep. Add 2 to 4 ambient fauna after D1. Your preferred numbers?"),
 ("D7","D",False,"Data-driven entities",
  "Define entity types (sounds, speeds, senses) in resource files rather than code?",
  "Tuning already lives in one resource script.",
  "Yes, one resource per entity type, so adding a creature is mostly data."),

 ("E1","E",False,"Reading smooth terrain",
  "Keep the contour-ring rendering of smooth rock?",
  "It was added so generated caves read as shapes. Humans have not judged it yet.",
  "Keep, judge it at the first human session, and change only on evidence."),
 ("E2","E",False,"Audio source",
  "Keep procedural placeholder sounds or move to recorded assets?",
  "Sound is the main information channel, so quality matters, but assets cost time and money.",
  "Keep procedural through digging v1; decide on assets after the first human session shows which sounds matter most."),
 ("E3","E",False,"Settings",
  "What settings must exist for a tester?",
  "Mouse sensitivity is fixed in tuning; volume is not exposed.",
  "Menu and pause overlay: sensitivity, master volume, field of view, show HUD. Saved to a local file."),
 ("E4","E",False,"Accessibility",
  "Plan for players who cannot hear well (visual cues for sound)?",
  "The game depends on hearing; pulses already give a visual version of some sounds.",
  "Not in the next three milestones. Note it as a known gap in the README."),

 ("F1","F",False,"Tests",
  "Keep headless suites plus bot sessions as the gate for every release, and add new ones per feature?",
  "Now: solo 85, terrain 53, net tests, bot sessions on both caves.",
  "Yes. Add lobby-to-end-to-lobby runs (solo and two peers), and for digging: edit commutation, sync checksums, nav updates, and a real-capsule 0.9 m tunnel run."),
 ("F2","F",False,"Code structure",
  "Split the session rules out of the HUD script?",
  "<code>start_chamber.gd</code> holds deposit logic, win/lose and the HUD in one script.",
  "Yes, before Session Flow: a session-state script (host authoritative) and a thin HUD."),
 ("F3","F",False,"Reporting rhythm",
  "One PDF report to the lead per milestone, plus tagged release?",
  "Reports 1 to 5 followed this rhythm.",
  "Yes. The report lists what changed, tests run, and open risks."),

 ("G1","G",True,"M1: Session Flow",
  "Lobby, end screen, pause and leave, settings, session-state refactor.",
  "Covers sections A, B, E3, F2.",
  "Build first. Then first human session."),
 ("G2","G",True,"M2: Digging foundations",
  "Wire TerrainSync into TerrainCave, creatures onto the 3D navigation graph, real-capsule tunnel test.",
  "Prerequisites for C5 and C6; no player-visible change.",
  "Build after the first human session."),
 ("G3","G",True,"M3: Digging v1",
  "Claw digging with sounds, particles, vibration, lobby toggle (off by default).",
  "Covers C1 to C4, C9.",
  "Build after M2, then second human session."),
 ("G4","G",False,"M4: Entity framework and first content",
  "Creature base, ambient fauna, throwable stones, data-driven entities.",
  "Covers D1, D2, D7.",
  "Build after digging is validated."),
]

CSS = """
@page { size: A4; margin: 12mm 14mm 12mm 14mm; }
body { font-family: "Segoe UI", Arial, sans-serif; font-size: 9pt; line-height: 1.38; color: #1b1f24; }
h1 { font-size: 22pt; margin: 0 0 2mm 0; }
h2 { font-size: 13.5pt; margin: 7mm 0 1mm 0; border-bottom: 1.5px solid #1b1f24; padding-bottom: 1mm; page-break-after: avoid; }
.sub { color: #555; margin-bottom: 3mm; }
.small { font-size: 8.5pt; color: #555; }
.box { border: 1px solid #c9ced6; background: #f7f8fa; padding: 2.5mm 3.5mm; margin: 2mm 0 3mm 0; }
code { font-family: Consolas, monospace; font-size: 8.6pt; background: #eef1f5; }
.item { border: 1px solid #c9ced6; border-radius: 2mm; padding: 2mm 3mm 2.2mm 3mm; margin: 2.2mm 0; page-break-inside: avoid; }
.hd { font-size: 10pt; font-weight: 600; margin-bottom: 0.8mm; }
.id { display: inline-block; background: #1b1f24; color: #fff; border-radius: 1mm; padding: 0 1.6mm; margin-right: 1.5mm; font-size: 9pt; }
.blk { color: #a65b00; font-size: 8pt; font-weight: 600; margin-left: 2mm; }
.q { margin: 0.5mm 0; } .q b { font-weight: 600; }
.ctx { margin: 0.5mm 0; color: #444; font-size: 8.6pt; }
.sg { margin: 0.8mm 0 1.2mm 0; background: #eef6ee; border-left: 2.5px solid #14793a; padding: 0.8mm 2mm; }
.dec { margin: 1mm 0 1mm 0; font-weight: 600; }
.dec span.o { margin-left: 3mm; margin-right: 1mm; }
.rb { display: inline-block; width: 10pt; height: 10pt; border: 1px solid #555; border-radius: 50%; vertical-align: -2pt; position: relative; overflow: visible; }
.tk, .tf { color: #fff; font-size: 4pt; line-height: 4pt; position: absolute; left: 1pt; top: 1pt; white-space: nowrap; font-weight: 400; }
.nt { border: 1px solid #8a93a0; height: 15mm; position: relative; background: #fffdf2; }
.nt .tk { left: 1.5pt; top: 1.5pt; }
.fld { display: inline-block; border: 1px solid #8a93a0; height: 6.5mm; position: relative; background: #fffdf2; vertical-align: middle; }
.big { height: 28mm; display: block; }
.pb { page-break-before: always; }
td { vertical-align: middle; padding: 1mm 2mm 1mm 0; }
"""

fields = []  # (token, kind, name)

def dec(item, choices=("Approve", "Change", "Deny")):
    tok = "d%s" % item
    fields.append((tok, "combo", "%s_decision" % item, list(choices)))
    return '<span class="fld" style="width:46mm"><span class="tf">%s</span></span>' % tok

def note(item):
    tok = "n%s" % item
    fields.append((tok, "text", "%s_notes" % item, None))
    return '<div class="nt"><span class="tk">%s</span></div>' % tok

def fld(tok, name, width_mm, big=False):
    fields.append((tok, "text", name, "big" if big else None))
    return '<span class="fld%s" style="width:%smm"><span class="tf">%s</span></span>' % (" big" if big else "", width_mm, tok)

def build_html():
    h = ['<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>THE BLIND TRIBES - Development plan decision sheet</title><style>%s</style></head><body>' % CSS]
    h.append("<h1>Development plan: decision sheet</h1>")
    h.append('<div class="sub">THE BLIND TRIBES &middot; fillable form &middot; one decision per item</div>')
    h.append('<table style="width:100%"><tr><td style="width:14%"><b>Reviewer</b></td><td>' + fld("tname", "reviewer", 62) +
             '</td><td style="width:10%"><b>Date</b></td><td>' + fld("tdate", "date", 36) + "</td></tr></table>")
    h.append('<div class="box"><b>How to use this sheet</b><ul style="margin:1mm 0 0 4mm;padding:0">'
             '<li>Each item has a <b>question</b>, the <b>context</b> (what exists today), and <b>my suggestion</b> (green).</li>'
             '<li>Pick <b>Approve</b> (go with my suggestion), <b>Change</b> (write what you want instead) or <b>Deny</b> (we do not do this). The notes box is yours: answers to my questions go there too.</li>'
             '<li>Items marked <span class="blk" style="margin:0">BLOCKS</span> hold up the next piece of implementation; answer those first if you are short of time.</li>'
             '<li>Nothing is built from this sheet until you save it and send it back. I read the fields directly, so type in the boxes rather than writing on top.</li>'
             '<li>Where I wrote "Your preferred ...?", I need a value from you, not just a yes.</li></ul></div>')
    h.append('<div class="box small"><b>What exists today</b> (so the suggestions make sense): menu with solo / host / join and generated-cave option; core loop with 3 prey, 1 ambush predator, food carcass push and carry, injury / downed / revive, win by depositing food; handcrafted and generated caves; terrain stack with carving and a tested but unwired edit sync; camera now smooth on bumpy floors; release <code>alpha-demo-0.2.1</code>. Not built: lobby, end flow, pause, settings, digging, entity framework.</div>')
    first = True
    for sid, stitle, sdesc in SECTIONS:
        h.append('<h2>%s. %s</h2><div class="small">%s</div>' % (sid, html.escape(stitle), html.escape(sdesc)))
        for it in ITEMS:
            if it[1] != sid:
                continue
            iid, _, blocking, title, q, ctx, sg = it
            h.append('<div class="item"><div class="hd"><span class="id">%s</span>%s%s</div>' % (iid, title, '<span class="blk">BLOCKS NEXT STEP</span>' if blocking else ""))
            h.append('<div class="q"><b>Question:</b> %s</div><div class="ctx"><b>Today:</b> %s</div><div class="sg"><b>Suggestion:</b> %s</div>' % (q, ctx, sg))
            h.append('<div class="dec">Your decision: %s <span class="small" style="font-weight:400">&nbsp;click the box and choose Approve, Change or Deny; notes below</span></div>' % dec(iid))
            h.append(note(iid) + "</div>")
    h.append('<h2 class="pb">Things I did not think of</h2>')
    for tok, label in [("xmissing", "What did I miss (features, entities, rules, risks)?"), ("xcut", "What should be cut or postponed that I proposed?"), ("xvision", "Vision notes: how should the game feel, what must never change?")]:
        h.append('<p><b>%s</b></p>%s' % (label, fld(tok, tok, 178, big=True)))
    h.append("<h2>Overall</h2>")
    h.append('<div class="dec">Overall: %s</div>' % dec("ALL", ("Approved as marked", "Approved after my changes are applied", "Not approved, discuss first")).replace("46mm", "90mm"))
    h.append("<p class=\"small\">Saving the file keeps what you typed. Send it back or drop it in the project's <code>docs</code> folder and say so; I will read the fields and write the plan from your answers.</p>")
    h.append("</body></html>")
    return "\n".join(h)

def main():
    html_path = os.path.join(DOCS, "plan_decision_sheet.html")
    tmp_pdf = os.path.join(DOCS, "_plan_tmp.pdf")
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(build_html())
    subprocess.run([EDGE, "--headless=old", "--disable-gpu", "--no-pdf-header-footer", "--print-to-pdf=" + tmp_pdf, "file:///" + html_path.replace("\\", "/")], check=True, capture_output=True)
    import time
    for _ in range(120):  # Edge may return before the file is written
        if os.path.exists(tmp_pdf) and os.path.getsize(tmp_pdf) > 0:
            time.sleep(1)
            break
        time.sleep(0.5)
    doc = pymupdf.open(tmp_pdf)
    placed = 0
    missing = []
    for tok, kind, name, extra in fields:
        found = False
        for page in doc:
            hits = page.search_for(tok)
            if not hits:
                continue
            r = hits[0]
            c = pymupdf.Point((r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2)
            best = None
            for d in page.get_drawings():
                dr = d.get("rect")
                if dr and dr.contains(c) and dr.width < 600 and (best is None or dr.get_area() < best.get_area()):
                    best = dr
            if best is None:
                continue
            w = pymupdf.Widget()
            w.rect = pymupdf.Rect(best.x0 + 0.8, best.y0 + 0.8, best.x1 - 0.8, best.y1 - 0.8)
            w.field_name = name
            if kind == "combo":
                w.field_type = pymupdf.PDF_WIDGET_TYPE_COMBOBOX
                w.choice_values = ["Select..."] + extra
                w.field_value = "Select..."
                w.text_fontsize = 9
                w.text_font = "Helv"
                w.border_width = 0
                w.fill_color = None
            else:
                w.field_type = pymupdf.PDF_WIDGET_TYPE_TEXT
                w.field_flags = pymupdf.PDF_TX_FIELD_IS_MULTILINE if (extra == "big" or name.endswith("_notes")) else 0
                w.text_fontsize = 9
                w.text_font = "Helv"
                w.border_width = 0
                w.fill_color = None
            page.add_widget(w)
            placed += 1
            found = True
            break
        if not found:
            missing.append(tok)
    doc.set_metadata({"title": "The Blind Tribes - Development Plan Decision Sheet", "author": "", "subject": "Fillable decision form"})
    doc.save(OUT, garbage=3, deflate=True)
    doc.close()
    os.remove(tmp_pdf)
    print("fields placed %d of %d; missing: %s" % (placed, len(fields), missing))

if __name__ == "__main__":
    main()
