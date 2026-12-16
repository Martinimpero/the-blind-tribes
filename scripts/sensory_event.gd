extends RefCounted
## One sensory event (Spec B). Created on the host, broadcast to peers as a Dictionary.

enum Type { STEP, CARRY_DRAG, BREATH, FEED, SCRABBLE, CLICK, CALL, TRIBE_CALL, POUNCE, DODGE, SNIFF, PLANT, GROWL, DISTRESS, REVIVE, AMBIENT, DIG, CLING, GLIDE, STONE, BURROW, SCREECH, STOMP, LAND, SLIP, CHITTER, TONGUE }
enum Faction { TRIBE, PREY, PREDATOR, WORLD }
enum Signature { TRIBE_RHYTHM, SMALL_QUICK, LARGE_HEAVY, WATER, DRIP, CRICKET }
enum Size { S, M, L }

## preset name -> [type, faction, signature, size_class, variant]. Radii live in Tuning.radii.
const PRESETS := {
	"player_creep": [Type.STEP, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"player_walk": [Type.STEP, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"player_run": [Type.STEP, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"player_crawl": [Type.STEP, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"carry_drag": [Type.CARRY_DRAG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"push_drag": [Type.CARRY_DRAG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"player_breath": [Type.BREATH, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"click": [Type.CLICK, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"call": [Type.CALL, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"tribe_here": [Type.TRIBE_CALL, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"tribe_danger": [Type.TRIBE_CALL, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 1],
	"distress": [Type.DISTRESS, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"revive": [Type.REVIVE, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"pounce": [Type.POUNCE, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"melee": [Type.POUNCE, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 1],
	"dodge": [Type.DODGE, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	# Digging, one signature per material (variant): 0 earth, 1 sediment, 2 soft rock, 3 failed strike on hard rock.
	"player_dig_earth": [Type.DIG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	"player_dig_sediment": [Type.DIG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 1],
	"player_dig_rock": [Type.DIG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 2],
	"player_dig_fail": [Type.DIG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 3],
	# Clinging to rock and moving along it (M8.4): claws scraping stone, one signature, quieter than walking
	# in the air but with a strong tremor in the rock.
	"player_cling": [Type.CLING, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	# Gliding (M8.5): air rushing past, only heard in the air.
	"player_glide": [Type.GLIDE, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	# the hunter is big and heavy: its claws and its glide are deeper and louder than a hider's
	"hunter_cling": [Type.CLING, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"hunter_glide": [Type.GLIDE, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"prey_feed": [Type.FEED, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"prey_step": [Type.STEP, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"prey_scrabble": [Type.SCRABBLE, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"prey_chirp": [Type.DISTRESS, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"prey_breath": [Type.BREATH, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"prey_hide_breath": [Type.BREATH, Faction.PREY, Signature.SMALL_QUICK, Size.S, 0],
	"predator_walk": [Type.STEP, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"predator_run": [Type.STEP, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"prey_wade": [Type.STEP, Faction.PREY, Signature.WATER, Size.S, 0],
	"predator_wade": [Type.STEP, Faction.PREDATOR, Signature.WATER, Size.L, 0],
	"predator_breath": [Type.BREATH, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"predator_sniff": [Type.SNIFF, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"predator_growl": [Type.GROWL, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"predator_plant": [Type.PLANT, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"ambient_drip": [Type.AMBIENT, Faction.WORLD, Signature.DRIP, Size.S, 0],
	"ambient_stream": [Type.AMBIENT, Faction.WORLD, Signature.WATER, Size.M, 0],
	"ambient_cricket": [Type.AMBIENT, Faction.WORLD, Signature.CRICKET, Size.S, 0],
	"ambient_creak": [Type.AMBIENT, Faction.WORLD, Signature.DRIP, Size.S, 2],               # old masonry settling
	"ambient_lap": [Type.AMBIENT, Faction.WORLD, Signature.WATER, Size.S, 2],
	"player_wade_creep": [Type.STEP, Faction.TRIBE, Signature.WATER, Size.M, 0],
	"player_wade_walk": [Type.STEP, Faction.TRIBE, Signature.WATER, Size.M, 0],
	"player_wade_run": [Type.STEP, Faction.TRIBE, Signature.WATER, Size.M, 0],
	"player_splash": [Type.STEP, Faction.TRIBE, Signature.WATER, Size.L, 1],
	# A thrown stone landing (M9): belongs to nobody (WORLD), so it is no tribe member to the other player, and only the predator reacts.
	"tunnel_crack": [Type.AMBIENT, Faction.WORLD, Signature.DRIP, Size.M, 2],              # the roof of a dug tunnel creaks: a collapse is coming
	"tunnel_collapse": [Type.STONE, Faction.WORLD, Signature.SMALL_QUICK, Size.M, 0],      # rubble falls
	"stone_impact": [Type.STONE, Faction.WORLD, Signature.SMALL_QUICK, Size.S, 0],
	"stone_splash": [Type.STONE, Faction.WORLD, Signature.WATER, Size.S, 1],
	# The burrower (M9): a grind inside the rock (variant 0) and the crack of surging up at someone (variant 1).
	# Countermeasures (Gameplay Expansion): the hider's screech (very loud in the air, a high shriek) and the hunter's stomp (a blow into the ground).
	"hider_screech": [Type.SCREECH, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],
	# The hunter's tongue: a wet crack when it is fired (variant 0), a slap when it sticks (1), a stretching creak while it reels (2).
	"tongue_launch": [Type.TONGUE, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.M, 0],
	"tongue_hit": [Type.TONGUE, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.M, 1],
	"tongue_pull": [Type.TONGUE, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.M, 2],
	"hunter_stomp": [Type.STOMP, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"hunter_roar": [Type.GROWL, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 1],
	"decoy_call": [Type.TRIBE_CALL, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 2],     # a false signal: a call that sounds hollow (variant 2)
	"hider_burst": [Type.DIG, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 4],            # the emergency burrow starting: a loud tearing dig
	"player_slip": [Type.SLIP, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],           # losing grip on a wall or ceiling: claws scrabbling on stone
	"player_land": [Type.LAND, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.M, 0],           # a hard landing (a drop from a wall or ceiling)
	# Hider voice chat: what the hunter perceives of a hider talking. The words never leave the hider: `mode` carries chitter codes (voice_dsp.gd).
	"hider_chitter": [Type.CHITTER, Faction.TRIBE, Signature.TRIBE_RHYTHM, Size.S, 0],
	"hunter_land": [Type.LAND, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"burrower_dig": [Type.BURROW, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 0],
	"burrower_surge": [Type.BURROW, Faction.PREDATOR, Signature.LARGE_HEAVY, Size.L, 1],
}

var id: int = 0
var type: int = Type.STEP
var origin: Vector3 = Vector3.ZERO
var source_id: int = 0
var faction: int = Faction.WORLD
var signature: int = Signature.TRIBE_RHYTHM
var size_class: int = Size.M
var variant: int = 0
## Movement mode of a footstep source: creep, walk, run, crawl, carry or push ("" otherwise).
## Listeners read this instead of guessing it from the radius (injury scales radii).
var mode: String = ""
var air_radius: float = 0.0
var ground_radius: float = 0.0
var reveal_radius: float = 0.0
var exact_position: bool = false
## Pulses only: [{id, pos, size, sig}] snapshotted on the host at emission.
var revealed: Array = []
## Pulses only: entity ids that receive the reveal (the pulser and teammates in range).
var reveal_receivers: Array = []
var pulse_fade: float = 0.0
var time: float = 0.0

func is_pulse() -> bool:
	return type == Type.CLICK or type == Type.CALL

func to_dict() -> Dictionary:
	return {
		"id": id, "type": type, "origin": origin, "source_id": source_id,
		"faction": faction, "signature": signature, "size_class": size_class,
		"variant": variant, "mode": mode, "air_radius": air_radius, "ground_radius": ground_radius,
		"reveal_radius": reveal_radius, "exact_position": exact_position,
		"revealed": revealed, "reveal_receivers": reveal_receivers,
		"pulse_fade": pulse_fade, "time": time,
	}

func fill(d: Dictionary) -> void:
	id = d["id"]
	type = d["type"]
	origin = d["origin"]
	source_id = d["source_id"]
	faction = d["faction"]
	signature = d["signature"]
	size_class = d["size_class"]
	variant = d["variant"]
	mode = d["mode"]
	air_radius = d["air_radius"]
	ground_radius = d["ground_radius"]
	reveal_radius = d["reveal_radius"]
	exact_position = d["exact_position"]
	revealed = d["revealed"]
	reveal_receivers = d["reveal_receivers"]
	pulse_fade = d["pulse_fade"]
	time = d["time"]
