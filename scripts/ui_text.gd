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
Hiders dig narrow tunnels the hunter's big body does not fit, and the hunter's own claws are slow. The hunter breaks through with its pursuit dig (key 7), and its stomp makes recently dug tunnels near it creak and then fill with loose rubble that a hider can dig out.

HIDER MOVES
2  screech: a hunter who hears it is blinded and deafened for a few seconds. Loud, and it points to you.
3  false call: a call that lands ahead of you, to lead the hunter away.
4  emergency burrow: dig much faster for a few seconds. Very loud.
5  hush: stay perfectly still and make a fifth of the noise for a few seconds. Moving or digging ends it.

HUNTER MOVES
2  strike (short wind-up; two hits catch a hider).   3  stomp: shakes hiders off walls and ceilings and makes them stumble.
4  roar: nearby hiders cry out.   5  listen: stand still and feel the ground much better.   6  trail: shows where hiders dug a while ago.
7  pursuit dig: for a few seconds the claws break through earth and soft rock quickly and open a tunnel wide enough for the hunter. Loud, and the hunter stays put while digging.

Esc: menu.   F4: audio sliders."""
