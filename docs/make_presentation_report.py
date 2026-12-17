#!/usr/bin/env python3
"""Builds docs/presentation_report.html from the screenshots in docs/phase1 and docs/phase2.
   python docs/make_presentation_report.py <regression pass count> <commit>
Then: msedge --headless --print-to-pdf=... docs/presentation_report.html"""
import os, sys, html
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "presentation_report.html")
PASSN = sys.argv[1] if len(sys.argv) > 1 else "?"
COMMIT = sys.argv[2] if len(sys.argv) > 2 else "?"
CSS = open(os.path.join(HERE, "make_alpha_report.py"), encoding="utf8").read().split('CSS = """')[1].split('"""')[0]
parts = []
def add(s): parts.append(s)
def fig(path, cap): add(f'<figure><img src="{path}"><figcaption>{html.escape(cap)}</figcaption></figure>')
def grid(items, n=2):
    add(f'<div class="g{n}">')
    for path, cap in items: fig(path, cap)
    add('</div>')
def h2(t, pb=True): add(f'<h2 class="{"pb" if pb else ""}">{t}</h2>')
def h3(t): add(f'<h3>{t}</h3>')
def p(t): add(f'<p>{t}</p>')
def ul(items): add('<ul>' + ''.join(f'<li>{i}</li>' for i in items) + '</ul>')
def table(head, rows):
    add('<table><tr>' + ''.join(f'<th>{h}</th>' for h in head) + '</tr>' + ''.join('<tr>' + ''.join(f'<td>{c}</td>' for c in r) + '</tr>' for r in rows) + '</table>')
def box(t, cls=""): add(f'<div class="box {cls}">{t}</div>')
OK = '<span class="ok">yes</span>'; NO = '<span class="no">no</span>'; PT = '<span class="part">partly</span>'

add('<div class="cover"><h1>THE BLIND TRIBES</h1><p style="font-size:15pt;margin:4px 0 14px">Presentation phase report</p>'
    '<p>UI/UX, creature art and animation, audio. Branch <b>presentation-phase</b>, commit <b>%s</b>. Work done against the production brief of 17 December 2026; no mechanics, roles, abilities or modes were added.</p></div>' % COMMIT)
box('<b>Read this first.</b> Everything below is separated by how it was checked: implemented, automated-tested, inspected by the assistant that built it (screenshots and measured levels), and human-validated. '
    '<b>Nobody has played this build, looked at it on a real monitor or listened to the new audio.</b> The assistant cannot hear: the new recordings were chosen from their file names and descriptions and checked only by level measurements. A listening pass by a person is the first thing to do.', 'warn')

h2('1. Status at a glance', False)
table(['Item', 'Implemented', 'Automated test', 'Inspected (screenshots / numbers)', 'Human-validated', 'State'], [
 ['Round-start card (map, role, goal, brought abilities)', OK, OK, 'screenshot', NO, 'final text, placeholder styling'],
 ['Remappable controls + reset, saved', OK, OK, 'screenshot', NO, 'one binding per action; gamepad not covered'],
 ['Video: fullscreen, vsync, interface size', OK, 'round trip only', 'screenshot', NO, 'no resolution picker'],
 ['Tutorial (8 steps, solo, Cathedral, no hunter)', OK, OK, 'screenshot', NO, 'hider side only'],
 ['Clearer disconnect / host-lost messages', OK, 'existing flow tests', 'text only', NO, 'done'],
 ['Rigged hider and hunter, 11 animations', OK, OK, 'pose sheets', NO, '<b>placeholder art</b> (primitives, rigid parts)'],
 ['Animation chosen from creature state', OK, OK, 'not seen in a live round', NO, 'no tongue or stomp animation'],
 ['Material colours differ in brightness', OK, 'covered by existing tests', 'two maps', NO, 'colour-blind sheet uses the older palette'],
 ['Real creature voices (breath, roar, distress)', OK, OK, 'levels only, <b>not listened to</b>', NO, 'new recordings, unreviewed'],
 ['Music: menu, lobby, quiet match layer, result stings', OK, OK, 'levels only, <b>not listened to</b>', NO, 'two CC0 tracks, stings synthesised'],
 ['Per-map bed and reverb character', OK, OK, 'numbers only', NO, 'subtle, needs ears'],
 ['Music slider and Music bus', OK, OK, 'level arithmetic', NO, 'done'],
])

h2('2. Phase 1: UI/UX')
p('Delivered: the round-start card, controls remapping, video settings, an interactive tutorial and clearer error wording. The existing menu, lobby, HUD, pause, results and settings screens were audited, not redesigned.')
grid([('phase1/p1_reveal.png', 'Round-start card: map, role, goal and the two abilities brought, with the keys read from the current bindings.'),
      ('phase1/p1_tutorial_2.png', 'Tutorial, step 3 of 8: it asks for one action and moves on only when it is done.')])
grid([('phase1/p1_settings_controls.png', 'Settings: controls (scrolling list, click and press a key; Esc cancels), reset, then video.'),
      ('phase1/p1_play.png', 'Play page with the new Tutorial button.')])
h3('Not done in this phase')
ul(['No loading screen: scenes load fast enough that the round-start card does the job.',
    'The tutorial teaches the hider side only; the hunter is not covered.',
    'Remapping covers keyboard and mouse; there is no gamepad support in the game.',
    'Resolution scaling beyond the interface-size option was not checked screen by screen at 2560x1440.'])

h2('3. Phase 2: creatures and materials')
p('Both creatures now share one 10-bone skeleton and 11 animations (idle, walk, run, crawl, dig, climb, cling, glide, fall, strike, hit) built by <code>tools/blender/make_rigged_moles.py</code>. In the game the creature markers of the sensory view use the skinned model through the same outline shader, and the animation follows what the creature is doing. The player stays blind: nothing here gives conventional vision.')
grid([('phase2/rig_tribe_mole.png', 'Hider: eleven animations at a characteristic moment, lit side view (contact sheet, not in game).'),
      ('phase2/rig_hunter_mole.png', 'Hunter: same skeleton and animation set, ridge spikes and a longer snout.')])
fig('phase2/art_prototype.png', 'Physical world (left) against what a creature perceives (right), with the animated models.')
fig('phase2/materials_colourblind.png', 'Material patterns in greyscale and a deuteranopia simulation. Made from older, more saturated screenshots: it shows patterns carry the identity; it does not show the new palette.')
h3('Honest limits')
ul(['<b>Placeholder art:</b> the creatures are stacked spheres and cones with rigid parts and hand-keyed poses. The rig and pipeline are real; the look is not final.',
    'The Cathedral was not rebuilt as a polished lit chamber. Its masonry (blocks, joints, cracks) already existed in the sensory shader and was left as it was.',
    'The brightness separation of the five materials was checked on two maps only.'])

h2('4. Phase 3: audio')
ul(['Creature recordings (CC0, rubberduck): hunter and hider breathing, the hunter\'s roar, and distress cries; the hunter is pitched far down. The chitter, the growl carrier, the screech and the stomp keep their designed sounds because the other side must always recognise those tells.',
    'Music (CC0): <i>Deep Humidity</i> for the menu and lobby, <i>Dungeon Ambience</i> as a match layer at about -38 dB, plus two short synthesised result stings. Music has its own bus and slider; the sting ignores the slider so a muted music setting never hides who won.',
    'Each map has its own bed pitch and reverb bias: Cathedral larger, Deep more echo, Warren closer and damped, Flooded Caverns wetter.',
    'All files credited in <code>assets/audio/real/CREDITS.txt</code> and <code>assets/audio/music/CREDITS.txt</code>.'])
box('<b>Mix check, as far as it goes:</b> a static test measures each critical cue (steps, tells, strike, tongue, heartbeat) and requires it to sit at least 6 dB above the match music and well above the cave bed at default sliders. It does not replace a simultaneous-event listening test, which has not been done.')

h2('5. Evidence and verification')
table(['Level', 'Result'], [
 ['Automated regression on commit %s' % COMMIT, '<b>%s</b> (run_all.ps1, which includes the new presentation, tutorial, rig, audio identity and audio mix tests).' % PASSN],
 ['Inspected by the assistant', 'Screenshots in docs/phase1 and docs/phase2; level arithmetic. Not a substitute for a person.'],
 ['Performance', 'Windowed on the development PC (one machine): 59.9 fps average, 59 worst, over 12 s in Cathedral, Flooded Caverns and a generated map; vsync on, so this only shows it holds 60 there.'],
 ['Human gameplay-validated', '<span class="no">None.</span> A one-page checklist for one real 1v3 session is in <code>docs/VALIDATION_1V3.md</code>.'],
])
h2('6. Remaining placeholders and defects', False)
ul(['Creature models and animations are blockout quality; no tongue-pull or stomp animation.',
    'Audio unlistened; the volume balance of the real voices against the designed tells needs ears.',
    'Tutorial covers the hider only; no human has tried it.',
    'Map level art (props, lighting) is still sparse; the game is blind, so this mostly affects the dev lit view and screenshots.',
    'Bots in the coverage test still report some stuck events (partly steering artefacts); a few earlier tests were intermittently flaky.',
    'No licence file in the repository yet.'])
h2('7. Recommended next steps', False)
ul(['A person listens to a full round with headphones and flags anything too loud, too quiet or wrong in character (10 minutes).',
    'Run the 1v3 session with the checklist and record what confused people.',
    'Then replace the blockout creatures with sculpted ones on the same skeleton; the animation set and game hook carry over.'])

html_doc = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>The Blind Tribes - Presentation phase report</title><style>%s</style></head><body>%s</body></html>' % (CSS, ''.join(parts))
open(OUT, 'w', encoding='utf8').write(html_doc)
print('wrote', OUT)
