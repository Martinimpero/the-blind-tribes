# Voice chat (asymmetric)

Status: implemented, automated tests pass, **not yet judged by human ears**. See "What still needs people" at the end.

## What it does

- **Open mic**: in a multiplayer round the microphone is live and only speech is sent (silence sends nothing). Push to talk (hold **V**) is an option in Audio settings (F4).
- **Hiders** hear each other's real voice, positioned in the cave, within 25 m. Rock muffles it and distance weakens it the way the game's own sounds do. A **hushed** hider reaches only hiders within 6 m.
- **The hunter** never receives a hider's voice. A hider speaking makes a `hider_chitter` sensory event at their position (heard within 14 m through the usual sound model: direction hint, strength, occlusion). The event carries only *chitter codes*: for every 40 ms, a loudness (0 to 9) and one of four pitch bands. Words cannot be recovered from that (about 130 bits per second). The same chitter plays for every hider, so it says "someone is talking over there", not who or what.
- **A hushed hider** makes no chitter. **False Call** also plays made-up chitter, so the hunter cannot tell a real conversation from a bluff.
- **The hunter can talk.** Their machine turns the speech into a growl (a roar: a low, soft-edged pulse through two moving vocal resonances plus breath and a rolling throat rumble, following the loudness, pitch contour and brightness of the speech, with a gentle limiter and no hard distortion) *before* sending. The original speech is never transmitted. Hiders within 25 m hear the growl at the hunter's position.
- **Dead players** cannot speak and hear nothing of the round. A hunter held back during the hiding period cannot speak.
- Voice uses its own network channel (unreliable, ENet channel 7), so it cannot delay game state.
- **Nothing is recorded.** Audio exists in memory for a few tens of milliseconds. A test checks the voice code never writes audio to disk.
- Not built, as decided: global voice-call mode.

A drawn cue (a mouth with arcs that grow with your loudness, amber for hiders, red for the hunter) shows while you transmit. A crossed-out mouth shows if no microphone could be opened.

## Try the voices without a network

Menu: **Test your microphone and the voices**, or run `TheBlindTribes.exe --voice-lab` (in the editor: run `res://scenes/voice_lab.tscn`). Just talk, or press T for a made-up test voice. Keys 1, 2 and 3 switch between: what another hider hears, what the hunter hears (chitter), and what hiders hear if you were the hunter (growl). Use headphones.

## Privacy limitation (honest version)

All voice packets go through the **host's computer**. The host's game discards a hider's voice instead of playing it to the hunter, and a hunter who is not the host never receives it at all. But if the **host is the hunter**, the hiders' raw voice does pass through the hunter's computer, and a modified game could keep or play it. We have not built encryption for this prototype. For a session with friends, assume the host could in principle listen in; if that matters, have a hider host. Voice is also not encrypted on the wire.

## Technical notes

- Capture: microphone on a muted audio bus with a capture effect, resampled to 12 kHz mono, sent as 8-bit mu-law in 40 ms packets (about 12 KB/s per talker, only while talking). The microphone is opened the first time you hold V, not at game start.
- Hider voice: speaker to host, host to hiders in range. Chitter: the host collects the speaker's codes and publishes a chitter event about every 0.32 s while they talk.
- Code: `autoload/voice_chat.gd` (capture, routing, playback), `scripts/voice_dsp.gd` (codes, chitter, growl, mu-law), `scripts/voice_hud.gd`, `scenes/voice_lab.*`.
- Tests: `voice_dsp_test`, `voice_lab_test`, `voice_route_test`, `run_net_voice_test.ps1` (two real peers).
- Needs the Windows microphone permission for desktop apps to be on (Settings, Privacy, Microphone).

## What still needs people (automated tests cannot judge these)

1. Does the chitter sound like a creature, is it unsettling and readable as "someone is talking there", and is it clearly different from the false call's origin? (voice lab, mode 2)
2. Does the hunter's growl still work for calling and taunting, and is it unintelligible enough? (voice lab, mode 3)
3. Is 25 m a good range, and 14 m for the chitter? Is the hush whisper (6 m) useful?
4. Does real speech through a real microphone get detected well: noisy rooms, quiet voices, different microphones, pitch detection on real voices.
5. Latency and quality over the internet (playit.gg adds delay).
6. Echo and feedback without headphones.
7. Whether players keep Discord on and talk there instead (that defeats the mechanic; the playtest instructions say to switch it off).

## Troubleshooting (added after the first test)

* With push to talk, pressing the key shows the reason on screen when voice is not possible (solo, nobody connected, caught, hunter held).
* If the microphone delivers digital silence (muted, unplugged, blocked by Windows privacy settings) the game tells you and tries
  every other microphone in turn, then remembers the one that works (user://audio.cfg). Pick one by hand in Audio settings (F4) or
  with M in the voice lab, where a level bar shows the microphone itself.
* An automatic gain lifts quiet microphones (up to 24 times) so speech reaches a normal level; the loudness the hunter's chitter
  reflects is measured after that.
* Voice is asymmetric by design: with two players (one hunter, one hider) nobody hears the other's words.

## Dev audio test room (test the voices with yourself)

A round with no hunter, no AI predator and no timer where everybody is a hider, so two copies of the game on one PC can hear each other.

* From the project: `./tools/audio_room.ps1` opens two windows side by side, joined to each other and started. From a tester build:
  `./tools/audio_room.ps1 -Exe path\to\TheBlindTribes.exe`.
* Or by hand: start a copy, press **Audio test room (dev ...)** in the menu, start a second copy, **Join a game** with `127.0.0.1`,
  ready up in both, start.
* Use headphones. Open mic: only the window you are in transmits (two copies share one microphone); the other window is the listener:
  click it to move that player away and test the 25 m range, rock occlusion, Hush and False Call.
* **F8** processes your voice as the hunter's growl, so the other copy hears what hiders would hear of a hunter that talks.
* Chittering (what a hunter would perceive of the speaker) is also heard by the listener in this room, so you can judge both at once.
* Nobody can be caught and the nest does not count; close a window to leave.

## Sound design change (third test)

* **Noise gate on the microphone.** Keyboard and mouse clicks, fans and breathing used to be sent as voice. The mic now goes through a
  gate that only opens for voiced sound (a clear pitch above the noise floor, 3 of 4 frames), looks ahead 60 ms so word starts are not
  cut, stays open 240 ms so a sentence is not chopped, ramps in 5 ms, and a 100 Hz high-pass removes desk thumps first. The
  automatic gain now works after the gate. Tested with synthetic speech plus a fan and 5 ms keyboard-click bursts: the clicks drop
  from about 0.07 to 0.015 RMS (the noise floor) when nobody is talking. A click inside a sentence or within 240 ms of speech still
  passes, and a whisper with no pitch is dropped. If testers lose quiet words, lower the pitch threshold in `NoiseGate`.
* **Chitter is sonar clicks.** No tone any more: 4.5 ms soft clicks (a damped 1.5 to 2.9 kHz ring with a touch of air in the first
  instants), peak about 0.09 (the squeaks were about 0.19). Louder speech gives a faster train of clicks, the pitch band only
  changes how dull or bright the click is.
* **Growl is a beast, not a processed voice.** Only the loudness and rhythm of the speech survive now; the pitch contour and vowel
  colour, which are what make the previous version sound like a voice, are thrown away. A sub-bass rumble (46 to 78 Hz, wandering
  on its own) plus noise through two slow low resonances and a rolling 17 Hz throat growl. Gentle limiter, no distortion box. It
  can no longer be used to sing, but calling, taunting and laughing rhythm still comes through. Whether it feels like a monster and
  not a voice is for ears.

**Growl, mids (fourth test):** it was too muffled (energy mostly under 200 Hz). The sub-bass is now much quieter against three noise
resonances at about 300, 800 and 1700 Hz, with a low-pass at roughly 1.7 kHz to keep out hiss. About 58% of the energy is now
between 500 Hz and 2 kHz (centroid about 1.1 kHz; before: 12% under 200 Hz and mostly low), at about the same overall loudness as before.

## The hunter's voice is a real growl (fifth test)

The synthetic growls all sounded wrong, so the hunter's voice is now a **channel vocoder on a real animal growl**:
`assets/audio/voice/growl_carrier.wav` is cut and looped from the CC0 "Monster snarls" by Darsycho (OpenGameArt; credit in
`assets/audio/voice/CREDITS.txt`), partly spectrally flattened and split into 9 frequency bands. The hunter's speech only sets how loud
each band of the growl is, 12 ms at a time, so the rhythm, stress and coarse shape of the words survive and **the speech is barely
understandable behind the growl**, while the sound itself (pitch, texture) is the animal's. The knob is `Creature.BANDS` in
`scripts/voice_dsp.gd`: 5 is an unintelligible rumble, 9 is "barely", 12 is nearly clear. Cost: about 2 ms of CPU per 20 ms of voice.
The speech waveform and pitch are not transmitted: the hunter's machine does this before sending, as before.

**Growl lower and throatier (sixth test):** the carrier now plays at 0.6 speed (was 0.9), about 9 semitones lower, so the animal sounds
bigger and the grit moves down (spectral centroid about 670 Hz to about 420 Hz), and the band tilt now favours the low mids instead of
the highs. Knobs: `Creature.RATE_SCALE` (lower = deeper and slower) and the tilt in `Creature.process`.

## Voice in space (seventh test)

Voice is now clearly directional and fades with distance and rock. The volume follows the cave's own sound model: about -12 dB at half the
range (25 m, 6 m when hushed), -28 dB at 80 % of it, silent at the edge, so a speaker 3 m away is about 7 dB louder than one 10 m away.
Rock in the way takes a further 8 dB and the "Occluded" muffling bus, and the sound is placed where it arrives from (the opening it comes
round) instead of through the wall. Panning is strengthened (1.8) so you can point at the speaker. Under water the mic is simply cut (no text).
Test: `tests/voice_space_test` (louder near than far, comes from the speaker's side, turning round swaps left and right, silent beyond range).
