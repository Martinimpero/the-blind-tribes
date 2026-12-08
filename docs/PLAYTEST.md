# THE BLIND TRIBES: playtest handout (prototype)

Two players, one cave, no light. You find things by sound. Please play **without telling each other what the other sees**: talk only the way your tribe would (the in-game calls).

## Goal

Catch prey, bring **2 food** back to the start chamber, and keep both players alive. Lose if both die.

## Setup, tester package (no Godot needed)

Unzip `BlindTribes-Playtest.zip`. The easiest way: run `TheBlindTribes.exe` (or `Menu.bat`). A start menu lets you choose the **handcrafted cave** or a **generated terrain cave** (tick the box and pick a seed), then **Play solo**, **Host a session**, or **Join** (type the host's IP address; `127.0.0.1` if on the same PC). When joining, use the same cave setting and seed as the host.

Shortcuts without the menu: `Host.bat` / `Join.bat` (handcrafted cave) and `Host-Terrain.bat` / `Join-Terrain.bat` (generated cave, seed 1). The host's PC must accept UDP port 24680 (allow it in the Windows firewall prompt; over the internet the host also needs that port forwarded). `Solo.bat` plays alone on the handcrafted cave. This build has no dev labels, so skip the F3 step below. The generated cave is new and less tested: tell us what looks or feels wrong.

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
| Left mouse | Click: a short sonar pulse |
| Right mouse | Call: a longer, louder pulse |
| Space | Pounce (a 3 m lunge; your whole body hurts what it touches) |
| Q | Dodge |
| Z / X | Tribe call "here" / "danger" |
| E | Pick up or drop food. Hold to push food (while crawling) or to revive a teammate |
| Esc | Release the mouse |

## Bringing food home

The tunnel to the start chamber is a crawlspace, and you cannot crawl while carrying. So: carry the carcass to the tunnel mouth (E picks up and drops), drop it there, press C to crawl, get behind it facing the tunnel, then **hold E and crawl forward** to push it through. Holding E and pressing S pulls it back toward you. A teammate can do the pushing while you watch for the predator.

## What to know

- Everything makes sound, and the predator hears you. Running and calling are loud; creeping is quiet.
- The tunnel out of the start chamber is a crawlspace. The predator is too big to enter it.
- Food can be carried standing (slow, loud) or pushed while crawling. A carcass can only be pushed through a crawlspace.
- Two predator hits down you; a downed player bleeds out in 60 s and can be revived by a teammate holding E within 1.2 m for 4 s. One hit injures you (slower, louder, drops food); 10 s resting in the start chamber heals you.

## What we want to learn

Please note answers, rough timings and anything confusing. The three things we most want to know:

1. **Own actions feel late?** When you click or call, does the pulse come back noticeably after you press? (Hosts and clients differ; with `-Latency 100` it is about 0.12 s on the joining player.)
2. **Pulled back?** Does the game ever snap you backwards while moving normally, for example after a sprint or pounce?
3. **Rescue:** when one of you is downed, is it clear what to do, and does the revive feel fair against the predator?

Also welcome:

- Did you win? How long did it take, and who did the work?
- Where did you get lost, and what sound helped you find your way?
- Could you tell the predator from the prey by sound alone?
- Was there a moment you felt safe? Was it fun to feel hunted?
- Anything that broke, froze or disconnected (note what you were doing).

Thank you. Please send notes to the developer after the session.
