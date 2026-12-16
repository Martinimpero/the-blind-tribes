# THE BLIND TRIBES: playtest handout (hide-and-seek prototype)

Nobody can see. One player is the **hunter**, the others are **hiders**. You find each other only by sound, by ground vibration and by sonar pulses. 2 to 4 players. Please do not describe what you hear to each other during a round: the point is to work it out yourself.

## How a round works

1. **Hiding period (20 s).** The hiders run off and hide. The hunter is held in place and cannot hear anything.
2. **The hunt (4 min).** The hunter is released and tries to catch every hider with a strike (key 2). The strike is committed: a short wind-up (about 0.35 s, with an audible thud and half speed), then the hit lands where you aimed, so a hider who steps away in time is safe. After a strike the hunter needs about 1.4 s before the next one. **It takes two hits to catch a hider:** the first wounds (the hider cries out, moves slower and is louder for 20 s, and the next 1.5 s of hits do not count), the second catches.
   Each side also has special moves on the numbered keys (digging is right mouse; 1 is the quiet sonar): hiders screech (blinds a hunter who hears it), send a false call ahead of them, burrow in an emergency, or hush (keep still to go almost silent); the hunter stomps (shakes hiders off walls), roars (nearby hiders cry out), listens to the ground, or investigates old digging. Each costs the user: it is loud or leaves you exposed, and it has a cooldown (see Controls). The menu has a **How to play** page.
3. A hider that is caught is out for the round, and the cave goes quiet for you (you hear only the shared ambience): you cannot see or hear the hunt, so there is nothing to relay to friends over voice chat. The result screen tells the whole story. **The hunter wins if everybody is caught; the hiders win if one of them is still free when the timer ends.**
4. The end screen shows a table: for every player the role, what happened (caught at 1:12 / survived / caught 2 of 3), the points earned and the running total, plus who leads the match. Guests press **I am ready for the next round** (the host sees how many are ready); the host starts the **next round**, or a **Rematch** (scores back to zero, the hunter draw starts over). The next round: the hunter is drawn at random each round (everybody hunts once before anyone hunts twice). Points: the hunter gets 1 per catch, every hider still free at the end gets 2. Hiding in the start chamber does not work (the nest is off limits: 8 s there counts as caught).

Alone, you are a hider and an AI hunter hunts you.

## Setup, tester package (no Godot needed)

Unzip `BlindTribes-Playtest.zip` and run `Play.bat`. In the menu:

- **Host a game**: you land in a lobby that shows the address to give your friends (**Copy the address** copies it). Friends press **Join a game**, paste it and press **Join**. Each round one player is picked at random to be the hunter (everybody hunts once before anyone hunts twice); the others hide. Everybody presses **I am ready**; the host presses **Start the session**. Up to 3 guests join.
- **Join a game**: paste the host's address (the port is optional), press **Join**, then **I am ready**.
- **Play solo against the AI hunter**.
- **Audio settings**: also in game with **F4** (please tell us what levels feel right).

Step by step, including friends far away (Tailscale) and troubleshooting: see `SESSION_SETUP.txt` in this package.

The host's PC must accept UDP port 24680 (allow it in the Windows firewall prompt; over the internet use a VPN such as Tailscale or forward that port). **Esc** opens the menu; the game keeps running while it is open.

## Voice test (this build: please try this first)

The microphone is **open** in a round (only speech is sent). Use headphones, not speakers, or the mic will pick up the game. Push to talk (hold **V**) is an option in Audio settings (F4).

1. **Alone first:** menu > **Test your microphone and the voices**. Just talk (open mic) or press **T** for a test voice. Keys 1/2/3 switch what you hear: 1 = your voice as another hider would hear it, 2 = what the hunter would get instead (creature chittering that carries no words), 3 = the hunter's growl made from your voice. Esc goes back.
2. **In a round with friends:** hiders hear each other's real voice when close (about 25 m, muffled through rock). The hunter never hears words: only a shared chittering at the spot where someone spoke, the same for everybody, so it does not tell who. Hush makes you quieter and silent to the hunter; False Call fakes chittering. The hunter can also talk: hiders hear a growl, not the voice. Caught players hear nothing of the live round.
3. **Please tell us:** can you understand each other clearly; does the chittering sound like a creature and does it ever give away words; is the growl scary or silly; is 25 m about right; did talking feel worth the risk; any echo, crackle or delay; did the mic work first try (a crossed-out mouth icon while holding V means it did not).

**If nobody hears you:** in push to talk, a note appears at the bottom left saying why (not a multiplayer round, nobody connected, you were caught, or the hunter is still held during the hiding time). Only hiders hear other hiders; the hunter only ever hears chittering, and hiders hear the hunter as a growl, so in a two-player round the hider does not hear the hunter's words and the hunter does not hear the hider's. If the microphone gives no sound the game says so and tries your other microphones; you can also pick one in Audio settings (F4) or press M in the voice lab (the bar there moves with your voice). Check the Windows microphone privacy setting for desktop apps. Quiet microphones are boosted automatically.

Nothing is recorded or saved. Voice goes through the host's PC (see `VOICE.txt`). Round numbers are saved locally in `telemetry/rounds.jsonl` in the game's data folder: you can send that file if you like.

## Controls

| Key | Action |
|---|---|
| W A S D | Move |
| Shift / Ctrl (hold) | Run (loud) / creep (quiet) |
| 1 | **Quiet sonar**: a short-range sonar that shows the walls around you for a moment. Nobody hears it. About 8 s before you can use it again |
| Left mouse | **Loud sonar**: shows much farther, but it is loud and everybody within earshot hears it (6 s recharge). Seeing is a risk |
| 2 | Hunter: strike (wind-up about 0.35 s, then catches a hider within reach; about 1.4 s recovery). While running: a 3 m lunge. Hider: screech (below) |
| Right mouse (hold) | **Dig** into earth, sediment and soft rock; no cooldown. Hard rock cannot be dug. Digging is loud and shakes the ground |
| G | Throw a stone (3 in the pouch, one comes back every 25 s). It clacks where it lands: a false sound for the hunter |
| Space | Jump. Space again next to a wall or ceiling: cling and walk along it. Hold Space while falling: glide (hiders; also the hunter) |
| C | Crawl through narrow crevices (hiders only: the hunter is too big) |
| Z / X | Tribe call "here" / "danger" (hiders) |
| 2 (hider) / 3 (hunter) | **First special move.** Hider: **screech** (a shriek heard from far away; a hunter who hears it is overwhelmed for about 3.5 s: white screen, ringing, hears nothing; 25 s before you can screech again; it tells the hunter roughly where you were). Hunter: **stomp** (0.8 s wind-up with an audible thud and half speed, then a blow into the ground: every hider within 14 m staggers for a moment and makes a noise, and one clinging to a wall or ceiling falls; 14 s before the next; it shows where you are). The corner of the screen shows the move and its cooldown |
| 3 (hider) / 4 (hunter) | Hider: **false call**, a tribe call that sounds up to 14 m ahead of you (10 s). Hunter: **roar**, hiders within 10 m cry out and stumble for a moment (18 s) |
| 4 (hider) / 5 (hunter) | Hider: **emergency burrow**, dig about 2.4 times faster for 5 s, very loud (30 s). Hunter: **ground listening**, you cannot move for 4 s but feel footsteps and digging much farther (10 s) |
| 5 (hider) | Hider: **hush**, stay perfectly still for up to 7 s and make a fifth of the noise (steps, breath). Moving or digging ends it; it cannot be started while moving (20 s) |
| 6 (hunter) | Hunter: **trail**, shows yellow marks where hiders dug 6 s to 2 min ago within 14 m, slightly off (20 s) |
| 7 (hunter) | Hunter: **pursuit dig**, for 5 s the claws dig about 7 times faster than the hunter's normal digging and about 2.4 times faster than a hider, opening a tunnel wide enough for the hunter; very loud, the hunter stays put while digging (22 s). Hiders dig narrow tunnels (1.1 m) the hunter's body does not fit; the hunter's own digging is slow (1.8 s a bite against 0.6 s). The stomp also makes dug tunnels within 14 m creak, then 1.4 s later fill with soft rubble (never next to a player; a hider digs through it quickly) |
| Esc | Menu |
| F4 | Audio sliders |

## What to know

- Everything makes sound. The hunter is big and heavy: its steps are deeper and slower than yours. Hiders sound lighter and quicker. Creeping is quiet, running is loud.
- The hunter feels the ground more strongly than a hider does. Standing still lowers what you give away; digging, running and calling raise it.
- Water changes sound: wading is loud in the air and quiet in the ground. Stones and dripping water are not creatures.
- Hunter climbing and gliding have their own deep, heavy sounds, different from walking.
- The host can switch on an optional lobby rule: a hider who stays completely still for 30 s calls out by itself (like a tribe call, repeating every 5 s while still). It is off by default.
- A sonar pulse tells **you** about the walls, and **a creature it bounces off in line of sight (within the pulse's reach) flashes into view for about a second, if it is moving or busy digging**. A creature that is completely still (a hushed hider, a hunter standing and listening) is not seen. Both sonars do this, and the quiet one makes no noise, so it is a real risk to move near a hider's sonar. (**Balance flag, PENDING human testing:** is the quiet sonar now too strong for hiders?) The **sonar clash** still shows you each other for longer when you both click within 2 seconds.
- Status is shown and heard too: wounded = pulsing red edges and a heartbeat; hush = a cool blue glow and a soft breath in/out; standing in the starting nest = pulsing amber edges and a ticking alarm; overwhelmed = the white-out and ringing; listening to the ground = blue edges and a deep hum; out of the round = the view dims with a crossed-out ear. Only the timer and your role are text.
- Hits are shown and heard, not written: a hider sees red claw slashes and hears a blow and a yelp (a caught hider: the screen closes in dark red and a deep boom); a hunter sees a gold impact burst (a catch: a double ring) with a crunch or a boom, and a miss is a grey swipe and a whoosh.
- Outline colours show what the rock is made of: brown earth, yellow sediment, grey rock (duller: soft, can be dug; brighter: hard, cannot be dug), purple ancient masonry (cannot be dug), blue water. White rings are sounds.

## What we want to learn

Note answers, rough timings and anything confusing. Most wanted:

1. **Hunter:** could you find anyone? What gave them away? Did the round ever stall because nobody made a sound?
2. **Hider:** did you feel hunted? What worked: staying still, digging away, a thrown stone, water?
3. **Could you tell who made a sound** (a teammate, the hunter, water, a stone) by ear?
4. Was the hiding period long enough? The 4-minute hunt?
5. Did anything snap you backwards, freeze, disconnect or look wrong? (Note what you were doing.)
6. Was the lobby, ready and next-round flow clear?
7. **Moves (1 to 6):** which did you use most, which never? Did any feel useless or unfair? Landing from a high drop is now audible too.
8. **Screech and stomp:** did the white-out and the ringing feel fair, or like a free escape? Did you dodge a stomp in its wind-up? Was it clear when the move was ready?

## GAMEPLAY VALIDATION REQUIRED: the actual chase experience (human testing only, pending)

The digging/pursuit system (narrow hider tunnels, hunter pursuit dig, stomp collapse, disturbance trails, screech interruption) is approved as it stands; numbers are NOT changed without evidence. What no automated test can judge, and a human session must:

- **Can the hunter catch up?** Does a chase end, or can a good hider run forever?
- **Is a branching tunnel network unbeatable?** Did a hider ever feel completely safe once inside?
- **Intercepts:** can the hunter cut off a tunnel exit by thinking, or only by luck?
- **Pursuit dig:** exciting (a loud, committed gamble the hider can answer with a screech or by moving) or simply unavoidable?

The AI hunter now uses the same moves (stomp collapse, pursuit dig, exit interception) from what it hears only, so a solo run is a first impression, not a replacement for humans. Status: PENDING, recorded as an open requirement.

Thank you. Please send your notes to the developer after the session.
## Close-range sight (new)

When two players are within 6 m of each other, in line of sight (not through rock), and one of them is **making noise right now** (steps
you can hear, a sonar click, a call, talking), the other sees that player's model, live, for about a second after the last sound. It works
both ways and for every role: hunter sees noisy hiders, hiders see the noisy hunter and each other. Standing still and silent, or creeping
so quietly you are not heard, keeps you unseen. Worth checking: does it make hide-and-seek too easy up close, and is 6 m the right range
(`close_see_range` and `close_see_hold` in `resources/tuning.gd`)?

## Look change: textured sonar is the default, no wireframe

The textured terrain (each rock material shows its own texture where the sonar reaches) is now on by default, and the thin grid and
height-contour lines ("wireframe": distance rings on the walls, the remembered-area grid) are gone in that look. Outlines of shapes
stay. Audio settings (F4) can switch the texture off again (outline-only look).

## Water, lakes and looks (new)

* **Lakes.** Every map has more water and bigger lakes: Cathedral 7, Deep 4, Warren 6, Flooded Caverns 8 (generated caves have 2 to 6, wider
  than before). They are shallow, but the middle is deeper than a hider's eyes (about 1 m), so a hider can slip under completely.
* **Under water you are blind, silent and forget.** With your eyes under the surface you see nothing (only sound rings remain), the map you had
  explored is wiped for good, you cannot use any sonar, call, screech or other ability (none reaches anyone) and your voice is cut (nobody hears
  you). Come up and your eyes work again, with an empty map. Wading sounds still carry, so splashing in gives you away.
* **Materials.** Columns, arches, walls, ledges and stairs are masonry on every map (and the pillars of generated caves). Material borders blend
  (a wandering seam and a soft colour transition) instead of hard squares, colours are muted ground tones and the whole picture is dimmer.

## Second batch (loadouts, tongue, decoy, cube, natural water, Cathedral)

* **Loadout (Witch It style).** Each player brings **2 abilities per role** (button "Choose your abilities" in the menu, and "Your abilities" in
  the lobby; kept between runs). Hider pool: Screech, False call, Burrow, Hush. Hunter pool: Stomp, Roar, Listen, Trail, Pursuit dig, **Tongue**.
  The bar shows only the two you brought (hider keys 2 and 3, hunter keys 3 and 4; the hunter's 2 is the strike) and the host refuses any
  ability you did not bring.
* **Tongue (hunter).** Fires along the view up to 10 m: sticks to the first hider almost straight ahead with nothing solid between and reels
  them in for 1.1 s (they cannot walk away and drop off any wall). No damage: you still need the strike. 13 s cooldown; a miss is just a sound.
* **Hunter digs and climbs faster than hiders** (bite 0.4 s against 0.6 s; wall speed x1.6) on top of running faster.
* **False call = a moving decoy.** It scuttles away along the floor for 9 s making footsteps and chitters, turning at walls, ends if the hunter
  walks into it.
* **Undiggable cube.** Every map is a closed block: 3 m of bedrock on the sides (1 m above and below) that nothing can dig into.
* **Water has natural shapes.** Lakes are bent chains of lobes (never circles), with bays, and rivers (shallow fords you can walk across, about 0.4 m deep) wind out of them across the hall until a
  wall. No text appears when you are under water.
* **The Cathedral is built, not dug:** square vestry, crypts with columns, an arcade of pillars with stone beams and ribs across the nave,
  square corridors. The other maps keep their burrow/cave look.
