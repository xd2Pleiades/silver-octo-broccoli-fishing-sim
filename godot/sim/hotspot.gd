class_name Hotspot
extends RefCounted
## Port of fishing_sim/systems/hotspots.py: a temporary school of fish at a world position.
## Static helpers keep the Python function names. No drawing, no input.

const HOTSPOT_SPECIES := ["albacore", "yellowfin", "bigeye", "swordfish", "mixed"]
const MAX_ACTIVE_HOTSPOTS := 4
const MAX_SPECIFIC_MULTIPLIER := 2.5
const MIXED_MULTIPLIER := 1.6
const AUTO_HUNT_MIN_CONFIDENCE := 0.70
const AUTO_HUNT_MIN_STRENGTH := 0.40

var x: float = 0.0
var y: float = 0.0
var species: String = ""
var strength: float = 1.0
var strength_now: float = 1.0
var radius: float = 1800.0
var life: float = 600.0
var age: float = 0.0
var drift_x: float = 0.0
var drift_y: float = 0.0
var phase: float = 0.0
# The lookout records the first confident observer and game-time stamp.
var detected_by: Variant = null
var detected_at: Variant = null


func _init(p_x: float, p_y: float, p_species: String, p_strength: float = 1.0,
		p_radius: float = 1800.0, p_life: float = 600.0,
		p_drift_x: float = 0.0, p_drift_y: float = 0.0, p_phase: float = 0.0) -> void:
	if not HOTSPOT_SPECIES.has(p_species):
		push_error("unsupported hotspot species: %s" % p_species)
	x = p_x
	y = p_y
	species = p_species
	strength = clampf(p_strength, 0.0, 1.0)
	strength_now = strength
	radius = maxf(1.0, p_radius)
	life = maxf(0.01, p_life)
	age = 0.0
	drift_x = p_drift_x
	drift_y = p_drift_y
	phase = p_phase


func pos() -> Vector2:
	return Vector2(x, y)


func drift() -> Vector2:
	return Vector2(drift_x, drift_y)


## Advance lifecycle and drift; return false when the spot has expired.
## If drift would put the school on land/shallow water it stays put and reverses drift.
## is_water is a Callable(x: float, y: float) -> bool supplied by the world; invalid means no check.
func update(dt: float, is_water: Callable = Callable()) -> bool:
	dt = maxf(0.0, dt)
	age += dt
	if age >= life:
		strength_now = 0.0
		return false
	var fade_start: float = life * (2.0 / 3.0)
	if age <= fade_start:
		strength_now = strength
	else:
		var fade_span: float = maxf(1e-9, life - fade_start)
		var remaining: float = maxf(0.0, 1.0 - (age - fade_start) / fade_span)
		strength_now = strength * remaining
	var nx: float = x + drift_x * dt
	var ny: float = y + drift_y * dt
	if not is_water.is_valid() or bool(is_water.call(nx, ny)):
		x = nx
		y = ny
	else:
		drift_x *= -1.0
		drift_y *= -1.0
	return true


## Pick offshore world coordinates, rejecting candidates that is_water refuses.
## Distances are design units multiplied by scale. Returns a Vector2, or null.
static func find_spawn_position(scale: float, is_water: Callable, harbour: Vector2 = Vector2.ZERO,
		min_distance: float = 4000.0, max_distance: float = 9000.0, attempts: int = 8) -> Variant:
	var sc: float = maxf(0.001, scale)
	for _i in range(maxi(0, attempts)):
		var angle: float = randf_range(0.0, TAU)
		var distance: float = randf_range(min_distance, max_distance) * sc
		var p: Vector2 = harbour + Vector2(cos(angle), sin(angle)) * distance
		if bool(is_water.call(p.x, p.y)):
			return p
	return null


## Best live school the crew are confident about. Identity checks: an expired Hotspot
## is never live just because a sailor still holds a reference to it.
static func select_detected_hotspot(sailors: Array, hotspots: Array,
		min_confidence: float = AUTO_HUNT_MIN_CONFIDENCE,
		min_strength: float = AUTO_HUNT_MIN_STRENGTH) -> Variant:
	var live: Dictionary = {}
	for spot in hotspots:
		live[spot.get_instance_id()] = spot
	var best: Variant = null
	var best_score: Variant = null
	for sailor in sailors:
		var spot = _attr(sailor, "gut_spot", null)
		if spot == null or not live.has(spot.get_instance_id()):
			continue
		var confidence: float = clampf(float(_attr(sailor, "gut_confidence", 0.0)), 0.0, 1.0)
		var strength_v: float = clampf(float(spot.strength_now), 0.0, 1.0)
		if confidence <= min_confidence or strength_v <= min_strength:
			continue
		var score: Vector3 = Vector3(confidence * strength_v, confidence, strength_v)
		if best_score == null or _score_greater(score, best_score):
			best = spot
			best_score = score
	return best


## Plot the school with the crew's position estimate: the true school position plus the
## believed-minus-true error (position_error), as the Python does.
static func estimated_hotspot_destination(spot_position: Vector2, position_error: Vector2) -> Vector2:
	return spot_position + position_error


## Strongest local modifier for a species. Matching species peaks at 2.5x, mixed at 1.6x,
## with a smooth quadratic falloff that is exactly 1.0 at or outside the radius. Never stacks.
static func hotspot_multiplier(hotspots: Array, position: Vector2, species_name: String) -> float:
	var best: float = 1.0
	for spot in hotspots:
		if spot.strength_now <= 0.0 or spot.radius <= 0.0:
			continue
		var distance: float = position.distance_to(spot.pos())
		if distance >= spot.radius:
			continue
		var falloff: float = maxf(0.0, 1.0 - pow(distance / spot.radius, 2.0))
		var multiplier: float
		if spot.species == species_name:
			multiplier = 1.0 + (MAX_SPECIFIC_MULTIPLIER - 1.0) * spot.strength_now * falloff
		elif spot.species == "mixed":
			multiplier = 1.0 + (MIXED_MULTIPLIER - 1.0) * spot.strength_now * falloff
		else:
			continue
		best = maxf(best, minf(MAX_SPECIFIC_MULTIPLIER, multiplier))
	return best


static func _score_greater(a: Vector3, b: Vector3) -> bool:
	## Python tuple comparison (a > b) for (score, confidence, strength).
	if a.x != b.x:
		return a.x > b.x
	if a.y != b.y:
		return a.y > b.y
	return a.z > b.z


static func _attr(o, attr_name: String, fallback = null):
	## getattr(o, name, fallback) for Objects; null counts as missing.
	if o == null:
		return fallback
	var v = o.get(attr_name)
	return fallback if v == null else v
