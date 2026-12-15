extends Node
## Injury, downed state and rescue (Spec K). Host only; solo play is a host with no client.
##
##   Healthy --hit--> Injured --hit--> Downed --bleed-out--> Dead
##   Injured --10 s resting in the start chamber--> Healthy
##   Downed --rescued (teammate holds interact within 1.2 m for 4 s)--> Injured
##   any hit on a Downed player kills (C4).
##
## The predator's hit is the only damage source. The component keeps the player's plain
## flags (injured, downed, dead, hits) in sync, because movement, sound emission and the
## predator already read them.

const Tuning = preload("res://resources/tuning.gd")
const Propagation = preload("res://scripts/propagation.gd")

enum State { HEALTHY, INJURED, DOWNED, DEAD }

var T := Tuning.get_default() as Tuning
var player: CharacterBody3D

var state: int = State.HEALTHY
var bleed_left: float = 0.0          # seconds until death while Downed
var rest_progress: float = 0.0       # seconds rested in the start chamber while Injured
var revive_progress: float = 0.0     # seconds of an uninterrupted rescue so far

var _t: float = 0.0
var _grace_until: float = -1.0        # round mode: right after a hit the next one does not count (a chance to get away)
const ROUND_GRACE_S := 1.5
const ROUND_HEAL_S := 20.0           # round mode: a wounded hider heals after this long without being hit
var _hold_until: float = -1.0
var _rescuer: Node3D = null
var _distress_acc: float = 1000.0
var _revive_acc: float = 1000.0

func state_name() -> String:
	return State.keys()[state].capitalize()

func reset() -> void:
	state = State.HEALTHY
	bleed_left = 0.0
	rest_progress = 0.0
	revive_progress = 0.0
	_rescuer = null
	player.hits = 0
	player.injured = false
	player.downed = false
	player.dead = false

## Called by the predator. Returns nothing; read `state` afterwards.
func take_hit(_source: Node) -> void:
	if state == State.DEAD:
		return
	if NetSession.is_round():
		if _t < _grace_until:
			return
		_grace_until = _t + ROUND_GRACE_S
	_cancel_own_rescue()  # a hit on the rescuer cancels the rescue
	if state == State.DOWNED:
		_die()
		return
	player.hits += 1
	if NetSession.is_round() and player.role != "hunter":
		Telemetry.outcome("hit_caught" if player.hits >= T.max_hits else "hit_taken")
		SensoryBus.apply_effect_to(player, "hit_caught" if player.hits >= T.max_hits else "hit_taken", 1.5)   # the victim is told too
	rest_progress = 0.0
	if player.hits >= T.max_hits:
		if NetSession.is_round():
			_die()          # round mode: the second hit is the catch
		else:
			_down()
	else:
		_injure()

## Round mode: a hit wounds (slower, louder, a cry); the second hit within 20 s catches. Any hit while downed is final.
## Round mode: one catch is final (the hunter's hit counts as a capture).
func catch_now() -> void:
	if state != State.DEAD:
		player.hits = maxi(player.hits, 1)
		_die()

func _injure() -> void:
	state = State.INJURED
	player.injured = true
	player.release_food()  # food drops on the first hit (A3)
	if NetSession.is_round():
		SensoryBus.emit_preset("distress", player.global_position, player.entity_id)   # a wounded hider cries out: the hit is heard

func _down() -> void:
	state = State.DOWNED
	player.injured = true
	player.downed = true
	player.crawling = false
	player.release_food()
	player.cancel_lunge()
	bleed_left = T.bleed_out_s
	revive_progress = 0.0
	_distress_acc = 1000.0  # first distress call at once

func _die() -> void:
	state = State.DEAD
	player.downed = false
	player.dead = true
	player.release_food()
	_rescuer = null
	revive_progress = 0.0

func _revive() -> void:
	state = State.INJURED
	player.downed = false
	player.injured = true
	player.hits = T.max_hits - 1
	rest_progress = 0.0
	revive_progress = 0.0
	_rescuer = null

## A teammate calls this every physics frame while holding interact within reach.
func rescue_hold(rescuer: Node3D, delta: float) -> void:
	if state != State.DOWNED:
		return
	var d: float = Vector2(rescuer.global_position.x - player.global_position.x,
		rescuer.global_position.z - player.global_position.z).length()
	if d > T.interact_range:
		return
	_rescuer = rescuer
	_hold_until = _t + 0.15
	revive_progress += delta
	if revive_progress >= T.revive_s:
		_revive()

func cancel_rescue() -> void:
	revive_progress = 0.0
	_rescuer = null
	_hold_until = -1.0

func _cancel_own_rescue() -> void:
	var target = player.get("rescuing")
	if target != null and is_instance_valid(target) and target.get("health") != null:
		target.health.cancel_rescue()
	player.rescuing = null

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_t += delta
	match state:
		State.INJURED:
			if _in_start_chamber():
				rest_progress += delta
				if rest_progress >= T.heal_rest_s:
					state = State.HEALTHY
					player.injured = false
					player.hits = 0
					rest_progress = 0.0
			else:
				rest_progress = 0.0
		State.DOWNED:
			bleed_left -= delta
			_distress_acc += delta
			if _distress_acc >= float(T.intervals["distress"]):
				_distress_acc = 0.0
				SensoryBus.emit_preset("distress", player.global_position, player.entity_id)
			if _rescuer != null and _t <= _hold_until:
				_revive_acc += delta
				if _revive_acc >= float(T.intervals["revive"]):
					_revive_acc = 0.0
					SensoryBus.emit_preset("revive", _rescuer.global_position, _rescuer.entity_id)
			elif revive_progress > 0.0:
				cancel_rescue()  # let go and the 4 s starts over; bleed-out keeps running
			if bleed_left <= 0.0:
				_die()

func _in_start_chamber() -> bool:
	return Propagation.cave != null and Propagation.cave.in_start_chamber(player.global_position)
