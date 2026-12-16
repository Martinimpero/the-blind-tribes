extends Resource
## Every (T) value from the Prototype Implementation Specification, in one place.
## Edit resources/tuning.tres in the inspector - no code changes needed.

static var _cached: Resource = null

static func get_default() -> Resource:
	if _cached == null:
		_cached = load("res://resources/tuning.tres")
	return _cached

@export_group("Propagation (Spec C)")
@export var band_mid: float = 0.33
@export var band_close: float = 0.66
@export var occluded_path_mult: float = 1.3
@export var occluded_lowpass_hz: float = 1500.0
@export var mult_stone: float = 1.0
@export var mult_earth: float = 1.5
@export var mult_soil: float = 2.5
@export var tremor_blur_deg: float = 45.0
@export var path_cache_s: float = 0.5
@export var k_air_player: float = 1.0

@export_group("Tremor sensitivity (Spec D)")
@export var k_ground_still: float = 1.5
@export var k_ground_crawl: float = 1.2
@export var k_ground_creep: float = 1.0
@export var k_ground_walk: float = 0.6
@export var k_ground_run: float = 0.2
@export var k_ground_downed: float = 1.0
@export var stillness_delay: float = 1.5

## PROVISIONAL: reveal radii, contour and ghost durations and wave speed below were raised
## above the spec after solo hand-testing. Compare against the spec values (click 6 m / 3 s,
## call 15 m / 4 s, ghost 25% for 5 s, wave 30 m/s) with fresh players before accepting.
@export_group("Pulses (Spec E)")
@export var click_reveal_radius: float = 13.0
@export var click_recovery: float = 8.0     # the quiet sonar (key 1): a medium cooldown
@export var click_fade: float = 10.0
@export var call_reveal_radius: float = 34.0
@export var call_recovery: float = 6.0
@export var call_fade: float = 14.0
@export var reveal_wave_speed: float = 20.0
@export var suspicion_click: float = 1.0
@export var suspicion_call: float = 2.0
@export var suspicion_run: float = 0.5
@export var suspicion_decay_delay: float = 6.0   # PROVISIONAL (was 10)
@export var suspicion_decay_period: float = 10.0  # then -1 per this many seconds
@export var suspicion_run_gap: float = 2.0
@export var suspicion_hunt_threshold: float = 4.0  # PROVISIONAL (was 3): too twitchy in hands-on play
@export var tribe_call_cooldown: float = 3.0

@export_group("Feedback (Spec F)")
@export var nearfield_radius: float = 1.5
@export var nearfield_opacity: float = 0.15
@export var silhouette_blur: float = 0.15
@export var ghost_opacity: float = 0.5
@export var ghost_fade: float = 14.0
@export var contact_range: float = 1.0
@export var close_see_range: float = 6.0        # another player this close, in line of sight and making noise, is seen (any role)
@export var close_see_hold: float = 0.9         # how long the model stays after the last sound it made
@export var ripple_life: float = 0.6
@export var indicator_life: float = 1.0
@export var indicator_min_s: float = 0.3
@export var ripple_thick_s: float = 0.5
@export var teammate_marker_life: float = 2.0
## Screen-space edge detector sensitivity (relative Laplacian of depth). Tune by eye.
@export var edge_threshold: float = 0.03

@export_group("Movement (Spec G)")
@export var speed_creep: float = 1.0
@export var speed_walk: float = 2.5
@export var speed_run: float = 5.0
@export var speed_crawl: float = 1.2
@export var carry_walk_speed: float = 1.5
@export var carry_run_speed: float = 3.0
@export var injured_speed_mult: float = 0.75
@export var injured_radius_mult: float = 1.5
@export var accel: float = 12.0
@export var capsule_radius: float = 0.3
@export var capsule_height: float = 0.7
## A capsule cannot be shorter than twice its radius, so crawling also shrinks the radius.
@export var crawl_capsule_radius: float = 0.2
@export var crawl_capsule_height: float = 0.4
@export var eye_height_stand: float = 0.5
@export var eye_height_crawl: float = 0.3
@export var max_slope_deg: float = 40.0
@export var standup_clearance: float = 0.7
@export var mouse_sensitivity: float = 0.0025
@export var pounce_distance: float = 3.0
@export var pounce_time: float = 0.4
@export var pounce_hit_radius: float = 0.8
## Full cone angle (half-angle = this / 2).
@export var pounce_cone_deg: float = 45.0
@export var pounce_cooldown: float = 2.0
@export var dodge_distance: float = 2.0
@export var dodge_time: float = 0.25
@export var dodge_cooldown: float = 1.5
@export var interact_range: float = 1.2
@export var push_speed: float = 0.6
@export var push_range: float = 1.0

@export_group("Prey (Spec H)")
@export var prey_k_air: float = 0.7
@export var prey_k_ground: float = 1.3
@export var prey_bolt_speed: float = 6.0
@export var prey_walk_speed: float = 1.0
@export var prey_alert_time: float = 4.0
@export var prey_bolt_time: float = 3.0
@export var prey_hide_time: float = 25.0
@export var prey_panic_time: float = 2.5

@export_group("Predator (Spec I)")
@export var predator_k_air: float = 0.8      # PROVISIONAL (was 1.0)
@export var predator_k_ground: float = 0.9   # PROVISIONAL (was 1.2)
@export var predator_speed_patrol: float = 2.0
@export var predator_speed_investigate: float = 3.0
@export var predator_speed_hunt: float = 5.5
@export var predator_telegraph: float = 0.8
@export var predator_lunge_cooldown: float = 2.5
@export var predator_lose_track: float = 4.0  # PROVISIONAL (was 6)
@export var predator_sniff_time: float = 4.0
@export var predator_search_time: float = 20.0
@export var predator_search_radius: float = 10.0
## The predator's body, the single source of truth for where it fits (terrain navigation, big class).
## Height 1.5 m = 3 samples of head room; width 1.0 m = one sample of clear space either side of its
## spine at torso height. PROVISIONAL until there is a real predator model.
@export var predator_body_height: float = 1.5
@export var predator_body_width: float = 1.0
@export var predator_attack_range: float = 1.5
@export var predator_attack_cone_deg: float = 60.0
@export var predator_hit_pause: float = 3.0
@export var predator_target_jitter: float = 4.0
## Event strengths that move the predator between states (Spec I).
@export var predator_s_patrol: float = 0.35   # PROVISIONAL (was 0.2)
@export var predator_s_retarget: float = 0.45 # PROVISIONAL (was 0.3)
@export var predator_s_hunt_now: float = 0.85 # PROVISIONAL (was 0.66)
@export var predator_s_hunt_update: float = 0.1
## C4: distress from downed players counts only if no standing-player event was heard this long.
@export var predator_standing_memory: float = 6.0
## The start chamber is a refuge: after this long stuck at its mouth the predator gives up, and
## ignores noise coming from inside the chamber for the next while.
@export var predator_chamber_giveup: float = 8.0
@export var predator_chamber_ignore: float = 25.0

@export_group("Health (Spec K)")
@export var max_hits: int = 2
@export var bleed_out_s: float = 60.0
@export var revive_s: float = 4.0
@export var heal_rest_s: float = 10.0
@export var session_goal_food: int = 2
@export_group("Crickets (M9.2, PROVISIONAL)")
@export var cricket_count: int = 6               # ambient crickets in the cave
@export var cricket_chirp_min_s: float = 2.5
@export var cricket_chirp_max_s: float = 5.5
@export var cricket_hop_min_s: float = 12.0
@export var cricket_hop_max_s: float = 25.0
@export var cricket_hop_range: float = 9.0       # m: it only hops to spots this near
@export var cricket_hear_range: float = 18.0     # m: farther events are ignored without the full propagation test (speed)
@export var cricket_speed: float = 0.8           # m/s
@export var cricket_silence_s: float = 8.0       # quiet after a loud tribe sound within mid range
@export var cricket_silence_predator_s: float = 15.0   # quiet for longer when the predator is near
@export_group("Explored-area memory (M6, PROVISIONAL)")
@export var memory_opacity: float = 0.5         # brightness of a just-seen remembered outline (a click is 1.0)
@export var memory_floor: float = 0.2           # what a remembered outline fades down to, and stays at
@export var memory_fade_s: float = 150.0         # seconds for the fade from full to the floor
@export_group("Throwable stones (M9, PROVISIONAL)")
@export var stone_pouch: int = 3                 # stones carried at the start, and the most you can hold
@export var stone_regain_s: float = 25.0        # seconds to find another stone while the pouch is not full
@export var stone_cooldown: float = 0.8         # s between throws
@export var stone_speed: float = 13.0           # m/s at release
@export var stone_lure_s: float = 0.15          # the predator walks to a stone landing it hears at least this strongly (it has no suspicion gain)
@export var stone_second_clack: float = 0.5     # the bounce after the first landing: radius multiplier
@export_group("Burrower (M9, PROVISIONAL)")
@export var burrower_count: int = 1
@export var burrower_speed_earth: float = 0.9    # m/s through earth and sediment
@export var burrower_speed_rock: float = 0.5     # soft rock
@export var burrower_speed_air: float = 1.6      # through an open cave it just walks
@export var burrower_radius: float = 1.0         # tunnel radius (m): too small for nothing, big enough for the predator to follow
@export var burrower_carve_step: float = 0.8     # dig an edit every this many metres
@export var burrower_k_ground: float = 1.0       # how far it feels a tremor, times the sound's ground radius
@export var burrower_s_hear: float = 0.2         # weakest tremor strength it reacts to
@export var burrower_lose_s: float = 15.0        # no new tremor for this long: dormant again
@export var burrower_stuck_s: float = 3.0        # blocked by hard rock for this long: dormant
@export var burrower_sound_interval: float = 0.9
@export var burrower_telegraph: float = 1.0
@export var burrower_hit_range: float = 2.0
@export var burrower_hit_pause: float = 8.0
@export var burrower_min_start_dist: float = 16.0   # spawns at least this far from the start chamber
@export_group("Water (M9.3, PROVISIONAL)")
@export var pool_count: int = 3                  # grotto pools per cave (side chambers off ordinary rooms)
@export var pool_depth: float = 1.3              # m below the floor at the centre of a pool's basin (a hider, 0.7 m tall with eyes at 0.5, is completely hidden in the middle)
@export var pool_surface: float = -0.15          # world y of the water surface (the floor is 0)
@export var wade_depth: float = 0.05             # m of water over the feet before it counts
@export var swim_depth: float = 0.55             # m: deeper than this is deep water (no sprint, no jump)
@export var wade_speed_mult: float = 0.8
@export var swim_speed_mult: float = 0.55
@export var predator_wade_mult: float = 0.7      # creatures wade too: the predator slows in a pool, prey more so
@export var prey_wade_mult: float = 0.6
@export var pool_nav_weight: float = 4.0         # path-finding cost of a pool node: creatures walk round a pool when a dry route is not much longer
@export_group("Prey respawn (M9.1, PROVISIONAL)")
@export var prey_target: int = 3                 # the population the cave is brought back to
@export var prey_respawn_s: float = 90.0         # one new prey this long after the population dropped (and after each new one)
@export var prey_respawn_min_dist: float = 12.0  # never appears closer than this to any player

@export_group("Event radii (Spec B): Vector2(air, ground) in metres")
@export var radii: Dictionary = {
	"player_creep": Vector2(2, 3),
	"player_walk": Vector2(6, 8),
	"player_run": Vector2(14, 18),
	"player_crawl": Vector2(2.5, 2.5),
	"carry_drag": Vector2(8, 10),
	"push_drag": Vector2(4, 5),
	"player_breath": Vector2(1.5, 0),
	"click": Vector2(0, 0),       # the short click is silent: nobody else hears it
	"call": Vector2(48, 0),
	"tribe_here": Vector2(20, 0),
	"tribe_danger": Vector2(30, 0),
	"distress": Vector2(20, 0),
	"revive": Vector2(8, 0),
	# Digging (M4.4, PROVISIONAL), Vector2(air m, ground m). Earth: muffled, but packed soil carries tremor.
	# Sediment: loose and granular, quiet in both. Soft rock: sharp claw impacts, carries furthest.
	# Failed strike on hard rock: a loud ring in the air, tremor between earth and rock.
	"player_dig_earth": Vector2(5, 10),
	"player_dig_sediment": Vector2(6, 8),
	"player_dig_rock": Vector2(12, 22),
	"player_dig_fail": Vector2(11, 16),
	# Clinging and moving on a wall or ceiling (M8.4, PROVISIONAL): claws on stone, quieter in the air than a walk, strong in the rock.
	"player_cling": Vector2(4, 9),
	"hunter_cling": Vector2(7, 14),
	# Gliding (M8.5, PROVISIONAL): wind rushing past, carried by the air only, no tremor.
	"player_glide": Vector2(5, 0),
	"hunter_glide": Vector2(8, 0),
	"pounce": Vector2(10, 12),
	"dodge": Vector2(6, 10),
	"melee": Vector2(5, 6),
	"tongue_launch": Vector2(16, 6),
	"tongue_hit": Vector2(18, 10),
	"tongue_pull": Vector2(12, 12),
	"prey_feed": Vector2(8, 2),
	"prey_step": Vector2(3, 6),
	"prey_scrabble": Vector2(12, 15),
	"prey_chirp": Vector2(6, 0),
	"prey_breath": Vector2(2, 0),
	"prey_hide_breath": Vector2(1.5, 0),
	# Quiet ambusher (lead decision, report 2 review): subtle but present. Was walk/run 10/25,
	# breath 6, sniff 8. The telegraph below is the one clear tell.
	"predator_walk": Vector2(4, 10),
	"predator_run": Vector2(7, 16),
	"predator_breath": Vector2(2.5, 0),
	"predator_sniff": Vector2(3.5, 0),
	"predator_growl": Vector2(15, 0),
	"predator_plant": Vector2(6, 10),
	"hider_screech": Vector2(55, 0),         # PROVISIONAL: far louder than a call (40 m), air only
	"hunter_stomp": Vector2(28, 50),
	"hunter_roar": Vector2(30, 0),           # PROVISIONAL: short-range intimidation, heard but not located exactly
	"decoy_call": Vector2(22, 0),            # a hider's call at the distance of a real "here" call
	"hider_burst": Vector2(14, 30),          # PROVISIONAL: the emergency burrow: much louder than a normal bite
	"player_slip": Vector2(11, 20),          # PROVISIONAL: quieter than the landing that follows
	"player_land": Vector2(14, 26),
	"hider_chitter": Vector2(14, 0),         # PROVISIONAL: a hider talking: audible to the hunter within 14 m (a screech is 55)
	"hunter_land": Vector2(22, 36),         # PROVISIONAL: the ground carries it further than the air
	"ambient_drip": Vector2(5, 0),
	"ambient_stream": Vector2(8, 0),
	"ambient_cricket": Vector2(16, 0),
	"ambient_lap": Vector2(9, 0),
	"ambient_creak": Vector2(16, 0),
	"prey_wade": Vector2(5, 1),
	"predator_wade": Vector2(13, 3),
	"player_wade_creep": Vector2(3, 1),
	"player_wade_walk": Vector2(9, 2),
	"player_wade_run": Vector2(18, 4),
	"player_splash": Vector2(20, 5),
	"tunnel_crack": Vector2(26, 6),       # the warning: audible from some way off
	"tunnel_collapse": Vector2(32, 12),
	"stone_impact": Vector2(22, 5),      # a sharp clack on rock: carries far in the air, little tremor
	"stone_splash": Vector2(14, 0),      # a plop in water: shorter, no tremor
	"burrower_dig": Vector2(10, 30),     # a grind in the rock: muffled in the air, a strong tremor (the warning)
	"burrower_surge": Vector2(18, 34),   # the crack of surging up
}

@export_group("Event repeat intervals (s)")
@export var intervals: Dictionary = {
	"player_creep": 0.8,
	"player_walk": 0.5,
	"player_run": 0.3,
	"player_crawl": 0.6,
	"player_cling": 0.55,
	"hunter_cling": 0.75,
	"player_wade_creep": 0.8,
	"player_wade_walk": 0.55,
	"player_wade_run": 0.32,
	"player_splash": 1.0,
	"ambient_lap": 3.5,
	"ambient_creak": 24.0,
	"prey_wade": 0.25,
	"predator_wade": 0.7,
	"player_glide": 0.5,
	"hunter_glide": 0.6,
	"carry_drag": 0.5,
	"push_drag": 0.5,
	"player_breath": 0.5,
	"distress": 1.0,
	"revive": 0.5,
	"prey_feed": 0.5,
	"prey_step": 0.25,
	"prey_scrabble": 0.2,
	"prey_breath": 0.5,
	"predator_walk": 0.7,
	"predator_run": 0.4,
	"predator_breath": 0.5,
	"ambient_drip": 1.7,
	"ambient_stream": 0.5,
}
