class_name World
extends RefCounted
## Port of World (game.py 2196-2635 and 2756-3155) and the pieces of helm, navigation,
## dead reckoning, collisions, almanac and calendar it uses (static functions below).
## Left out: fishing reports, foam, ripples, the town, drawing (dsp, coast_y), the rescue boat.
## Names follow the Python. Physics order in update() matches game.py.

const ZONES := ["HARBOUR", "COASTAL", "DEEP SEA"]
const MONTH_ABBR := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
const START_DATE := {"year": 1962, "month": 4, "day": 1}
const EPS := 1e-8
const PYTHON_ORDINAL_OF_EPOCH := 719163   # date(1970, 1, 1).toordinal()

var g
var scale: float = Data.WORLD_SCALE
var ship_pos: Vector2 = Vector2(350.0, -120.0) * Data.WORLD_SCALE
var heading: float = 0.0
var speed: float = 0.0
# Navigation belief is separate from physical truth. Physics, collisions and land
# avoidance use ship_pos; the crew work from believed_pos.
var believed_pos: Vector2 = Vector2.ZERO
var believed_heading: float = 0.0
var believed_speed: float = 0.0
var last_fix: float = 0.0
var last_fix_method: String = "DEPARTURE"
var position_error: Vector2 = Vector2.ZERO
var compass_bias: float = 0.0
var log_bias: float = 0.0
var dr_uncertainty: float = 0.0
var throttle: float = 0.0
var manual_helm: bool = false            # arrows operate the physical helm/throttle while a hand is at the station
var max_speed: float = 500.0
var turn_rate: float = 0.35
var prop_direction: int = 1              # +1 ahead, -1 astern
var requested_prop_direction: int = 1
var reversing_elapsed: float = 0.0
var engine_reversing: bool = false
var rudder_angle: float = 0.0           # -1 hard port, +1 hard starboard
var sea_state: float = 0.35
var auto_weather: bool = true
var wave_direction: float = 2.2
var tilt_gain: float = 1.8
var time: float = 0.0
var zone: int = 0
var destination: Variant = null          # world point the helm is steering for
var route_waypoints: Array[Vector2] = []
var route_origin: Variant = null
var route_arrival_hold: bool = false
var last_cross_track_error: float = 0.0
var ocean_quick_target: Variant = null
var cruise: float = 0.9
var hold: bool = false                   # the captain is holding her still
var arrive: float = 450.0
var ap_heading: Variant = null
var seaman_heading: Variant = null       # captain's seamanship: head to the sea and hold it (set by Longline while soaking)
var ap_t: float = 0.0
var berth: Vector2 = Vector2(700.0, -500.0)
var dock_state: Variant = null           # autodock: null / "approach" / "final"
var dock_side: int = 1
var dock_wp: Vector2 = Vector2.ZERO
var dock_hold = null                 # where her anchor and lines hold her while berthing
var dock_result: Variant = null          # arrived / cancelled / failed
var dock_retries: int = 0
var dock_phase_elapsed: float = 0.0
var dock_stall_elapsed: float = 0.0
var dock_best_distance: Variant = null
var brake: bool = false                  # all stop (man overboard)
var rescue_to: Variant = null            # world point of a swimmer the ship should creep towards
var waves: WaveField
var hull_waves = null                    # HullWaveInteraction, created at run time
var hull_strikes: Array = []
var hotspots: Array[Hotspot] = []
var hotspot_cd: float = 0.0
var land: PackedVector2Array = PackedVector2Array()
var land_w: PackedVector2Array = PackedVector2Array()
var coast_w: PackedVector2Array = PackedVector2Array()
var bw_a: Vector2 = Vector2.ZERO
var bw_b: Vector2 = Vector2.ZERO
var _land_collision_polygon: PackedVector2Array = PackedVector2Array()
var _land_collision_bounds: Array = []
var _reef_collision_bounds: Array = []
var _hull_collision_polygon: PackedVector2Array = PackedVector2Array()
var _hull_collision_bounds: Array = []
var _hull_collision_radius: float = 0.0


func _init(p_g) -> void:
	g = p_g
	waves = WaveField.new(scale)
	ship_pos = Vector2(350.0, -120.0) * scale
	believed_pos = ship_pos
	hotspot_cd = randf_range(10.0, 18.0)
	var land_pts := [Vector2(-4000, -4000), Vector2(4000, -4000), Vector2(4000, -900), Vector2(2600, -850),
		Vector2(2100, -700), Vector2(1700, -640), Vector2(1300, -560), Vector2(1000, -500), Vector2(700, -430),
		Vector2(500, -390), Vector2(-100, -380), Vector2(-400, -420), Vector2(-800, -520), Vector2(-1400, -640),
		Vector2(-2200, -760), Vector2(-4000, -900)]
	land = PackedVector2Array(land_pts)
	land_w = PackedVector2Array()
	for p in land:
		land_w.append(p * scale)
	coast_w = land_w.slice(2)
	bw_a = Vector2(1000, -500) * scale
	bw_b = Vector2(1500, -330) * scale
	# Collision geometry is immutable; prepare broad-phase bounds once.
	_land_collision_polygon = land_w
	_land_collision_bounds = bounds_of_points(_land_collision_polygon)
	_reef_collision_bounds = bounds_of_points(PackedVector2Array([bw_a, bw_b]))
	_hull_collision_polygon = PackedVector2Array(g.ship.hull)
	_hull_collision_bounds = bounds_of_points(_hull_collision_polygon)
	_hull_collision_radius = 0.0
	for p in _hull_collision_polygon:
		_hull_collision_radius = maxf(_hull_collision_radius, p.length())


# --- frames of reference
func deck_of(w: Vector2) -> Vector2:
	return (w - ship_pos).rotated(-heading)


func world_of(d: Vector2) -> Vector2:
	return ship_pos + d.rotated(heading)


func speed_through_water() -> float:
	## Hull speed from propulsion/inertia; current and wind drift are applied separately.
	return maxf(0.0, speed)


func dist() -> float:
	return ship_pos.distance_to(Data.HARBOUR) / scale


func exposure() -> float:
	return lerpf(0.12, 1.0, Data.smooth(300.0, 4500.0, dist()))


# --- the water column: warm mixed layer, a thermocline, cold deep water, seabed falling away from the coast
func surface_temp(d: float) -> float:
	return 17.0 + 7.0 * Data.smooth(500.0, 5000.0, d) + 1.0 * sin((hour() - 9.0) / 24.0 * TAU)


func thermocline(d: float) -> float:
	return 40.0 + 90.0 * Data.smooth(500.0, 5500.0, d) + 8.0 * sin(time * 0.006)


func temp_at(depth_m: float, d: float) -> float:
	var th: float = thermocline(d)
	var mixed: float = 1.0 - Data.smooth(th - 30.0, th + 80.0, depth_m)
	return 5.0 + (surface_temp(d) - 5.0) * (0.12 + 0.88 * mixed)


func bottom_m(d: float) -> float:
	return 25.0 + 700.0 * Data.smooth(300.0, 4500.0, d)


func current(depth_m: float) -> Vector2:
	## Drift (world px/s) at a depth: wind drift at the top, a slowly turning deep current below.
	var surf: Vector2 = Vector2.RIGHT.rotated(wave_direction) * 6.0 * scale
	var deep: Vector2 = Vector2.RIGHT.rotated(0.9 + 0.35 * sin(time * 0.004)) * 5.0 * scale
	return surf.lerp(deep, Data.smooth(20.0, 200.0, depth_m))


# --- simulation
func engine_order_text() -> String:
	return engine_order_label(throttle, prop_direction, engine_reversing)


func _update_propulsion_direction(dt: float) -> void:
	## A short neutral interval and low speed before reversing the single screw.
	var requested: int = 1 if requested_prop_direction >= 0 else -1
	if requested == prop_direction:
		reversing_elapsed = 0.0
		engine_reversing = false
		return
	engine_reversing = true
	throttle = 0.0
	reversing_elapsed += maxf(0.0, dt)
	# The shaft is unloaded first; the screw does not bite astern until headway is mostly lost.
	if speed <= 22.0 and reversing_elapsed >= 2.4:
		prop_direction = requested
		reversing_elapsed = 0.0
		engine_reversing = false


func set_destination(p: Vector2, keep_dock: bool = false, preserve_route: bool = false) -> void:
	# Leaving the berth is the clear boundary for recalling shore-leave crew.
	if not keep_dock and bool(g.docked()):
		g._recall_shore_leave(true)
	manual_helm = false
	requested_prop_direction = 1
	route_arrival_hold = false
	if not preserve_route:
		route_waypoints.clear()
		route_origin = null
		ocean_quick_target = null
	destination = p
	ap_t = 0.0
	if not keep_dock and dock_state != null:
		cancel_dock()        # a new course from the player cancels the autodock


# --- the clock: one game day is DAY_LEN seconds
func hour() -> float:
	return fposmod(Data.START_HOUR + time / Data.DAY_LEN * 24.0, 24.0)


func day_number() -> int:
	# A calendar day is exactly DAY_LEN simulated seconds.
	return int(maxf(0.0, time) / Data.DAY_LEN) + 1


func calendar_date() -> Dictionary:
	return game_date(day_number())


func calendar_date_text() -> String:
	var d: Dictionary = calendar_date()
	return "%02d %s %04d" % [int(d["day"]), MONTH_ABBR[int(d["month"]) - 1], int(d["year"])]


func season() -> String:
	return season_name(int(calendar_date()["month"]))


func daylight() -> float:
	## 0 in the dead of night, 1 in full day, with a long dusk and dawn.
	var sun: float = sin((hour() - 6.0) / 24.0 * TAU)
	return Data.smooth(-0.18, 0.28, sun)


func clock_text() -> String:
	var h: float = hour()
	var d: float = daylight()
	var name: String = "night" if d < 0.1 else ("day" if d > 0.9 else ("dawn" if h < 12.0 else "dusk"))
	return "Day %d %02d:%02d (%s)" % [day_number(), int(h), int(fposmod(h, 1.0) * 60.0), name]


# --- autodock: lead in along the quay, then ease up to the berth
func start_dock() -> void:
	# Berthing is a higher-priority navigation mode than a plotted route.
	route_waypoints.clear()
	manual_helm = false
	var to: Vector2 = berth - ship_pos
	dock_side = 1 if ship_pos.x > berth.x else -1
	dock_wp = berth + Vector2(float(dock_side) * 1500.0, 900.0)   # off the coast: see _dock
	dock_result = null
	dock_retries = 0
	dock_phase_elapsed = 0.0
	dock_stall_elapsed = 0.0
	var off: float = (ship_pos.x - berth.x) * float(dock_side)
	var lined_up: bool = absf(ship_pos.y - berth.y) < 350.0 and 0.0 < off and off < 2200.0
	if lined_up or to.length() < 500.0:
		dock_state = "final"
		dock_hold = null
		destination = null
		dock_best_distance = to.length()
	else:
		dock_state = "approach"
		dock_best_distance = ship_pos.distance_to(dock_wp)
		set_destination(dock_wp, true)


func cancel_dock() -> void:
	if dock_state != null:
		dock_state = null
		dock_result = "cancelled"
		dock_phase_elapsed = 0.0
		dock_stall_elapsed = 0.0
		dock_best_distance = null


func _retry_dock_approach(_reason: String = "approach blocked") -> bool:
	## Bounded autodock recovery: try the opposite lead-in instead of circling forever.
	if dock_retries >= 2:
		dock_state = null
		dock_result = "failed"
		destination = null
		throttle = 0.0
		g.crew.say("Captain: Berth approach is blocked. Autodock stopped safely; set a new course and retry.")
		return false
	dock_retries += 1
	dock_side *= -1
	dock_wp = berth + Vector2(float(dock_side) * 1500.0, 900.0)   # off the coast: see _dock
	dock_state = "approach"
	dock_phase_elapsed = 0.0
	dock_stall_elapsed = 0.0
	dock_best_distance = ship_pos.distance_to(dock_wp)
	set_destination(dock_wp, true)
	g.crew.say("Captain: Final approach stalled. Trying the other side of the berth (%d/2)." % dock_retries)
	return true


func _dock(dt: float, helm_ok: bool, engine_ok: bool) -> void:
	if dock_state == null or brake or rescue_to != null:
		return          # man overboard takes priority; docking resumes afterwards
	if not (helm_ok and engine_ok):
		# Do not burn retries while a required station/engine is temporarily unavailable.
		return
	dock_phase_elapsed += maxf(0.0, dt)
	if dock_state == "approach":
		var distance: float = ship_pos.distance_to(dock_wp)
		if dock_best_distance == null or distance < float(dock_best_distance) - 35.0:
			dock_best_distance = distance
			dock_stall_elapsed = 0.0
		else:
			dock_stall_elapsed += maxf(0.0, dt)
		if destination == null:
			if distance < arrive + 150.0:
				dock_state = "final"
				dock_hold = null
				dock_phase_elapsed = 0.0
				dock_stall_elapsed = 0.0
				dock_best_distance = ship_pos.distance_to(berth)
			else:
				set_destination(dock_wp, true)
		if dock_phase_elapsed > 40.0 and dock_stall_elapsed > 8.0:
			_retry_dock_approach("lead-in blocked")
		return
	var to: Vector2 = berth - ship_pos
	var d: float = to.length()
	if dock_best_distance == null or d < float(dock_best_distance) - 22.0:
		dock_best_distance = d
		dock_stall_elapsed = 0.0
	else:
		dock_stall_elapsed += maxf(0.0, dt)
	# Lie parallel to the quay, facing the way we came in. Unlike the Python game, which steers her
	# in under power and always fouls the coast, she swings in open water and is warped in on lines.
	var want: float = 0.0 if dock_side < 0 else PI
	var diff: float = fposmod(want - heading + PI, TAU) - PI
	heading += clampf(diff * 1.5, -1.0, 1.0) * 0.3 * dt
	throttle = lerpf(throttle, 0.0, 1.0 - exp(-1.2 * dt))
	if absf(diff) >= 0.12:
		dock_stall_elapsed = 0.0          # still swinging, not stalled
	# She has an anchor and lines out by now, so wind and current cannot set her ashore.
	if dock_hold == null and speed < 80.0:
		dock_hold = ship_pos
	if dock_hold != null:
		if absf(diff) < 0.12:
			dock_hold += (berth - dock_hold).limit_length(clampf(d * 0.35, 25.0, 150.0) * dt)
		ship_pos = dock_hold
		d = ship_pos.distance_to(berth)
	if d < 12.0 and speed < 80.0:
		dock_state = null
		dock_result = "arrived"
		throttle = 0.0
		destination = null
		g.arrival_done = false          # so the auction and pay run once we are alongside
		reset_position_fix("BERTH")
		g.crew.say("Captain: Alongside. Make her fast.")
	elif dock_stall_elapsed > 10.0 or (dock_phase_elapsed > 55.0 and d > 180.0):
		_retry_dock_approach("berth approach blocked")


func fishing_ground() -> Vector2:
	return Data.FISH_GROUND * scale


func on_grounds() -> bool:
	## True when the ship is within Data.GROUND_RADIUS (design units) of the grounds.
	return ship_pos.distance_to(fishing_ground()) / scale <= Data.GROUND_RADIUS


func _hotspot_water_ok(x: float, y: float) -> bool:
	## True only for deep offshore water, away from charted coast and reef.
	var pos := Vector2(x, y)
	if Data.in_poly(pos, land_w):
		return false
	var distance: float = pos.distance_to(Data.HARBOUR) / scale
	if distance < 1500.0 or bottom_m(distance) < 150.0:
		return false
	var coast_clearance: float = 500.0 * scale
	for i in range(coast_w.size() - 1):
		if pos.distance_to(Data.closest_on_seg(pos, coast_w[i], coast_w[i + 1])) < coast_clearance:
			return false
	var reef_clearance: float = 150.0 + 20.0 * scale
	if pos.distance_to(Data.closest_on_seg(pos, bw_a, bw_b)) < reef_clearance:
		return false
	return true


func collide_longline_point(position: Vector2, radius: float = 8.0, ignore_ship: bool = false,
		_depth_m: float = 0.0) -> Array:
	## Resolve line gear against nearby land, reef and hull. Returns [point, hit].
	var p: Vector2 = position
	var hit: bool = false
	if within_expanded_bounds(p.x, p.y, _land_collision_bounds, radius):
		var r: Array = resolve_circle_polygon(p, radius, _land_collision_polygon)
		if r[1]:
			p = r[0]
			hit = true
	var reef_radius: float = radius + 20.0
	if within_expanded_bounds(p.x, p.y, _reef_collision_bounds, reef_radius):
		var rr: Array = resolve_circle_segment(p, reef_radius, bw_a, bw_b)
		if rr[1]:
			p = rr[0]
			hit = true
	if not ignore_ship:
		var hull_r: float = _hull_collision_radius + radius
		var dx: float = p.x - ship_pos.x
		var dy: float = p.y - ship_pos.y
		if dx * dx + dy * dy <= hull_r * hull_r:
			var local: Vector2 = deck_of(p)
			if within_expanded_bounds(local.x, local.y, _hull_collision_bounds, radius):
				var hr: Array = resolve_circle_polygon(local, radius, _hull_collision_polygon)
				if hr[1]:
					p = world_of(hr[0])
					hit = true
	return [p, hit]


func collide_longline_segment(start: Vector2, end: Vector2, radius: float = 6.0,
		ignore_ship: bool = false, depth_m: float = 0.0) -> Array:
	## Sweep rope interiors. Returns [corrected, sample, hit].
	var a: Vector2 = start
	var b: Vector2 = end
	var pad: float = maxf(14.0, radius)
	var land_candidate: bool = segment_overlaps_bounds(a, b, _land_collision_bounds, pad)
	var reef_candidate: bool = segment_overlaps_bounds(a, b, _reef_collision_bounds, pad + 20.0)
	var hull_r: float = _hull_collision_radius + pad
	var hull_bounds: Array = [ship_pos.x - hull_r, ship_pos.x + hull_r, ship_pos.y - hull_r, ship_pos.y + hull_r]
	var hull_candidate: bool = (not ignore_ship) and segment_overlaps_bounds(a, b, hull_bounds)
	if not land_candidate and not reef_candidate and not hull_candidate:
		return [b, b, false]
	var distance: float = a.distance_to(b)
	var step: float = maxf(14.0, radius * 1.75)
	var samples: int = maxi(2, int(ceil(distance / step)))
	for i in range(1, samples):
		var sample: Vector2 = a.lerp(b, float(i) / float(samples))
		var res: Array = collide_longline_point(sample, radius, ignore_ship, depth_m)
		if res[1]:
			return [res[0], sample, true]
	return [b, b, false]


func _spawn_hotspot() -> bool:
	## Spawn a temporary school in validated offshore water: round the ship when she is well offshore,
	## otherwise round the fishing grounds; then a fixed golden-angle sweep round the grounds so a bad
	## sample never leaves the game dark.
	if hotspots.size() >= Hotspot.MAX_ACTIVE_HOTSPOTS:
		return false
	var water_ok := Callable(self, "_hotspot_water_ok")
	var pos: Variant = null
	var ship_distance: float = ship_pos.distance_to(Data.HARBOUR) / scale
	if ship_distance >= 3000.0:
		pos = Hotspot.find_spawn_position(scale, water_ok, ship_pos, 1000.0, 3600.0, 32)   # round the ship offshore
	if pos == null:
		pos = Hotspot.find_spawn_position(scale, water_ok, fishing_ground(), Data.SCHOOL_RING[0], Data.SCHOOL_RING[1], 48)
	if pos == null:
		var center: Vector2 = fishing_ground()
		for radius_units in [1400.0, 1800.0, 2300.0, 2900.0, 3600.0, 4300.0]:
			for i in range(32):
				var angle: float = float(i) * 2.399963229728653
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * (float(radius_units) * scale)
				if _hotspot_water_ok(candidate.x, candidate.y):
					pos = candidate
					break
			if pos != null:
				break
	if pos == null:
		var ground: Vector2 = fishing_ground()
		if _hotspot_water_ok(ground.x, ground.y):
			pos = ground
	if pos == null:
		return false
	var species: String = String(Data.choices(Hotspot.HOTSPOT_SPECIES, [0.30, 0.30, 0.15, 0.10, 0.15]))
	var strength: float = randf_range(0.4, 1.0)
	var spot_radius: float = randf_range(1200.0, 2200.0)
	var life: float = randf_range(420.0, 900.0)
	var drift_angle: float = randf_range(0.0, TAU)
	var drift_speed: float = randf_range(2.0, 8.0)
	var phase_v: float = randf_range(0.0, TAU)
	var spot_pos: Vector2 = pos
	hotspots.append(Hotspot.new(spot_pos.x, spot_pos.y, species, strength, spot_radius, life,
		cos(drift_angle) * drift_speed, sin(drift_angle) * drift_speed, phase_v))
	return true


func _update_hotspots(dt: float) -> void:
	## Age schools and retry quickly after a failed spawn instead of going dark.
	var alive: Array[Hotspot] = []
	var water_ok := Callable(self, "_hotspot_water_ok")
	for spot in hotspots:
		if spot.update(dt, water_ok):
			alive.append(spot)
	hotspots = alive
	hotspot_cd -= maxf(0.0, dt)
	if hotspot_cd > 0.0:
		return
	if hotspots.size() >= Hotspot.MAX_ACTIVE_HOTSPOTS:
		hotspot_cd = randf_range(35.0, 55.0)
		return
	if _spawn_hotspot():
		hotspot_cd = randf_range(45.0, 75.0)
	else:
		# A blocked sample must retry soon, never defer by another full interval.
		hotspot_cd = randf_range(6.0, 12.0)


func reset_position_fix(method: String = "FIX") -> void:
	## Reset the crew estimate after a confirmed physical position fix.
	believed_pos = ship_pos
	believed_heading = fposmod(heading, TAU)
	believed_speed = maxf(0.0, speed)
	last_fix = time
	last_fix_method = method.to_upper()
	position_error = Vector2.ZERO
	compass_bias = 0.0
	log_bias = 0.0
	dr_uncertainty = 0.0


func apply_approximate_position_fix(estimate: Vector2, method: String, accuracy_world_units: float) -> void:
	## Apply a measured position without changing physical ship truth.
	believed_pos = estimate
	last_fix = time
	last_fix_method = method.to_upper()
	position_error = believed_pos - ship_pos
	compass_bias = 0.0
	log_bias = 0.0
	dr_uncertainty = maxf(0.0, accuracy_world_units)


func _update_dead_reckoning(dt: float, helm_ok: bool) -> void:
	## Advance only the crew estimate; never change physical ship state.
	dt = maxf(0.0, dt)
	if dt <= 0.0:
		position_error = believed_pos - ship_pos
		return
	var helm = g.helm_operator if helm_ok else null
	var skill: float = 0.15
	if helm != null and _attr(helm, "mode", Data.ABOARD) == Data.ABOARD:
		skill = float(_attr(helm, "skill", 0.15))
	var wx = g.weather
	var rate: float = dr_error_rate_of(skill, sea_state, daylight(), wx.fog, wx.rain)
	var biases: Array = evolve_biases(compass_bias, log_bias, dt)
	compass_bias = biases[0]
	log_bias = biases[1]
	var adv: Array = advance_belief(believed_pos.x, believed_pos.y, heading, speed, dt, compass_bias, log_bias)
	believed_pos = Vector2(adv[0], adv[1])
	believed_heading = adv[2]
	believed_speed = adv[3]
	position_error = believed_pos - ship_pos
	var travel_factor: float = clampf(speed / maxf(1.0, max_speed), 0.0, 1.0)
	dr_uncertainty = minf(1000000.0, dr_uncertainty + rate * dt * travel_factor)


func fix_age_text() -> String:
	return format_fix_age(time - last_fix)


func dr_error_rate(helm_ok: bool = true) -> float:
	var helm = g.helm_operator if helm_ok else null
	var skill: float = float(_attr(helm, "skill", 0.15)) if helm != null else 0.15
	var wx = g.weather
	return dr_error_rate_of(skill, sea_state, daylight(), wx.fog, wx.rain)


func update(dt: float, keys: Dictionary, helm_ok: bool = true, engine_ok: bool = true, engine_power: float = 1.0) -> void:
	dt = maxf(0.0, dt)
	time += dt
	var space_down: bool = _key(keys, "space")
	var stop: bool = space_down or brake or bool(_attr(g, "anchor_deployed", false))
	# A vacant wheelhouse is a hard control interlock.
	if not helm_ok:
		manual_helm = false
	if space_down:
		cancel_dock()
	if stop:
		destination = null
		throttle = 0.0
	if _key(keys, "comma"):
		auto_weather = false
		sea_state = maxf(sea_state - 0.3 * dt, 0.0)
	if _key(keys, "period"):
		auto_weather = false
		sea_state = minf(sea_state + 0.3 * dt, 1.0)
	if auto_weather:
		var t: float = time
		var wx = g.weather
		var target: float = clampf(0.18 + 0.58 * wx.wind + 0.10 * sin(t * 0.021) + 0.05 * sin(t * 0.0537 + 2.0), 0.05, 1.0)
		sea_state = lerpf(sea_state, target, 1.0 - exp(-0.5 * dt))
		wave_direction = lerp_angle(wave_direction, wx.wind_dir, 1.0 - exp(-0.3 * dt))

	# Arrow keys are a physical helm wheel and telegraph, not an instant speed slider.
	var manual_keys: bool = _key(keys, "left") or _key(keys, "right") or _key(keys, "up") or _key(keys, "down")
	if manual_keys and helm_ok and destination == null and dock_state == null and rescue_to == null and not stop:
		manual_helm = true
	var manual_rudder: Variant = null
	if manual_helm and helm_ok and not stop and destination == null and dock_state == null:
		if _key(keys, "up"):
			if prop_direction < 0 or requested_prop_direction < 0 or engine_reversing:
				requested_prop_direction = 1
				throttle = 0.0
			else:
				throttle = clampf(throttle + 0.22 * dt, 0.0, 1.0)
		if _key(keys, "down"):
			if prop_direction < 0 and requested_prop_direction < 0 and not engine_reversing:
				throttle = clampf(throttle + 0.18 * dt, 0.0, 0.32)
			else:
				throttle = maxf(0.0, throttle - 0.30 * dt)
				if throttle <= 0.035 and speed <= 36.0:
					requested_prop_direction = -1
		manual_rudder = int(_key(keys, "right")) - int(_key(keys, "left"))
	elif not manual_helm and destination == null and dock_state == null and rescue_to == null:
		# Returning to ordinary travel clears a stale astern telegraph order.
		requested_prop_direction = 1

	var h0: float = heading
	_autopilot(dt, helm_ok, engine_ok)
	_rescue_steer(dt, helm_ok, engine_ok, space_down)
	_dock(dt, helm_ok, engine_ok)
	var demanded_heading: float = heading
	var rudder_command: float
	if manual_rudder != null and manual_helm:
		rudder_command = float(manual_rudder)
	else:
		var delta_command: float = Data.shortest_angle(demanded_heading, h0)
		var command_authority: float = clampf(speed / (max_speed * 0.18), 0.18, 1.0)
		if g.mob_rescue_mode == "ship_turn":
			command_authority = maxf(command_authority, 0.34)
		rudder_command = clampf(delta_command / maxf(1e-5, turn_rate * command_authority * maxf(dt, 1e-4)), -1.0, 1.0)
	# Rudder moves at a finite rate; hull response has speed-dependent authority.
	rudder_angle = rudder_step(rudder_angle, rudder_command, dt, 0.95)
	var turn_authority: float = clampf(speed / (max_speed * 0.19), 0.12, 1.0)
	if prop_direction < 0:
		turn_authority *= 0.62
	if g.mob_rescue_mode == "ship_turn":
		turn_authority = maxf(turn_authority, 0.34)
	heading = fposmod(h0 + rudder_angle * turn_rate * turn_authority * dt, TAU)
	if heading != h0 and blocked(ship_pos) and not blocked(ship_pos, h0):
		heading = h0                  # the helmsman won't swing the stern into the quay
		rudder_angle = 0.0

	_update_propulsion_direction(dt)
	var rate: float = 2.8 if stop else (0.55 if prop_direction > 0 else 0.75)
	var head_sea: float = maxf(0.0, -cos(heading - wave_direction))
	var sea_f: float = 1.0 - 0.3 * waves.strength * head_sea
	var reverse_factor: float = 0.30 if prop_direction < 0 else 1.0
	var target_speed: float = throttle * max_speed * engine_power * sea_f * reverse_factor
	speed = lerpf(speed, target_speed, 1.0 - exp(-rate * dt))

	var forward: Vector2 = Vector2.RIGHT.rotated(heading)
	var current_set: Vector2 = current(0.0) * 0.42
	var wx2 = g.weather
	var crosswind: float = sin(wx2.wind_dir - heading)
	var wind_leeway: Vector2 = Vector2(0.0, 1.0).rotated(heading) * (crosswind * wx2.wind * 24.0 * scale)
	# The single screw walks the stern sideways while astern.
	var walk_sign: float = -1.0 if prop_direction < 0 else 0.10
	var prop_walk: Vector2 = Vector2(0.0, 1.0).rotated(heading) * walk_sign * (speed / maxf(1.0, max_speed)) * 12.0 * scale
	var drift: Vector2 = current_set + wind_leeway + prop_walk
	var nxt: Vector2 = ship_pos + (forward * speed * float(prop_direction) + drift) * dt
	if _attr(g, "anchor_deployed", false):
		# The anchor arrests most current/wind drift without snapping the hull to a new position.
		nxt = ship_pos.lerp(nxt, 0.012)
		speed = minf(speed, 1.5)
		throttle = 0.0
	if blocked(nxt) and not blocked(ship_pos):
		speed = 0.0
		throttle = 0.0
	else:
		ship_pos = nxt
	# Navigation belief stays parallel to true physics; ship_pos is never replaced here.
	_update_dead_reckoning(dt, helm_ok)
	var d: float = dist()
	zone = 0 if d < 900.0 else (1 if d < 5000.0 else 2)
	waves.time = time
	waves.base_angle = wave_direction
	waves.strength = sea_state * exposure()
	_update_hotspots(dt)
	_update_hull_waves(dt)


func _wave_height_at(p: Vector2) -> float:
	return waves.height(p)


func _update_hull_waves(dt: float) -> void:
	## Detect waves that reach the rails; only the strike list is produced here (no foam, no ripples).
	hull_strikes = []
	if g.get("no_hull_waves") == true:
		return
	var ship = g.ship
	if hull_waves == null or hull_waves.length != ship.length or hull_waves.beam != ship.beam:
		hull_waves = load("res://sim/hull_waves.gd").new(ship.length, ship.beam)
	if waves.strength > 0.05:
		hull_strikes = hull_waves.update(dt, ship_pos, heading, Callable(self, "_wave_height_at"),
			ship.freeboard_factor, ship.list_trim)
	else:
		hull_waves.reset()
		var imm = hull_waves.get("immersion")
		if imm is Dictionary:
			for key in imm.keys():
				imm[key] = 0.0


func _autopilot(dt: float, helm_ok: bool, engine_ok: bool = true) -> void:
	## Track a fallible estimated-position leg rather than snapping onto its line.
	if manual_helm and dock_state == null and destination == null:
		return
	if dock_state == "final":
		return
	var tgt: float = 0.18 if (route_arrival_hold and helm_ok and engine_ok) else 0.0   # slow ahead only with a live helm
	if not route_waypoints.is_empty() and destination == null and dock_state == null:
		destination = route_waypoints[0]
	if destination != null and not hold and engine_ok:
		var to: Vector2 = destination - ship_pos
		var dist_left: float = to.length()
		if dist_left < arrive:
			if not route_waypoints.is_empty():
				var reached: Vector2 = route_waypoints.pop_front()
				route_origin = reached
				g.record_log_entry("Helm reached a plotted waypoint; %d remain." % route_waypoints.size())
				while not route_waypoints.is_empty() and ship_pos.distance_to(route_waypoints[0]) < arrive:
					reached = route_waypoints.pop_front()
					route_origin = reached
					g.record_log_entry("Helm reached a plotted waypoint; %d remain." % route_waypoints.size())
				destination = route_waypoints[0] if not route_waypoints.is_empty() else null
				if route_waypoints.is_empty():
					route_arrival_hold = true
					ocean_quick_target = null
					route_origin = null          # completed A-B geometry is discarded, not left as a stale plot
					g.record_log_entry("Helm completed the plotted course; plot erased, slow ahead, holding heading for orders.")
					g.crew.say("Helm: Leg reached. Plot cleared; slow ahead, holding this heading for orders.")
				ap_t = 0.0
			else:
				destination = null
				throttle = 0.0
				if ocean_quick_target != null:
					ocean_quick_target = null
					route_origin = null
					g.record_log_entry("Quick steering mark reached; plot erased, holding heading for orders.")
					g.crew.say("Helm: Mark reached. Holding heading for orders.")
			if destination != null:
				to = destination - ship_pos
				dist_left = to.length()
			else:
				tgt = 0.18 if route_arrival_hold else 0.0
		if destination != null and helm_ok:
			ap_t -= dt
			if ap_t <= 0.0:
				ap_t = 0.18
				# Cross-track is measured against the crew's estimated fix.
				if not route_waypoints.is_empty():
					var origin: Vector2 = route_origin if route_origin != null else believed_pos
					var xte: float = cross_track_error(believed_pos, origin, destination)
					last_cross_track_error = xte / maxf(1.0, scale)
					var leg_heading: float = heading_radians(origin, destination)
					var helm = g.helm_operator
					var skill: float = float(_attr(helm, "skill", 0.2)) if (helm_ok and helm != null) else 0.1
					var lookahead: float = clampf(680.0 + speed * 1.6, 500.0, 1800.0)
					ap_heading = desired_track_heading(leg_heading, xte, lookahead, skill, time)
				else:
					last_cross_track_error = 0.0
					ap_heading = _clear_heading(atan2(to.y, to.x))
			if ap_heading != null:
				var diff: float = Data.shortest_angle(float(ap_heading), heading)
				var way: float = clampf(speed / (max_speed * 0.30), 0.25, 1.0)
				# Wider turns at speed; the rudder and hull response are lagged in update().
				heading += clampf(diff * 1.35, -1.0, 1.0) * turn_rate * way * dt
				tgt = cruise * clampf(dist_left / 2500.0, 0.14, 1.0) * (1.0 - 0.52 * clampf(absf(diff), 0.0, 1.0))
		elif destination != null:
			tgt = 0.0                  # no helmsman, no autonomous execution
	elif destination != null and not helm_ok:
		tgt = 0.0
	# With the line at the winch, finish the approach with the starboard aft quarter to the roller.
	var line = g.get("line")
	if destination == null and helm_ok and engine_ok and line != null and line.phase == Data.HAULING and not line.pts.is_empty():
		var head_pos: Vector2 = line.pts[0]["pos"]
		var roller_local: Vector2 = Vector2(-g.ship.length * 0.32, g.ship.beam * 0.5)
		var target_local: Vector2 = deck_of(head_pos)
		var pickup_gap: float = target_local.distance_to(roller_local)
		if pickup_gap <= maxf(620.0, g.ship.length * 0.58):
			var bearing: float = atan2(head_pos.y - ship_pos.y, head_pos.x - ship_pos.x)
			var desired: float = starboard_roller_heading(bearing, g.ship.length, g.ship.beam)
			var diff2: float = Data.shortest_angle(desired, heading)
			var authority: float = clampf(speed / (max_speed * 0.22), 0.16, 0.62)
			heading = fposmod(heading + clampf(diff2 * 1.15, -1.0, 1.0) * turn_rate * authority * dt, TAU)
	# Seamanship (long-trip rule, not in the Python game): with nothing else claiming the heading, she turns slowly
	# head to the waves and holds there with a little way on, as long as the helm is manned.
	if seaman_heading != null and destination == null and helm_ok and engine_ok and not hold:
		var sdiff: float = Data.shortest_angle(float(seaman_heading), heading)
		heading += clampf(sdiff * 1.35, -1.0, 1.0) * turn_rate * 0.5 * dt
		tgt = maxf(tgt, 0.12)
	if destination != null:
		requested_prop_direction = 1
	throttle = lerpf(throttle, tgt, 1.0 - exp(-0.8 * dt))


func _rescue_steer(dt: float, helm_ok: bool, engine_ok: bool, _hold_pressed: bool = false) -> void:
	## Come about while slowing, then creep round to present the starboard rail.
	if g.mob_rescue_mode != "ship_turn" or rescue_to == null or not (helm_ok and engine_ok):
		return
	destination = null
	route_waypoints.clear()
	route_origin = null
	ocean_quick_target = null
	# Begin the turn at once while momentum bleeds off.
	if speed > 28.0:
		throttle = 0.0
	var to_swimmer: Vector2 = rescue_to - ship_pos
	var distance: float = to_swimmer.length()
	if distance < 1e-6:
		throttle = 0.0
		return
	var bearing: float = atan2(to_swimmer.y, to_swimmer.x)
	var approach_radius: float = g.ship.beam * 0.5 + 105.0
	if distance > approach_radius + 18.0:
		var approach_point: Vector2 = rescue_to - to_swimmer.normalized() * approach_radius
		var to_approach: Vector2 = approach_point - ship_pos
		var aim: float = atan2(to_approach.y, to_approach.x) if to_approach.length() > 1e-6 else bearing
		var safe_aim: Variant = _clear_heading(aim)
		if safe_aim == null:
			throttle = 0.0
			return
		aim = float(safe_aim)
		var diff: float = Data.shortest_angle(aim, heading)
		heading += clampf(diff * 1.3, -1.0, 1.0) * turn_rate * 0.62 * dt
		if speed <= 28.0:
			throttle = 0.09 if absf(diff) < 0.48 else 0.025
	else:
		var starboard_heading: float = bearing - PI / 2.0
		var safe_heading: Variant = _clear_heading(starboard_heading)
		if safe_heading != null:
			starboard_heading = float(safe_heading)
		var diff2: float = Data.shortest_angle(starboard_heading, heading)
		heading += clampf(diff2 * 1.55, -1.0, 1.0) * turn_rate * 0.7 * dt
		throttle = 0.0


func _clear_heading(desired: float) -> Variant:
	for off in [0.0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8, 1.1, -1.1, 1.5, -1.5]:
		var h: float = desired + off
		var f: Vector2 = Vector2.RIGHT.rotated(h)
		var bad: bool = false
		for d in [500.0, 1100.0, 1800.0]:
			if blocked(ship_pos + f * d, h):
				bad = true
				break
		if not bad:
			return h
	return null


func blocked(pos: Vector2, heading_override: Variant = null) -> bool:
	var h: float = heading if heading_override == null else float(heading_override)
	var f: Vector2 = Vector2.RIGHT.rotated(h)
	var half: float = g.ship.length * 0.5
	for off in [-0.9, -0.45, 0.0, 0.45, 0.95]:
		var p: Vector2 = pos + f * half * off
		if Data.in_poly(p, land_w):
			return true
		for i in range(coast_w.size() - 1):
			if p.distance_to(Data.closest_on_seg(p, coast_w[i], coast_w[i + 1])) < 150.0:
				return true
		if p.distance_to(Data.closest_on_seg(p, bw_a, bw_b)) < 150.0 + 20.0 * scale:
			return true
	return false


func deck_slope() -> Vector2:
	var L: float = g.ship.length
	var B: float = g.ship.beam
	var sx: float = L * 0.28
	var sy: float = B * 0.5
	var fwd: Vector2 = Vector2.RIGHT.rotated(heading)
	var stbd: Vector2 = Vector2(0.0, 1.0).rotated(heading)
	var hb: float = waves.height(ship_pos + fwd * sx)
	var hs: float = waves.height(ship_pos - fwd * sx)
	var hp: float = waves.height(ship_pos - stbd * sy)
	var hst: float = waves.height(ship_pos + stbd * sy)
	return Vector2((hs - hb) / (2.0 * sx), (hp - hst) / (2.0 * sy)) * tilt_gain


func _key(keys: Dictionary, key_name: String) -> bool:
	return bool(keys.get(key_name, false))


# ================================================================ static helpers
# Helm (fishing_sim/systems/helm.py)
static func engine_order_label(throttle_v: float, prop_dir: int = 1, reversing: bool = false) -> String:
	if reversing:
		return "REVERSING \u2014 WAIT"
	if prop_dir < 0:
		return "ASTERN" if throttle_v > 0.035 else "STOP / ASTERN"
	var level: float = clampf(throttle_v, 0.0, 1.0)
	if level < 0.06:
		return "STOP"
	if level < 0.34:
		return "SLOW AHEAD"
	if level < 0.72:
		return "HALF AHEAD"
	return "FULL AHEAD"


static func rudder_step(current_v: float, command: float, dt: float, rate_per_second: float = 0.72) -> float:
	## Move rudder toward its demanded angle at a finite mechanical rate.
	var now: float = clampf(current_v, -1.0, 1.0)
	var wanted: float = clampf(command, -1.0, 1.0)
	var step: float = maxf(0.0, dt) * maxf(0.0, rate_per_second)
	if wanted > now:
		return minf(wanted, now + step)
	return maxf(wanted, now - step)


static func desired_track_heading(leg_heading: float, cross_track: float, lookahead: float,
		skill: float, elapsed_time: float = 0.0) -> float:
	## Aim down the desired track while correcting cross-track error imperfectly.
	var sk: float = clampf(skill, 0.0, 1.0)
	var la: float = maxf(1.0, lookahead)
	var correction_strength: float = 0.62 + 0.72 * sk
	var correction: float = atan2(cross_track * correction_strength, la)
	var wander_amp: float = 0.008 + 0.045 * (1.0 - sk)
	var wander: float = sin(elapsed_time * (0.45 + 0.30 * (1.0 - sk))) * wander_amp
	return leg_heading - correction + wander


# Navigation (fishing_sim/systems/navigation.py)
static func heading_radians(start: Vector2, end: Vector2) -> float:
	return atan2(end.y - start.y, end.x - start.x)


static func cross_track_error(pos: Vector2, a: Vector2, b: Vector2) -> float:
	## Signed perpendicular offset from the leg; positive means right of track.
	var dx: float = b.x - a.x
	var dy: float = b.y - a.y
	var length: float = sqrt(dx * dx + dy * dy)
	if length < 1e-12:
		return pos.distance_to(a)
	return (dx * (pos.y - a.y) - dy * (pos.x - a.x)) / length


# Dead reckoning (fishing_sim/systems/dead_reckoning.py)
static func evolve_biases(compass_v: float, log_v: float, dt: float) -> Array:
	dt = maxf(0.0, dt)
	if dt <= 0.0:
		return [compass_v, log_v]
	var regression: float = exp(-0.02 * dt)
	var compass: float = (compass_v + randfn(0.0, 0.005) * dt) * regression
	var log_b: float = (log_v + randfn(0.0, 0.0005) * dt) * regression
	return [clampf(compass, -deg_to_rad(2.0), deg_to_rad(2.0)), clampf(log_b, -0.02, 0.02)]


static func advance_belief(x: float, y: float, true_heading: float, true_speed: float, dt: float,
		compass_v: float, log_v: float) -> Array:
	dt = maxf(0.0, dt)
	var est_heading: float = fposmod(true_heading + compass_v, TAU)
	var est_speed: float = maxf(0.0, true_speed * (1.0 + log_v))
	var dist_moved: float = est_speed * dt
	return [x + cos(est_heading) * dist_moved, y + sin(est_heading) * dist_moved, est_heading, est_speed]


static func dr_error_rate_of(skill: float, sea: float, daylight_v: float, fog_v: float, rain_v: float) -> float:
	## Expected position uncertainty growth, in world units per game second.
	var sk: float = clampf(skill, 0.0, 1.0)
	var sea_c: float = clampf(sea, 0.0, 1.0)
	var day_c: float = clampf(daylight_v, 0.0, 1.0)
	var fog_c: float = clampf(fog_v, 0.0, 1.0)
	var rain_c: float = clampf(rain_v, 0.0, 1.0)
	var skill_factor: float = 2.0 - sk
	var sea_factor: float = 1.0 + sea_c
	var night_factor: float = 2.0 if day_c < 0.3 else 1.0
	var weather_factor: float = 1.0 + 2.0 * fog_c + 0.5 * rain_c
	return (10.0 / 60.0) * skill_factor * sea_factor * night_factor * weather_factor


static func format_fix_age(age_seconds: float) -> String:
	var seconds: int = maxi(0, int(age_seconds))
	if seconds >= 3600:
		var hours: int = seconds / 3600
		var minutes_h: int = (seconds % 3600) / 60
		return "%dh%02dm" % [hours, minutes_h]
	if seconds >= 60:
		var mins: int = seconds / 60
		return "%dm%02ds" % [mins, seconds % 60]
	return "%ds" % seconds


# Collisions (fishing_sim/systems/marine_collisions.py, gear_handling.py)
static func closest_on_segment_xy(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab: Vector2 = b - a
	var denom: float = ab.x * ab.x + ab.y * ab.y
	if denom <= EPS:
		return a
	var t: float = clampf(((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / denom, 0.0, 1.0)
	return a + ab * t


static func resolve_circle_segment(point: Vector2, radius: float, start: Vector2, end: Vector2) -> Array:
	## Push a circle centre out of a segment capsule. Returns [point, hit].
	var rad: float = maxf(0.0, radius)
	var c: Vector2 = closest_on_segment_xy(point, start, end)
	var dx: float = point.x - c.x
	var dy: float = point.y - c.y
	var distance_sq: float = dx * dx + dy * dy
	if distance_sq >= rad * rad or rad <= 0.0:
		return [point, false]
	var distance: float = sqrt(distance_sq)
	var normal: Vector2
	if distance > EPS:
		normal = Vector2(dx / distance, dy / distance)
	else:
		var ex: float = end.x - start.x
		var ey: float = end.y - start.y
		var edge_len: float = sqrt(ex * ex + ey * ey)
		normal = Vector2(-ey / edge_len, ex / edge_len) if edge_len > EPS else Vector2(0.0, 1.0)
	return [c + normal * (rad + 0.01), true]


static func resolve_circle_polygon(point: Vector2, radius: float, polygon: PackedVector2Array) -> Array:
	## Push a circle centre outside a polygon by at least radius. Returns [point, hit].
	var rad: float = maxf(0.0, radius)
	var n: int = polygon.size()
	if n < 3 or rad <= 0.0:
		return [point, false]
	var inside: bool = Data.in_poly(point, polygon)
	var best_c := Vector2.ZERO
	var best_a := Vector2.ZERO
	var best_b := Vector2.ZERO
	var best_d_sq: float = INF
	for i in range(n):
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % n]
		var c: Vector2 = closest_on_segment_xy(point, a, b)
		var dx: float = point.x - c.x
		var dy: float = point.y - c.y
		var d_sq: float = dx * dx + dy * dy
		if d_sq < best_d_sq:
			best_c = c
			best_a = a
			best_b = b
			best_d_sq = d_sq
	if not inside and best_d_sq >= rad * rad:
		return [point, false]
	var dx2: float = point.x - best_c.x
	var dy2: float = point.y - best_c.y
	var distance: float = sqrt(dx2 * dx2 + dy2 * dy2)
	var normal: Vector2
	if not inside and distance > EPS:
		normal = Vector2(dx2 / distance, dy2 / distance)
	else:
		var ex: float = best_b.x - best_a.x
		var ey: float = best_b.y - best_a.y
		var edge_len: float = sqrt(ex * ex + ey * ey)
		normal = Vector2(-ey / maxf(edge_len, EPS), ex / maxf(edge_len, EPS))
		var probe: Vector2 = best_c + normal * 0.1
		if Data.in_poly(probe, polygon):
			normal = -normal
	var resolved: Vector2 = best_c + normal * (rad + 0.01)
	# Degenerate or concave corners can make the nearest-edge normal ambiguous.
	if Data.in_poly(resolved, polygon):
		normal = -normal
		resolved = best_c + normal * (rad + 0.01)
	return [resolved, true]


static func bounds_of_points(points: PackedVector2Array) -> Array:
	## [xmin, xmax, ymin, ymax]
	if points.is_empty():
		return [0.0, 0.0, 0.0, 0.0]
	var xmin: float = points[0].x
	var xmax: float = points[0].x
	var ymin: float = points[0].y
	var ymax: float = points[0].y
	for p in points:
		xmin = minf(xmin, p.x)
		xmax = maxf(xmax, p.x)
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	return [xmin, xmax, ymin, ymax]


static func within_expanded_bounds(x: float, y: float, b: Array, padding: float = 0.0) -> bool:
	return b[0] - padding <= x and x <= b[1] + padding and b[2] - padding <= y and y <= b[3] + padding


static func segment_overlaps_bounds(a: Vector2, b: Vector2, bounds: Array, padding: float = 0.0) -> bool:
	return (minf(a.x, b.x) <= bounds[1] + padding and maxf(a.x, b.x) >= bounds[0] - padding
		and minf(a.y, b.y) <= bounds[3] + padding and maxf(a.y, b.y) >= bounds[2] - padding)


# Almanac and calendar (fishing_sim/systems/almanac.py). Day 1 is START_DATE.
static func days_from_civil(y: int, m: int, d: int) -> int:
	## Days since 1970-01-01 (proleptic Gregorian).
	var yy: int = y - (1 if m <= 2 else 0)
	var era: int = floori(float(yy) / 400.0)
	var yoe: int = yy - era * 400
	var mp: int = (m + 9) % 12
	var doy: int = (153 * mp + 2) / 5 + d - 1
	var doe: int = yoe * 365 + yoe / 4 - yoe / 100 + doy
	return era * 146097 + doe - 719468


static func civil_from_days(z_in: int) -> Dictionary:
	var z: int = z_in + 719468
	var era: int = floori(float(z) / 146097.0)
	var doe: int = z - era * 146097
	var yoe: int = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	var y: int = yoe + era * 400
	var doy: int = doe - (365 * yoe + yoe / 4 - yoe / 100)
	var mp: int = (5 * doy + 2) / 153
	var d: int = doy - (153 * mp + 2) / 5 + 1
	var m: int = mp + 3 if mp < 10 else mp - 9
	return {"year": y + (1 if m <= 2 else 0), "month": m, "day": d}


static func ordinal_of(day: Dictionary) -> int:
	## Python date.toordinal().
	return days_from_civil(int(day["year"]), int(day["month"]), int(day["day"])) + PYTHON_ORDINAL_OF_EPOCH


static func add_days(day: Dictionary, n: int) -> Dictionary:
	return civil_from_days(days_from_civil(int(day["year"]), int(day["month"]), int(day["day"])) + n)


static func game_date(day_number_v: int) -> Dictionary:
	## Map game Day 1 to 1 April 1962 and handle month and year rollovers.
	var n: int = maxi(1, day_number_v)
	return add_days(START_DATE, n - 1)


static func season_name(month: int) -> String:
	if month == 12 or month == 1 or month == 2:
		return "winter"
	if month == 3 or month == 4 or month == 5:
		return "spring"
	if month == 6 or month == 7 or month == 8:
		return "summer"
	return "autumn"


static func lerp_angle(a: float, b: float, t: float) -> float:
	var d: float = fposmod(b - a + PI, TAU) - PI
	return a + d * t


static func starboard_roller_heading(target_bearing_rad: float, ship_length: float, beam_v: float) -> float:
	## gear_handling.starboard_roller_heading: heading that puts the aft starboard pickup toward the line.
	var offset: float = atan2(maxf(0.0, beam_v) * 0.5, -maxf(1.0, ship_length) * 0.32)
	return fposmod(target_bearing_rad - offset, TAU)


static func _attr(o, attr_name: String, fallback = null):
	## getattr(o, name, fallback) for Objects; a null value counts as missing.
	if o == null:
		return fallback
	var v = o.get(attr_name)
	return fallback if v == null else v


static func py_round(x: float) -> int:
	## Python round(x) for a float: halves go to the even neighbour.
	var f: float = floorf(x)
	var diff: float = x - f
	var fi: int = int(f)
	if diff > 0.5:
		return fi + 1
	if diff < 0.5:
		return fi
	return fi if fi % 2 == 0 else fi + 1
