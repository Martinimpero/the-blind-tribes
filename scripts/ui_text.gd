class_name UiText
extends RefCounted
## The in-game "How to play" text (menu). Kept in one place so it matches the handout.

const HELP := """HOW IT WORKS
Nobody can see. You hear, you feel the ground, and you light up the walls for a moment with a sonar. Everything that tells you something tells the others something too.

EACH ROUND
A hunter is drawn at random. The hiders get 20 s to run and hide while the hunter is held back and hears nothing; then the hunter has 4 minutes to catch everybody. Two hits catch a hider. Points: 1 for each catch, 2 for staying free, 1 for a close call survived and 1 for a decoy the hunter walks up to (at most 2 of each). The hunter wins if all are caught, the hiders win if one is still free at the end.

SENSES
Left mouse  loud sonar: shows far more, but everyone within earshot hears it. Seeing is a risk.
Key 1  quiet sonar: a short-range sonar that nobody hears. It takes a while to recharge.
What you have scanned stays drawn faintly, so you build a picture of the cave. It is not updated until you scan that place again, so a tunnel somebody dug or sealed after you left still looks as you remember it.
White rings are sounds (a direction hint, not the source). Coloured outlines are rock: brown earth, yellow sediment, grey rock (a duller grey you can dig, a brighter grey you cannot), purple ancient masonry (cannot be dug), blue water.
If two players click close together, each sees the other for a moment.

MOVING
W A S D move, Shift run (loud), Ctrl creep (quiet), C crawl. Space jump; Space twice next to a wall or ceiling to cling; hold Space to glide. G throw a stone (a false sound).

DIGGING
Right mouse (hold)  dig into the wall in front of you. No cooldown. Loud, and it shakes the ground.
Hiders dig narrow tunnels the hunter's big body does not fit, and the hunter's own claws are slow. The hunter breaks through with its pursuit dig, and its stomp makes recently dug tunnels near it creak and then fill with loose rubble that a hider can dig out.

HIDER MOVES (you bring 2 of these: choose them in the menu or the lobby; keys 2 and 3)
screech: a hunter who hears it is blinded and deafened for a few seconds. Loud, and it points to you.
false call: a decoy scuttles off ahead of you making noise for 9 s, to lead the hunter away.
emergency burrow: dig much faster for a few seconds. Very loud.
hush: stay perfectly still and make a fifth of the noise for a few seconds. Moving or digging ends it.

HUNTER MOVES (you bring 2 of these; keys 3 and 4)
2  strike (short wind-up; two hits catch a hider).   stomp: shakes hiders off walls and ceilings and makes them stumble.
roar: nearby hiders cry out.   listen: stand still and feel the ground much better.   trail: shows where hiders dug a while ago.
pursuit dig: for a few seconds the claws break through earth and soft rock quickly and open a tunnel wide enough for the hunter. Loud, and the hunter stays put while digging.
tongue: flick it ahead: it sticks to the first hider in line (up to 10 m, nothing solid between) and reels them in. No damage: strike them next. The hunter also digs and climbs faster than the hiders.

Esc: menu.   F4: audio sliders."""

## COACH TIPS: the first rounds introduce the controls a few at a time instead of all at once. `rounds` is how many rounds this
## machine has finished; `t` the seconds into the hunt (0 while the hiding period runs); returns "" once everything has been
## introduced (after COACH_ROUNDS rounds). Round 1 has the basics, round 2 the second tier of abilities, round 3 the last.
const COACH_ROUNDS := 3
const COACH_STEP_S := 22.0
const COACH := {
	"hider": [
		["FIRST ROUND  Leave the starting nest (an amber pulse and a ticking tell you that you are still in it). Move quietly: everything you do is heard.", "Red edges and a heartbeat mean you are wounded: one more hit catches you. A cool blue glow is HUSH: you are nearly silent.", "Left mouse: loud sonar lights the walls, and everyone nearby hears it.", "Right mouse digs a hole to hide in: it is loud while you dig.", "Cling to a wall or ceiling: press Space twice in the air.", "Press 2 if the hunter is close: a SCREECH deafens it for a while."],
		["If you brought it, FALSE CALL plants a fake sound ahead of you, for the hunter to follow.", "BURROW digs a quick escape, but loudly."],
		["HUSH when the hunter is passing. Stand still and you become almost silent."],
	],
	"hunter": [
		["FIRST ROUND  You hear the cave. Follow footsteps, digging and calls.", "Left mouse: loud sonar. It shows a lot, and everyone hears it.", "Right mouse digs. Press 2 or click to strike: two hits catch a hider.", "Listen for the rhythm of digging: that is somebody burrowing."],
		["If you brought it, STOMP shakes the ground and collapses fresh hider tunnels nearby.", "ROAR scares hiders into moving, and they make noise when they do."],
		["LISTEN to the ground. TRAIL shows where hiders walked. PURSUIT DIG tears through a hider's narrow tunnel."],
	],
}

static func coach_tip(role: String, rounds: int, t: float, hiding: bool) -> String:
	if rounds >= COACH_ROUNDS or not COACH.has(role):
		return ""
	var tier: Array = COACH[role][clampi(rounds, 0, COACH[role].size() - 1)]
	var i := 0 if hiding else mini(int(t / COACH_STEP_S), tier.size())
	if i >= tier.size():
		return ""                  # all of this round's tips have been shown
	return tier[i]

## The pause menu's page: every control of one role and what each move does, including what it costs (everything is heard).
const PAUSE_COMMON := """[b]EVERYONE[/b]
[b]W A S D[/b]  move.  [b]Shift[/b] run (loud).  [b]Ctrl[/b] creep (quiet).
[b]Left mouse[/b]  LOUD SONAR: lights the walls far away for a moment; everyone in earshot hears it.
[b]1[/b]  QUIET SONAR: a short-range sonar nobody hears.
[b]Right mouse (hold)[/b]  DIG earth, sediment and soft rock. Loud and it shakes the ground. Hard rock and masonry cannot be dug.
[b]Space[/b]  jump. Again next to a wall or ceiling: cling. Hold in the air: glide.
[b]G[/b]  throw a stone: it clacks where it lands, a false sound.   [b]Esc[/b] this menu.   [b]F4[/b] audio sliders.
"""
const PAUSE_HIDER := """[b]YOU ARE A HIDER[/b]: stay free until the hunt ends. Two hits catch you: the first wounds you (slower, louder), the second is final.
[b]SCREECH[/b]  a shriek that overwhelms any hunter who hears it for about 3.5 s: white screen, hears nothing, and any pursuit dig stops. Everyone hears it. 25 s.
[b]FALSE CALL[/b]  throws a decoy up to 14 m ahead of you that scuttles away making footsteps and chitters for 9 s. 10 s.
[b]BURROW[/b]  dig about 2.4 times faster for 5 s: an emergency escape, very loud. 30 s.
[b]HUSH[/b]  stand perfectly still for up to 7 s and make a fifth of the noise. Moving or digging ends it. 20 s.
[b]C[/b]  crawl through crevices the hunter is too big for.   [b]Z / X[/b]  tribe call "here" / "danger".
[b]Hiders dig narrow tunnels[/b] the hunter's body does not fit. Its stomp makes fresh tunnels creak and then fill with soft rubble, so keep moving.
"""
const PAUSE_HUNTER := """[b]YOU ARE THE HUNTER[/b]: catch every hider before the time is up. Two hits catch a hider.
[b]Left mouse / 2[/b]  STRIKE: a short wind-up with an audible thud, then a hit on whatever is in front of you; about 1.4 s to recover. The screen tells you HIT, CAUGHT or MISSED. Running + left mouse: a lunge.
[b]STOMP[/b]  a blow into the ground: hiders within 14 m stagger and make noise, wall-clingers fall, and fresh narrow tunnels creak and collapse 1.4 s later. Everyone hears it. 14 s.
[b]ROAR[/b]  hiders within 10 m cry out and stumble. 18 s.
[b]LISTEN[/b]  you cannot move for 4 s but feel footsteps and digging far more. 10 s.
[b]TRAIL[/b]  yellow marks where hiders dug in the last two minutes (a little off). 20 s.
[b]PURSUIT DIG[/b]  for 5 s your claws tear through rock, wide enough for you, very loud, and you stay rooted. A screech stops it. 22 s.
[b]TONGUE[/b]  sticks to the first hider in line within 10 m and reels them in for a second. 13 s.
[b]Your own digging[/b] is quick, but hider tunnels are narrow, so use the stomp, listen for the rhythm of digging, or wait at an exit.
"""

static func pause_help(role: String) -> String:
	return (PAUSE_HUNTER if role == "hunter" else PAUSE_HIDER) + "\n" + PAUSE_COMMON
