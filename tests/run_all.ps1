# Complete regression run: every automated suite, one summary. Run it on the exact commit you will build from.
#   ./tests/run_all.ps1 [-FoodBot]      (-FoodBot adds the old food-run bot session, up to ~7 minutes: archived with the co-op game)
param([switch]$FoodBot)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$results = @()
function Run-Script($name, $script, $argList, $okPattern) {
    $out = & powershell -NoProfile -File (Join-Path $PSScriptRoot $script) @argList 2>&1 | Out-String
    $pass = ($out -match $okPattern) -and ($out -cnotmatch "FAILED|SCRIPT ERROR")
    $script:results += [pscustomobject]@{ Suite = $name; Result = $(if ($pass) { "PASS" } else { "FAIL" }) }
}
function Run-Scene($name, $scene, $donePattern) {
    $out = & $godot --headless --path $root $scene 2>&1 | Out-String
    $pass = ($out -match $donePattern) -and ($out -cnotmatch "FAIL |FAIL:|SCRIPT ERROR")
    $script:results += [pscustomobject]@{ Suite = $name; Result = $(if ($pass) { "PASS" } else { "FAIL" }) }
}
Run-Script "solo suite (85 checks)" "run_tests.ps1" @() "85 passed, 0 failed"
Run-Script "terrain suite (53 checks)" "run_terrain_test.ps1" @() "53 passed, 0 failed"
Run-Script "net test (handcrafted cave)" "run_net_test.ps1" @() "NET TEST PASSED"
Run-Script "net test (terrain)" "run_terrain_net_test.ps1" @() "NET TEST PASSED"
Run-Script "lobby flow" "run_lobby_test.ps1" @() "LOBBY TEST PASSED"
Run-Script "lobby flow, host lost" "run_lobby_test.ps1" @("-Lost") "LOBBY TEST PASSED"
Run-Script "terrain in the game, two peers" "run_terrain_game_test.ps1" @() "TERRAIN GAME TEST PASSED"
Run-Script "two players digging at once" "run_dig_race_test.ps1" @() "DIG RACE TEST PASSED"
Run-Scene "hide-and-seek round (states, capture, timer, nest rule)" "res://tests/round_test.tscn" "ROUNDTEST DONE failed=0"
Run-Scene "the hunter's committed strike (wind-up, tell, dodge, recovery)" "res://tests/strike_test.tscn" "STRIKETEST DONE failed=0"
Run-Scene "starting places for 1 hunter vs 3 hiders (40 caves: spread, walkable, far from the hunter)" "res://tests/spawn_spread_test.tscn" "SPREADTEST DONE failed=0"
Run-Scene "countermeasures: screech and stomp (human)" "res://tests/ability_test.tscn" "ABILITYTEST DONE failed=0"
Run-Scene "countermeasures: the AI hunter (deafened, stomps)" "res://tests/ability_ai_test.tscn" "AIABILITYTEST DONE failed=0"
Run-Scene "join address parsing (menu)" "res://tests/address_test.tscn" "ADDRTEST DONE failed=0"
Run-Scene "random hunter each round (cycle, no repeat, leaver)" "res://tests/hunter_pick_test.tscn" "HUNTPICK DONE failed=0"
Run-Scene "sonar clash shows two players to each other" "res://tests/sonar_clash_test.tscn" "CLASHTEST DONE failed=0"
Run-Scene "sensory map: ring merging, material and water response" "res://tests/ring_merge_test.tscn" "RINGTEST DONE failed=0"
Run-Scene "presentation: remappable controls, video settings, round-start card" "res://tests/presentation_test.tscn" "PRESTEST DONE failed=0"
Run-Scene "rigged creatures: skeleton, 11 animations, state to animation, marker lifetime" "res://tests/rig_test.tscn" "RIGTEST DONE failed=0"
Run-Scene "audio identity: creature recordings, music, stingers, per-map reverb" "res://tests/audio_identity_test.tscn" "AUDIOID DONE failed=0"
Run-Scene "audio mix levels: cues over music and bed" "res://tests/audio_mix_test.tscn" "MIXTEST DONE failed=0"
Run-Scene "tutorial: guided steps, no hunter, no clock" "res://tests/tutorial_test.tscn" "TUTTEST DONE failed=0"
Run-Scene "menu help page, theme, wounded vignette, summary moves" "res://tests/menu_ui_test.tscn" "UITEST DONE failed=0"
Run-Scene "silent click, loud call, map memory, numbered keys" "res://tests/map_memory_test.tscn" "MEMTEST DONE failed=0"
Run-Scene "geology: coherent rock regions and layers" "res://tests/geology_test.tscn" "GEOTEST DONE failed=0"
Run-Scene "room reverb follows how open the space is" "res://tests/space_reverb_test.tscn" "SPACETEST DONE failed=0"
Run-Scene "ruins: undiggable masonry walls, same per seed" "res://tests/ruins_test.tscn" "RUINSTEST DONE failed=0"
Run-Scene "digging balance: narrow hider tunnels, slow hunter claws, pursuit dig" "res://tests/dig_balance_test.tscn" "DIGBAL DONE failed=0"
Run-Scene "stomp collapses dug tunnels (warning, rubble, safety)" "res://tests/collapse_test.tscn" "COLLAPSE DONE failed=0"
Run-Scene "bonus points: decoys and close calls, capped" "res://tests/bonus_score_test.tscn" "BONUSTEST DONE failed=0"
Run-Scene "hush: a still hider is quiet, moving or digging ends it" "res://tests/hush_test.tscn" "HUSHTEST DONE failed=0"
Run-Scene "AI hunter in narrow tunnels: stomp, pursuit dig, exits" "res://tests/ai_tunnel_test.tscn" "AITUNNEL DONE failed=0"
Run-Scene "The Deep: shafts, perches, connectivity" "res://tests/deep_test.tscn" "DEEPTEST DONE failed=0"
Run-Scene "Coach tips: staged introduction" "res://tests/coach_test.tscn" "COACHTEST DONE failed=0"
Run-Scene "Audio design: recordings, voices, theme ambience" "res://tests/audio_design_test.tscn" "AUDIOTEST DONE failed=0"
Run-Scene "Ability bar feedback" "res://tests/bar_feedback_test.tscn" "BARTEST DONE failed=0"
Run-Scene "Hit feedback and pause-menu ability page" "res://tests/hit_feedback_test.tscn" "HITFX DONE failed=0"
Run-Scene "Sonar glimpses: moving creatures seen briefly, still ones not" "res://tests/sonar_glimpse_test.tscn" "GLIMPSE DONE failed=0"
Run-Scene "voice DSP (chitter carries no words, growl, mu-law, no recording)" "res://tests/voice_dsp_test.tscn" "VOICEDSP DONE failed=0"
Run-Scene "voice lab (three voices, headless)" "res://tests/voice_lab_test.tscn" "VOICELAB DONE failed=0"
Run-Scene "voice routing and the chitter event" "res://tests/voice_route_test.tscn" "VOICEROUTE DONE failed=0"
Run-Scene "round telemetry (record, first detection, file, a real round)" "res://tests/telemetry_test.tscn" "TELEMETRY DONE failed=0"
Run-Scene "authored map: The Cathedral (Blender bake, materials, digging, reachability, variants)" "res://tests/cathedral_test.tscn" "CATHEDRAL DONE failed=0"
Run-Scene "loadouts and the hunter's tongue" "res://tests/loadout_tongue_test.tscn" "LOADOUT DONE failed=0"
Run-Scene "voice in space: distance, direction" "res://tests/voice_space_test.tscn" "VOICESPACE DONE failed=0"
Run-Scene "under water: blind, silent, forgets the map" "res://tests/underwater_test.tscn" "UNDERWATER DONE failed=0"
Run-Scene "close-range sight of noisy players" "res://tests/close_sight_test.tscn" "CLOSESIGHT DONE failed=0"
Run-Scene "dev audio test room (everybody a hider, no hunter, no timer)" "res://tests/audio_room_test.tscn" "AUDIOROOM DONE failed=0"
Run-Scene "AI round on the Cathedral" "res://tests/cathedral_round_test.tscn" "CATHROUND DONE failed=0"
Run-Scene "authored maps: Deep, Warren, Flooded Caverns (markers, reachability, pools, variants)" "res://tests/authored_maps_test.tscn" "AUTHMAPS DONE failed=0"
Run-Scene "AI round on The Deep" "res://tests/deep_round_test.tscn" "CATHROUND DONE failed=0"
Run-Scene "AI round on the Warren" "res://tests/warren_round_test.tscn" "CATHROUND DONE failed=0"
Run-Scene "AI round on the Flooded Caverns" "res://tests/flooded_round_test.tscn" "CATHROUND DONE failed=0"
Run-Scene "textured terrain prototype (off by default, lab, repaint)" "res://tests/material_lab_test.tscn" "MATLAB DONE failed=0"
Run-Scene "optional stillness rule (lobby option)" "res://tests/round_still_test.tscn" "STILLTEST DONE failed=0"
Run-Scene "sounds of different sources are distinct" "res://tests/sound_distinct_test.tscn" "SOUNDDISTINCT DONE failed=0"
Run-Scene "digging cannot open the world edge" "res://tests/dig_bounds_test.tscn" "BOUNDSTEST DONE failed=0"
Run-Scene "creatures on dug terrain" "res://tests/terrain_creature_test.tscn" "TCTEST DONE failed=0"
Run-Scene "cave styles, 20 seeds (layout, reachability, refuges)" "res://tests/cave_styles_test.tscn" "STYLETEST DONE failed=0"
Run-Scene "cave styles, markers on open ground" "res://tests/cave_markers_test.tscn" "MARKERTEST DONE failed=0"
Run-Script "clinging seen by the other peer" "run_net_cling_test.ps1" @() "NET CLING TEST PASSED"
Run-Scene "clinging to walls and ceilings" "res://tests/climb_test.tscn" "CLIMBTEST DONE failed=0"
Run-Scene "clinging sounds and sensing" "res://tests/cling_sense_test.tscn" "CLINGSENSE DONE failed=0"
Run-Scene "camera smooth while clinging" "res://tests/cling_camera_test.tscn" "CAMTEST DONE failed=0"
Run-Scene "gliding" "res://tests/glide_test.tscn" "GLIDETEST DONE failed=0"
Run-Script "human hunter vs human hider, two peers" "run_net_round_test.ps1" @() "NET ROUND TEST PASSED"
Run-Script "voice chat between two peers (chitter to the hunter, growl to the hider)" "run_net_voice_test.ps1" @() "NET VOICE TEST PASSED"
Run-Script "one hunter against three hiders, four peers" "run_net_round4_test.ps1" @() "NET ROUND 4 TEST PASSED"
Run-Script "round rotation, guest hunter, scores, two peers" "run_net_round_rotate_test.ps1" @() "NET ROUND ROTATE TEST PASSED"
Run-Script "prey respawn, two peers" "run_net_respawn_test.ps1" @() "NET RESPAWN TEST PASSED"
Run-Scene "prey respawn" "res://tests/prey_respawn_test.tscn" "RESPAWNTEST DONE failed=0"
Run-Script "crickets, two peers" "run_net_cricket_test.ps1" @() "NET CRICKET TEST PASSED"
Run-Scene "crickets" "res://tests/cricket_test.tscn" "CRICKETTEST DONE failed=0"
Run-Scene "jump, cling and glide on Space" "res://tests/jump_test.tscn" "JUMPTEST DONE failed=0"
Run-Scene "sonar sees dug tunnels" "res://tests/sonar_dig_test.tscn" "SONARDIG DONE failed=0"
Run-Scene "demo level" "res://tests/demo_level_test.tscn" "DEMOTEST DONE failed=0"
Run-Scene "real recordings" "res://tests/real_sound_test.tscn" "REALSOUND DONE failed=0"
Run-Scene "water: pools in every cave" "res://tests/water_gen_test.tscn" "WATERGEN DONE failed=0"
Run-Scene "water: wading, no digging" "res://tests/water_test.tscn" "WATERTEST DONE failed=0"
Run-Scene "water: creatures wade" "res://tests/creature_water_test.tscn" "CREATUREWATER DONE failed=0"
Run-Scene "explored-area memory" "res://tests/memory_test.tscn" "MEMTEST DONE failed=0"
Run-Scene "throwable stones" "res://tests/stone_test.tscn" "STONETEST DONE failed=0"
Run-Scene "burrower" "res://tests/burrower_test.tscn" "BURROWER DONE failed=0"
Run-Scene "predator fit" "res://tests/predator_fit_test.tscn" "FITTEST DONE failed=0"
Run-Scene "controls" "res://tests/controls_test.tscn" "CTRLTEST DONE failed=0"
Run-Scene "digging" "res://tests/dig_test.tscn" "DIGTEST DONE failed=0"
Run-Scene "dig sounds and sensing" "res://tests/dig_sense_test.tscn" "SENSETEST DONE failed=0"
if ($FoodBot) {
    # Bot sessions are noisy (94 to 420 s, and a bot can get the tribe killed), so up to 3 sessions are
    # played and the check passes if any one is won. Every outcome is listed.
    $outcomes = @()
    $won = $false
    for ($i = 1; $i -le 3 -and -not $won; $i++) {
        $out = & powershell -NoProfile -File (Join-Path $PSScriptRoot "run_sim.ps1") -Terrain 1 2>&1 | Out-String
        $m = [regex]::Match($out, "SIM RESULT (\w+) after (\d+) s")
        $outcomes += $(if ($m.Success) { "$($m.Groups[1].Value) $($m.Groups[2].Value) s" } else { "no result" })
        $won = $m.Success -and $m.Groups[1].Value -eq "WON"
        if ($out -match "SCRIPT ERROR") { $outcomes += "script error"; break }
    }
    $r = if ($won) { "PASS (" + ($outcomes -join ", ") + ")" } else { "FAIL (" + ($outcomes -join ", ") + ")" }
    $results += [pscustomobject]@{ Suite = "bot session, generated cave seed 1 (best of 3)"; Result = $r }
}
$results | Format-Table -AutoSize | Out-String | Write-Host
$commit = (git -C $root rev-parse --short HEAD)
Write-Host "commit $commit"
if ($results | Where-Object { $_.Result -like "FAIL*" }) { Write-Host "REGRESSION FAILED"; exit 1 }
Write-Host "REGRESSION PASSED"
