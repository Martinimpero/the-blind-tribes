# Round telemetry

One JSON line per finished round, written on the **host's** machine only, to:

`%APPDATA%\Godot\app_userdata\The Blind Tribes\telemetry\rounds.jsonl`

It never leaves the machine by itself. After a session, the host can send the file. Delete it any time.

## What a line holds

- `round`, `seed`, `theme` (map), `players`, `hunter_slot`, `hunter_ai`, `hide_s`, `hunt_s`, `time` (when it was played)
- `result` ("hunter" or "hiders"), `hunt_duration_s`, `caught`, `total`
- `first_detection_s` and `first_catch_s`, seconds after the hunt began
- `hiders`: for each, `first_revealed_s`, `first_revealed_by` (the sound type, such as `screech`, `step`, `dig`, `chitter`, or `sonar_glimpse` when the hunter's pulse bounced off it, or `strike` when it was caught before being detected, or `never`) and `caught_s`
- `abilities`: how many times each role used each ability (`screech`, `decoy`, `burst`, `hush`, `stomp`, `roar`, `listen`, `trail`, `charge`, plus `loud_sonar` and `quiet_sonar`)
- `outcomes`: `strike_hit`, `strike_miss`, `strike_caught`, `hit_taken`, `hit_caught`, `close_call_escape`, `decoy_followed`

"Revealed" means the first sound of that hider that the hunter could have heard (by the game's own sound rules), or the first sonar bounce. It is a measure of detection opportunity, not proof that the hunter understood it.

## What it never holds

Voice, anything anybody said, names, addresses. Only numbers and the names above. A test checks the record contains nothing about voice.

## Using it

Questions it can answer once there are a few dozen rounds: which abilities nobody uses (candidates to cut or merge), what usually gives hiders away (and whether chitter does), how long rounds last, whether hunters win too easily or rarely, and how often strikes miss.
