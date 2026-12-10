# THE BLIND TRIBES: playtest handout (prototype)

Two players, one cave, no light. You find things by sound. Please play **without telling each other what the other sees**: talk only the way your tribe would (the in-game calls).

## Goal

Catch prey, bring **2 food** back to the start chamber, and keep both players alive. Lose if both die.

## Setup, tester package (no Godot needed)

Unzip `BlindTribes-Playtest.zip` and run `Play.bat` (or `TheBlindTribes.exe`). The start menu offers:

- **Play solo** on the generated cave.
- **Host a session**: you land in a lobby that shows your address (a friend on the same network, or `127.0.0.1` on the same PC). Press **I am ready**; when your friend has joined and is ready too, press **Start the session**. You can change the cave seed in the lobby.
- **Join a friend's session**: type the host's IP address, press Join, then **I am ready** in the lobby. The host chooses the cave.
- **Audio settings**: master volume and one slider per sound category (also in game with **F4**, and in the Esc menu). Please tell us what levels feel right.

After a session the host can send both of you back to the lobby to play again. **Esc** in game opens the menu (resume, audio, leave); with two players the game keeps running while it is open.

The host's PC must accept UDP port 24680 (allow it in the Windows firewall prompt; over the internet the host also needs that port forwarded).

**Handcrafted reference cave** (the original hand-built map, kept as a test map): `Solo-Handcrafted.bat`, `Host-Handcrafted.bat` and `Join-Handcrafted.bat` (these skip the lobby). Press **F3** in the start menu to reveal the handcrafted option there too. We would like each pair of testers to play **both** caves.

This build has no dev labels, so skip the F3 step below. Tell us what looks or feels wrong.

## Setup, from the project folder (developers)

You need Godot 4.7 and the project folder. One player hosts, the other joins:

```powershell
./play_coop.ps1 host
./play_coop.ps1 join <host IP>          # 127.0.0.1 on the same PC
```

Add `-Latency 100` to both to simulate a slow connection. The host's port is 24680 (UDP); on the same network you only need the host's local IP.

**Press F3 once at the start to turn dev labels off.** They show colours and names that the real game would not.

## Controls

| Key | Action |
|---|---|
| W A S D | Move |
| Shift / Ctrl (hold) | Run (loud) / creep (quiet) |
| C | Crawl on or off (needed for tunnels and crevices) |
| Q | Short sonar click |
| E | Long sonar pulse: longer and louder |
| Left mouse | Melee: a short claw strike at what is right in front of you |
| Right mouse | Lunge (3 m; your whole body hurts what it touches) |
| R (hold) | Dig into earth, sediment and soft rock where you look (generated cave only). Hard rock cannot be dug. Each material sounds different (dull earth scrape, grainy sediment, sharp rock cracks) and shakes the ground a different distance; holding R on hard rock is a failed strike: a loud ring, no hole |
| V (toggle) | Cling to the nearest rock surface within about 1 m (generated cave only) and walk along it: walls and the ceiling included. Look and move as normal; the world turns with you. Press V again, or walk off the end of the surface, to let go and fall (provisional: first version, no sounds yet) |
| G (hold, in the air) | Glide: slows the fall and carries you forward in the direction you face. No lift, so you only lose height; look down to dive faster, look up to float longer, S brakes. Does nothing on the floor. Heard as a faint wind (provisional) |
| F | Pick up or drop food. Hold to push food (while crawling) or to revive a teammate |
| Space | Dodge |
| Z / X | Tribe call "here" / "danger" |
| Esc | Menu (resume, audio, leave) |
| F4 | Audio sliders |

## Bringing food home

The tunnel to the start chamber is a crawlspace, and you cannot crawl while carrying. So: carry the carcass to the tunnel mouth (F picks up and drops), drop it there, press C to crawl, get behind it facing the tunnel, then **hold F and crawl forward** to push it through. Holding F and pressing S pulls it back toward you. A teammate can do the pushing while you watch for the predator.

## What to know

- Everything makes sound, and the predator hears you. Running and calling are loud; creeping is quiet.
- The tunnel out of the start chamber is a crawlspace. The predator is too big to enter it.
- Food can be carried standing (slow, loud) or pushed while crawling. A carcass can only be pushed through a crawlspace.
- Two predator hits down you; a downed player bleeds out in 60 s and can be revived by a teammate holding F within 1.2 m for 4 s. One hit injures you (slower, louder, drops food); 10 s resting in the start chamber heals you.

## What we want to learn

Please note answers, rough timings and anything confusing. The things we most want to know:

1. **Own actions feel late?** When you click or call, does the pulse come back noticeably after you press? (Hosts and clients differ; with `-Latency 100` it is about 0.12 s on the joining player.)
2. **Pulled back?** Does the game ever snap you backwards while moving normally, for example after a sprint or pounce?
3. **Rescue:** when one of you is downed, is it clear what to do, and does the revive feel fair against the predator?

Also welcome:

- **Sound comfort:** is the default volume comfortable? Which sounds tire you, which did you want louder? Are the sonar lines (contours) too busy or too faint?
- **Lobby and menus:** was anything confusing about hosting, joining, ready, the Esc menu or the end screen?
- Did you win? How long did it take, and who did the work?
- Where did you get lost, and what sound helped you find your way?
- Could you tell the predator from the prey by sound alone?
- Was there a moment you felt safe? Was it fun to feel hunted?
- Anything that broke, froze or disconnected (note what you were doing).

Thank you. Please send notes to the developer after the session.
