# Notes for the lead (from hands-on play, 2026-12-04)

Not implemented; design questions raised by the first hands-on test.

## 1. Predator character: ambusher, not a loud pursuer

The current predator announces itself (heavy steps audible at 10 m air / 25 m ground, growl on Hunt, plant telegraph) and reads as a noisy chaser. For a stealth game the player asked for something closer to an **ambush predator**: quiet, patient, hard to place, and lethal when it commits.

Possible direction: very low footstep radius while patrolling, a tell that is subtle (a change in ambient silence, a faint breath at close range), and the telegraph before a lunge as the one clear warning.

## 2. Loud, heavy creatures belong to a different faction

Something that loud and heavy fits a **humanoid, structure- or stronghold-dwelling** creature: territory-bound, announced by noise, avoidable by routing. Suggest keeping that as a separate enemy type from the stealth predator.

## 3. Already changed in code after the same test (provisional, please confirm)

- The sonar **click is now tribe-only**: neither predator nor prey react to it. Only the louder **call** alerts creatures.
- Predator sensitivity lowered: k_air 1.0 to 0.8, k_ground 1.2 to 0.9; investigate threshold s 0.2 to 0.35, retarget 0.3 to 0.45, hunt-now 0.66 to 0.85; Hunt suspicion threshold 3 to 4; suspicion decay delay 10 s to 6 s; lose track 6 s to 4 s.
- This contradicts Spec E (click +1 suspicion) and C2 (three clicks reach Hunt). The numbers are provisional until a human playtest.

## 4. Decisions received on report no. 2 (applied; see README)

Predator is a quiet ambusher; click does not alert creatures (2.5 s recovery as the cost); sensitivity stays provisional; wall validation, own-action prediction, chamber-refuge give-up rule and carcass pulling are implemented. Open: human validation, Windows build, external playtests.
