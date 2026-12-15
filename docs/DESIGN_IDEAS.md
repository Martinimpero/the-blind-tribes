# Design ideas: voice, authored maps, additions, cuts

Written 2026-12-15. Nothing here is built yet. Estimates are rough working days for me. Anything marked HUMAN needs real players or real microphones; the automated tests cannot judge it.

## 1. Hider voice chat ("chitter")

**Idea:** hiders can talk to each other in game. Other hiders hear the real voice. The hunter hears only creature chittering that carries no words. Talking helps you coordinate, and it gives you away.

My reading of "does not know who": the hunter learns that someone is talking and where, but not what is said and not which hider it is. If you meant something else (for example hiders not knowing who the hunter is), tell me.

### Rules (proposed)

| Question | Proposal | Why |
|---|---|---|
| How do you talk? | Hold **V** (push to talk). Open mic is an option, off by default. | Talking is a deliberate, costly act. An open mic would leak you by accident. |
| Who hears the real voice? | Living hiders only, 3D positioned, muffled through rock. Range about 25 m. | Hiders must come close to coordinate, which clusters them for the hunter. That is the tension. |
| What does the hunter hear? | Chitter at the speaker's position, plus a sonar-visible event there. Radius smaller than a screech (start at about 14 m). | Reveals location, not content. |
| Does chitter identify the speaker? | No. One shared chitter timbre for all hiders. | Keeps "who" hidden. The hunter can still hear a conversation's rhythm, which is fair. |
| Hush ability | While hushed, your voice only reaches hiders within about 6 m and makes no chitter. | Gives hush a second use: a safe whisper channel with a short range. |
| False call ability | Can also play a fake chitter burst. | The hunter cannot tell a real conversation from a bluff. |
| Hunter voice | None in game. | Nothing to leak, nothing to relay. |
| Dead or spectating | Hear nothing from the round. | Keeps the rule "spectators have no relayable information". |
| Feedback to the talker | A drawn pulse on screen plus a mic level meter. No text. | Matches the "cues, not words" rule. |

A second, louder "call" mode (global to hiders, big chitter radius, hunter gets a directional ping) is a good v2 once the proximity version feels right. I would not build both at once.

### Why the hunter cannot recover the words

The chitter generator is driven by a small parameter stream, not by the audio. Every 20 ms the sender's client reduces the voice to loudness plus a coarse pitch band (4 levels), then the syllable rate is quantised. That is about 100 bytes per second. A test can prove two different sentences with the same loudness shape produce the same chitter, and that the hunter's client never receives a voice packet.

Weak point: if the **host is the hunter**, the raw voice packets pass through the host's process because ENet relays through the host. An honest build discards them. A modified client could record them. For friends this is acceptable; I would note it in the docs rather than build encryption. Cheap mitigation if it ever matters: hiders encrypt voice with a per-round key shared only among hiders (the host relays the key exchange but an honest host never uses it).

### Technical plan (Godot 4.7)

- Capture: `AudioStreamMicrophone` on a muted bus with `AudioEffectCapture`. Needs the project setting `audio/driver/enable_input`. Windows asks for microphone permission once.
- Encode: resample to 12 kHz mono, 8-bit µ-law, with a voice-activity gate so silence sends nothing. About 12 KB/s per talker. Godot has no built-in Opus, so this is the simple option.
- Network: unreliable RPC on its own ENet channel so voice never delays game state. The host relays to living hiders only and to nobody else.
- Playback: small jitter buffer (60 to 100 ms) into an `AudioStreamGenerator` inside an `AudioStreamPlayer3D` at the speaker's position.
- Chitter: new synth voice in `SoundBank` (rapid clicks and chirps, rate from loudness, pitch band from the 4 levels), plus a `hider_chitter` event on `SensoryBus` so it shows on the hunter's sonar.
- Settings: microphone device picker, voice volume and mute on the pause page's audio panel.
- Over a playit.gg relay, expect extra delay. Speech will still be usable but not snappy. HUMAN to judge.

### Risks

- Echo and feedback without headphones. Assume headphones (already the advice).
- Players keep Discord open and talk there, which makes in-game voice pointless. Playtest guidance must say "Discord off during rounds".
- Speech compression sounding bad at 12 kHz 8-bit. Fallback is 16 kHz.

### Build order and estimate

1. Loopback prototype: mic to chitter and to local playback, no network. 1 day. HUMAN gate: does the chitter sound like a creature, does it feel good.
2. Networking and routing, with tests for routing, content-free chitter, bandwidth. 1 day.
3. Pause page settings, drawn feedback, hush and false-call interplay. 0.5 day.
4. Tuning with real players. HUMAN.

Automated tests can cover: codec round trip, hunter never receives voice, dead players receive nothing, chitter ignores content, bandwidth under 20 KB/s per talker. They cannot cover microphone hardware or whether it is fun.

## 2. Authored maps on top of generated ones

I do not know the Mecha Chameleon reference well, so I am working from the idea you described: hand-made levels, plus random variation, like prop hunt games with fixed maps.

**What fixed maps give us:** players can learn the acoustics of a place (the game already has map memory), balance can be tuned by hand, and landmarks can be designed. Pure random caves cannot do that. What random gives: replay value. So mix them.

### Three tiers

1. **Set pieces** (partly there: Great Hall, The Deep shafts, ruin pieces). Authored chambers stamped into a generated cave at chosen anchors.
2. **Authored skeleton, generated skin.** The layout is fixed: rooms, main routes, landmarks, intended hiding spots, spawn areas. The generator adds noise detail, side tunnels, stalactites and which crevices are open, from the round seed. A few variant switches per map (a collapsed tunnel, a flooded passage) change the routes between rounds.
3. **Fully authored.** Everything fixed, only the round's spawn picks vary. Probably only for a tutorial map.

### How to author them

Options, in the order I would try:

- **Blender mesh to volume.** Sculpt or block out the cave as a mesh in Blender (the Blender tools are connected here), export, and voxelise into the terrain volume at load. Best for organic shapes. Needs a voxelise step (about 1.5 days).
- **Layered text or PNG stencils.** Rooms and tunnels as editable layers (one image per height slice) that the generator carves. Easy to diff and test, harder to make organic. About 1 day for the loader.
- **In-editor painting tool** inside Godot. Nicest, most work. Not now.

Each authored map ships a list of explicit markers (hide spots, spawns, landmarks). The existing validity tests (`cave_markers_test`, `spawn_spread_test`, reachability) can run on them unchanged.

### First maps (proposal)

Tied to the existing theme names so the map picker already makes sense:

- **The Warren:** a tight burrow network, many narrow-only passages, tests the AI's tunnel tactics and the dig.
- **The Cathedral:** one huge hall with galleries and a collapsed floor, long sound lines, tests sonar.
- **The Mine:** long straight drifts with side pockets, clear routes to learn by ear.

Estimate: stencil or voxelise pipeline 1 to 1.5 days, then about 1 day per map including tests, then HUMAN tuning.

## 3. Other ideas worth thinking about

Ordered by value for effort.

1. **Round telemetry (local file).** Per round: result, time to catch, each ability use per player, what first revealed each hider. Written to a local file; friends can send it after a session. Cost: 0.5 day. This is what lets us make cuts with evidence instead of guesses.
2. **After-round replay.** A top-down "echo map" showing where everyone walked and when, with sound events marked. Nobody can see during a round, so this is where players learn why they were caught. The position history already exists for sonar glimpses. Cost: 1 to 1.5 days.
3. **Anti-stall pressure.** Rounds stall when hiders sit still (there is already an opt-in auto-call). Better fixes: a shrinking safe area in the last 60 s (flooding or collapse, matches "Flooded caverns"), or hiders needing to touch a few resonance stones that ping them briefly. Cost: 1 day for shrinking.
4. **Hunter count scales with players.** Two hunters at 5 or more players, if you ever allow more than 4. Not now.
5. **Per-round twist.** One small rule change announced by a sound cue: very quiet round (everything's radius halves), loud round, no sonar for the first 30 s. Cheap variety. 0.5 day each.
6. **Tribe cosmetics.** Marking colours and call timbres, given the game's name. Low priority until the loop is proven.

## 4. Things I would consider cutting, only with data

These are hypotheses. I have not seen play data, so none of this should be removed yet.

- **Least-used abilities.** The hunter has about six abilities plus dig, the hider has four plus dig. If telemetry shows some are used rarely or never win anything, cut or merge them. Fewer keys also helps new players.
- **Quiet versus loud sonar** as separate inputs, if one dominates.
- **The old cave generator** (`cave.gd`) once every map uses the terrain cave. Less code to keep working.
- **Setup Options B and C** (Tailscale, router port) from the main page of the setup guide, once playit.gg proves reliable. Keep them as a short fallback section.
- **Remaining on-screen text** (role line, timer) could become icons or sounds, consistent with the recent shift to cues.

## 5. Suggested order

1. Telemetry and replay (about 2 days). Cheap, and it gives evidence for everything else.
2. Voice loopback prototype, then networking (about 2.5 days).
3. Stencil or voxelise loader and the first authored map (about 2.5 days).
4. Anti-stall shrinking and a round twist (about 1.5 days).

## 6. Decisions I need from you

- Voice: proximity only first, or also the global "call" mode? (I recommend proximity first.)
- Voice: is the hunter allowed any voice at all? (I recommend none.)
- Chitter: one shared timbre for all hiders? (I recommend yes.)
- Maps: Blender mesh authoring, or text and image stencils? (I would start with Blender mesh if you are comfortable sculpting; stencils if you want everything in text.)
