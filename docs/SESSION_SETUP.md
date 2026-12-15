# THE BLIND TRIBES: how to set up a session with friends

2 to 4 players (one hunter, one to three hiders). One person hosts, the others join. Everybody needs the same game package (`BlindTribes-Playtest.zip`: unzip, run `Play.bat`). Headphones help a lot: the whole game is sound.

## Pick how you connect

| Situation | What to do |
|---|---|
| Everybody on the same home network (same Wi-Fi or router) | **Option A**, nothing to install |
| Friends far away, no VPN and no router settings | **Option D** (playit.gg, free, only the host sets it up: about 10 minutes) |
| Friends far away, everybody happy to install a VPN | **Option B** (Tailscale, free, about 5 minutes each) |
| Far away, and you know how to forward a router port | Option C |

### Option A: same network

1. **Host:** start the game, press **Host a game**. The lobby shows `Friends in the same home or house: Join with  192.168.x.x`. Press **Copy the address** and send it to your friends in chat.
2. **Friends:** press **Join a game**, paste the address, press **Join**.
3. Windows asks once whether the game may use the network: the host presses **Allow** (private networks is enough).
4. Nobody chooses a role: each round the game picks one player at random to be the hunter (everybody hunts once before anyone hunts twice) and the rest hide. Alone, you play against an AI hunter.
5. Everybody presses **I am ready**. The host presses **Start the session**.

### Option B: friends far away (Tailscale)

1. Everybody (host and friends) installs Tailscale from tailscale.com and signs in. Easiest: the host invites the friends to their tailnet from the Tailscale admin page, or each friend shares their device with the host.
2. Check that Tailscale is connected on all machines.
3. The host starts the game and presses **Host a game**. The lobby shows a second line: `Friends far away, with the same VPN (Tailscale): Join with  100.x.x.x`. Press **Copy the address** (it copies the home-network address if there is one; for far-away friends read the 100.x.x.x address from the lobby and send that instead).
4. Friends press **Join a game**, paste the 100.x.x.x address and press **Join**.
5. Allow the game through the Windows firewall on the host when asked.

Do not use a public IP from "what is my IP" sites unless you do Option C; it does not work without a port forward.

### Option C: port forwarding

On the host's router forward **UDP port 24680** to the host's PC, allow the game through the Windows firewall, then friends join with the host's public IP (search "what is my IP"). Many ISPs block this; Tailscale is simpler.

### Option D: friends far away, no VPN, no router settings (playit.gg)

Only the **host** does this; friends install nothing but the game. playit.gg is a free service that gives your PC a public address and passes the game's traffic through its servers (so a little more delay than a direct connection). **Not tested by us yet: this is the first thing to try, please report how it goes.** The button names on their website may differ a little from the steps below (written from their own guides).

1. Go to **playit.gg**, create a free account and download the **playit agent** for Windows (an .exe). Run it. It prints a **claim link**: open it in your browser, sign in, and approve the agent.
2. In the playit website, open your agent and **add a tunnel**. Choose **Custom UDP** (the game uses UDP only; a free account may not offer TCP, and the game does not need it). Set the **local port to 24680**, then create it. The tunnel's page shows a public address such as `something.example.link:12345` (an address and a port).
3. Start the game and press **Host a game**. Leave the playit agent running the whole time. Allow the game through the Windows firewall if asked.
4. Send your friends the public address **with its port**, exactly as playit shows it: `address:port`.
5. Friends press **Join a game**, paste `address:port` and press **Join**. (If the lobby only shows a 192.168 address, ignore it: that is for your own house.)
6. Everybody presses **I am ready**, the host presses **Start the session**.

If it fails: check the agent shows as connected and the tunnel is **UDP** with local port **24680**; check the game was already hosting before friends joined; try the tunnel's **IP** instead of its name; a few internet providers block playit's website (a VPN or phone hotspot on the host side usually fixes that).

## If it does not connect

- Friends see "Could not reach the host": the host must already be in the lobby; check the address digits; on Option A make sure both are on the same Wi-Fi (guest Wi-Fi networks often isolate devices).
- Host sees the lobby but nobody joins: the Windows firewall prompt was dismissed. Allow `TheBlindTribes.exe` for private networks (Windows Security, Firewall, Allow an app).
- Several addresses listed: use the one shown on the "same home" line. Addresses that start with 192.168.137 or 172. are usually virtual adapters.
- Voice chat: use Discord or similar, but please do not describe what you hear during a round; talk between rounds.

## Voice chat and the microphone

Hold **V** during a round to talk. Hiders hear each other (within 25 m); the hunter hears only creature chittering that gives away where someone is talking, never the words; if you are the hunter, hiders hear your speech turned into a growl. Try it first: main menu, **Test your microphone and the voices**. Use headphones, and switch Discord off during rounds, or the game's voice has no point. Windows must allow microphone access for desktop apps (Settings, Privacy, Microphone). Nothing is recorded. One honest limit: voice passes through the host's computer, so if the host is the hunter their game could in principle keep the hiders' voices; it does not, but if you care, let a hider host.

## Round numbers (optional)

The host's game writes one line of numbers per round (who won, how long, which abilities were used, what first gave each hider away; never voice or words) to `%APPDATA%\Godot\app_userdata\The Blind Tribes\telemetry\rounds.jsonl`. It stays on that PC. If you are happy to, send that file after the session.

## During the session

- Do **not** call out what you hear during a round. The point is to work it out by ear.
- After each round the host starts the next one. Write down anything odd: what you were doing, roughly when.
- After a few rounds, send your notes: what gave hiders away, whether the sounds could be told apart, whether the hiding time (20 s) and hunt (4 min) felt right.
- The host can tick **A hider who stays still for 30 s calls out by itself** in the lobby if rounds stall because everybody hides silently.
