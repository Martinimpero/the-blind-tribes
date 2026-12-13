# THE BLIND TRIBES: how to set up a session with friends

2 to 4 players (one hunter, one to three hiders). One person hosts, the others join. Everybody needs the same game package (`BlindTribes-Playtest.zip`: unzip, run `Play.bat`). Headphones help a lot: the whole game is sound.

## Pick how you connect

| Situation | What to do |
|---|---|
| Everybody on the same home network (same Wi-Fi or router) | **Option A**, nothing to install |
| Friends far away | **Option B** (Tailscale, free, about 5 minutes each) |
| Far away, and you know how to forward a router port | Option C |

### Option A: same network

1. **Host:** start the game, press **Host a game**. The lobby shows `Friends in the same home or house: Join with  192.168.x.x`. Press **Copy the address** and send it to your friends in chat.
2. **Friends:** press **Join a game**, paste the address, press **Join**.
3. Windows asks once whether the game may use the network: the host presses **Allow** (private networks is enough).
4. Choose who is the **chaser** (the hunter): exactly one player. The host starts as the chaser; to change, the host presses "I am the chaser" to give the role up and somebody else presses **I want to be the chaser**. The session cannot start while nobody is the chaser. The host can tick whether the role passes on to the next player each round.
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

## If it does not connect

- Friends see "Could not reach the host": the host must already be in the lobby; check the address digits; on Option A make sure both are on the same Wi-Fi (guest Wi-Fi networks often isolate devices).
- Host sees the lobby but nobody joins: the Windows firewall prompt was dismissed. Allow `TheBlindTribes.exe` for private networks (Windows Security, Firewall, Allow an app).
- Several addresses listed: use the one shown on the "same home" line. Addresses that start with 192.168.137 or 172. are usually virtual adapters.
- Voice chat: use Discord or similar, but please do not describe what you hear during a round; talk between rounds.

## During the session

- Do **not** call out what you hear during a round. The point is to work it out by ear.
- After each round the host starts the next one. Write down anything odd: what you were doing, roughly when.
- After a few rounds, send your notes: what gave hiders away, whether the sounds could be told apart, whether the hiding time (20 s) and hunt (3 min) felt right.
- The host can tick **A hider who stays still for 30 s calls out by itself** in the lobby if rounds stall because everybody hides silently.
