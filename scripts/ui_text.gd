class_name UiText
extends RefCounted
## The in-game "How to play" text (menu). Kept in one place so it matches the handout.

const HELP := """HOW IT WORKS
Nobody can see. You hear, you feel the ground, and you light up the walls for a moment with a click. Everything that tells you something tells the others something too.

EACH ROUND
A hunter is drawn at random. The hiders get 20 s to run and hide while the hunter is held back and hears nothing; then the hunter has 3 minutes to catch everybody. Two hits catch a hider. The hunter wins if all are caught, the hiders win if one is still free at the end.

SENSES
Left mouse (or Q)  click: a short, silent sonar. Nobody hears it.
Right mouse (or E)  call: a long, loud sonar that shows far more, but everyone within earshot hears it.
What you have scanned stays drawn faintly, so you build a picture of the cave. It is not updated until you scan that place again, so a tunnel somebody dug or sealed after you left still looks as you remember it.
White rings are sounds (a direction hint, not the source). Coloured outlines are rock: orange earth, yellow sediment, green soft rock, blue hard rock, magenta masonry, cyan water.
If two players click close together, each sees the other for a moment.

MOVING
W A S D move, Shift run (loud), Ctrl creep (quiet), C crawl. Space jump; Space twice next to a wall or ceiling to cling; hold Space to glide. G throw a stone (a false sound).

NUMBERED BAR
1  dig (hold, no cooldown, for everyone)

HIDER MOVES
2  screech: a hunter who hears it is blinded and deafened for a few seconds. Loud, and it points to you.
3  false call: a call that lands ahead of you, to lead the hunter away.
4  emergency burrow: dig much faster for a few seconds. Very loud.

HUNTER MOVES
2  strike (short wind-up; two hits catch a hider).   3  stomp: shakes hiders off walls and ceilings and makes them stumble.
4  roar: nearby hiders cry out.   5  listen: stand still and feel the ground much better.   6  trail: shows where hiders dug a while ago.

Esc: menu.   F4: audio sliders."""
