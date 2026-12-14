class_name UiText
extends RefCounted
## The in-game "How to play" text (menu). Kept in one place so it matches the handout.

const HELP := """HOW IT WORKS
Nobody can see. You hear, you feel the ground, and you light up the walls for a moment with a click. Everything that tells you something tells the others something too.

EACH ROUND
A hunter is drawn at random. The hiders get 20 s to run and hide while the hunter is held back and hears nothing; then the hunter has 3 minutes to catch everybody. Two hits catch a hider. The hunter wins if all are caught, the hiders win if one is still free at the end.

SENSES
Q  click: shows the walls nearby (others can hear it).   E  call: farther, louder.
White rings are sounds (a direction hint, not the source). Coloured outlines are rock: orange earth, yellow sediment, green soft rock, blue hard rock, magenta masonry, cyan water.
If two players click close together, each sees the other for a moment.

MOVING
W A S D move, Shift run (loud), Ctrl creep (quiet), C crawl. Space jump; Space twice next to a wall or ceiling to cling; hold Space to glide. Right mouse (hold): dig. G throw a stone (a false sound).

HIDER MOVES
R  screech: a hunter who hears it is blinded and deafened for a few seconds. Loud, and it points to you.
V  false call: a call that lands ahead of you, to lead the hunter away.
B  emergency burrow: dig much faster for a few seconds. Very loud.

HUNTER MOVES
Left mouse: strike (short wind-up).   R  stomp: shakes hiders off walls and ceilings and makes them stumble (wind-up first).
V  roar: nearby hiders cry out.   B  listen: stand still and feel the ground much better.   T  trail: shows where hiders dug a while ago.

Esc: menu.   F4: audio sliders."""
