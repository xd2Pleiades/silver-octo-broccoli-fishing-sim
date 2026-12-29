class_name Longline
## The mainline as a chain of particles (position-based Verlet). Every point carries a depth z (world units, down).
## Floats ride the surface; the hooks between them sink until the line goes taut, which gives the sag. Currents move
## each point at its own depth, hooked fish pull on their hook, and the winch holds the head while hauling.
## Port of class Longline in fishing_sim/core/game.py. draw() is not ported. log_event calls are dropped.
## Phases are Data.IDLE / Data.SETTING / Data.SOAKING / Data.HAULING.

const FISH := [["albacore", 2400], ["yellowfin", 3800], ["bigeye", 5200], ["swordfish", 6500], ["blue shark", 600]]
const CAP := {"stern": 2, "hauler": 2, "gaff": 2, "carry": 1, "engine": 1, "dress": 2}
const FLOAT_EVERY := 8
const NORM := 1.6                # scales the summed species weights into a bite rate

var g
var phase: int = Data.IDLE
var pts: Array = []              # dicts: pos (WORLD coords), z, vel, vz, link, float, bait, fresh, fish, value, name
var claims: Dictionary = {}      # job name -> Array of sailors
var spacing := 260.0
var max_points := 24
var bite_rate := 0.004
var haul_speed := 160.0
var reach := 700.0
var snap := 1500.0
var fight_range := 300.0         # a hooked fish this close to the hauler starts fighting
var fight = null                 # Fight
var gaff = null                  # Dictionary: the rail struggle once a tired fish is alongside
var slack := 1.25                # line paid out per unit of distance: more slack, deeper hooks
var dock_started := false
var soak_time := 0.0
var engaged := false
var landed := 0
# the crew fishing on their own
var auto := false
var trip_end = null              # world time the trip ends, or null
var trip_start := 0.0
var trip_days := 0
var stage := "off"               # off / travel / set / soak / haul / return
var stage_t := 0.0
var soak_goal := 60.0
var skip := false
var retries := 0
var auto_hotspot_target = null
var auto_hotspot_destination = null
# Phase 6: durable gear state. The line is reusable, so chafe carries between sets.
var roller_bypassed := false
var roller_jammed := false
var roller_condition := 100.0
var line_condition := 100.0
var hauler_slip := 0.0
var hauler_drum_condition := 100.0
var roller_snag_timer := 0.0
var roller_snag_meter := 0.0
var buoy_snag_meter := 0.0
var last_buoy_snag_kind := ""
var roller_stress_time := 0.0
var line_strain_time := 0.0
var _roller_warned := false
var _slip_warned := false
var _short_t := 0.0
var storm_wait := false          # long-trip rule: the captain is lying head to sea until a storm eases
var laid_wait := 0.0             # long-trip rule: game seconds the captain has waited for laid-up hands


func _init(p_g) -> void:
	g = p_g
	for k in CAP:
		claims[k] = []


# ---- crew slots
func wants(job: String) -> bool:
	return (job == "stern" and phase == Data.SETTING) or (job == "hauler" and phase == Data.HAULING)


func room(job: String, s) -> bool:
	if job != "engine" and bool(s.get("relieved")) and not relief_exempt(s):
		return false                                   # laid up: no line work until back above 0.65
	return s in claims[job] or claims[job].size() < CAP[job]


func fit_count() -> int:
	## Hands aboard who are not relieved (captain excluded).
	var n: int = 0
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.role != Data.CAPTAIN and not s.relieved and s.health > 0.0:
			n += 1
	return n


func relief_exempt(s) -> bool:
	## Long-trip rule: a relieved man still works the line only when fewer than two fit hands remain.
	## Then the healthiest relieved hand (at least 0.25 health) keeps one hauler place while a line is out.
	if not bool(s.get("relieved")):
		return true
	if fit_count() >= 2:
		return false
	var best = null
	for o in g.sailors:
		if o.mode == Data.ABOARD and o.relieved and o.role != Data.CAPTAIN and (best == null or o.health > best.health):
			best = o
	return is_same(best, s) and s.health >= 0.25 and phase != Data.IDLE


func claim(job: String, s) -> bool:
	if s in claims[job]:
		return true
	if claims[job].size() >= CAP[job]:
		return false
	claims[job].append(s)
	return true


func release(s) -> void:
	for lst in claims.values():
		if s in lst:
			lst.erase(s)


func power(job: String) -> float:
	var k: float = 0.85 if g.harness else 1.0          # clipped on, they work a little slower
	var total := 0.0
	for s in claims[job]:
		if s.working and s.mode == Data.ABOARD:
			total += 0.6 + 0.8 * s.skill
	return k * total


func roller_state() -> String:
	if roller_jammed:
		return Gear.ROLLER_JAMMED
	return Gear.ROLLER_BYPASSED if roller_bypassed else Gear.ROLLER_WORKING


func _worker_near(target: Vector2) -> bool:
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.level == Data.MAIN and s.ladder == null and s.health > 0.0 and s.pos.distance_to(target) <= 245.0:
			return true
	return false


func operate_roller(_sailor = null) -> bool:
	## M/context menu: clear a fouled line/buoy, clear a jam, or bypass the roller.
	if roller_snag_timer > 0.0 and not roller_jammed:
		var target := Vector2(-g.ship.length * 0.45, g.ship.beam * 0.08)
		if not _worker_near(target):
			g.crew.say("Captain: The buoy/mainline is fouled at the stern gear. Send a deckhand aft, then clear it.")
			return false
		roller_snag_timer = 0.0
		roller_snag_meter = 0.0
		buoy_snag_meter = 0.0
		_roller_warned = false
		g.record_log_entry("Deckhand cleared a fouled buoy/mainline from the stern roller.")
		g.crew.say("Deckhand frees the buoy/mainline from the stern roller. Ease the load as hauling resumes.")
		return true
	if roller_jammed:
		var target2 := Vector2(-g.ship.length * 0.45, 0.0)
		if not _worker_near(target2):
			g.crew.say("Captain: The stern roller is jammed. Send a deckhand aft, then press M to clear it.")
			return false
		roller_jammed = false
		roller_bypassed = false
		roller_condition = maxf(35.0, roller_condition)
		roller_snag_timer = 0.0
		roller_snag_meter = 0.0
		roller_stress_time = 0.0
		_roller_warned = false
		g.crew.say("Deck crew clear the stern roller. The line is still worn; keep the load easy.")
		return true
	roller_bypassed = not roller_bypassed
	if roller_bypassed:
		g.crew.say("Captain: Bypass the stern roller. Watch the line\u2014bulwark chafe and snags are more likely.")
	else:
		g.crew.say("Captain: Stern roller engaged. Keep the line seated in the roller.")
	return true


func _line_load(head = null) -> float:
	## Estimate load at the stern/winch from line geometry, fish and sea state.
	var w = g.world
	var sea: float = clampf(w.waves.strength + 0.8 * absf(g.eff_tilt()), 0.0, 1.6)
	var speed: float = clampf(absf(w.speed) / maxf(w.max_speed, 1.0), 0.0, 1.0)
	var load_v: float = 0.18 + 0.34 * head_load() + 0.12 * sea
	if phase == Data.SETTING:
		load_v += 0.36 * speed
	elif phase == Data.HAULING and head != null:
		if head.get("fish", false) and not head.get("tired", false):
			load_v += 0.28 + 0.28 * Data.SPECIES.get(head.get("name", "yellowfin"), 0.5)
		if fight != null:
			load_v += 0.48 * clampf(fight.tension / 1.3, 0.0, 1.0)
	return clampf(load_v, 0.0, 1.8)


func _part_line_from_chafe() -> void:
	var lost: int = pts.size()
	g.crew.say("The chafed mainline parts under load at the stern gear! Lost %d hooks." % lost)
	var exposed: Array = claims["stern"] + claims["hauler"]
	if not g.harness:
		for sailor in exposed:
			if sailor.mode == Data.ABOARD and randf() < 0.42:
				sailor.hurt(0.10 + 0.10 * maxf(0.0, 1.0 - line_condition / 20.0), "whipped by a parted longline")
				g.crew.say("%s is struck by the whipping line." % sailor.name)
	pts = []
	phase = Data.IDLE
	stage = "off"
	auto = false
	trip_end = null
	fight = null
	gaff = null
	roller_snag_timer = 0.0
	line_strain_time = 0.0


func _buoy_line_snag_exposure() -> float:
	## 0..1 exposure when a marker buoy or a non-leading line span fouls the quarter roller.
	if phase != Data.HAULING or pts.size() < 3:
		return 0.0
	var w = g.world
	# The roller is aft; the active hauler is set on the starboard quarter.
	var roller := Vector2(-g.ship.length * 0.32, g.ship.beam * 0.50)
	var exposure := 0.0
	for index in pts.size():
		var point = pts[index]
		if index == 0 or not point.get("float", false):
			continue
		var local: Vector2 = w.deck_of(point["pos"])
		var d: float = local.distance_to(roller)
		if d < 132.0:
			exposure = maxf(exposure, clampf((132.0 - d) / 112.0, 0.0, 1.0))
	# The leading segment is intentionally attached to the winch. Other spans
	# near the roller can ride over the rail if the line and buoy sweep around.
	for index in range(2, pts.size()):
		var a: Vector2 = w.deck_of(pts[index - 1]["pos"])
		var b: Vector2 = w.deck_of(pts[index]["pos"])
		var nearest: Vector2 = Data.closest_on_seg(roller, a, b)
		var d2: float = nearest.distance_to(roller)
		if d2 < 46.0:
			exposure = maxf(exposure, clampf((46.0 - d2) / 32.0, 0.0, 1.0))
	return exposure


func _update_roller_and_line(dt: float) -> void:
	## Phase 6: line chafe, stern-roller snags/jams, and overload snap risk.
	if dt <= 0.0:
		return
	if roller_snag_timer > 0.0:
		roller_snag_timer = maxf(0.0, roller_snag_timer - dt)
		if roller_snag_timer == 0.0:
			if last_buoy_snag_kind != "":
				g.crew.say("The %s is free of the stern roller. Take the load gently." % last_buoy_snag_kind)
				last_buoy_snag_kind = ""
			else:
				g.crew.say("The line is free of the stern-gear snag. Take the load gently.")
	if (phase != Data.SETTING and phase != Data.HAULING) or pts.is_empty():
		hauler_slip = maxf(0.0, hauler_slip * exp(-2.0 * dt))
		_roller_warned = false
		_slip_warned = false
		return

	var head = pts[0]
	var line_load: float = _line_load(head)
	var state: String = roller_state()
	line_condition = maxf(0.0, line_condition - Gear.line_wear_per_second(line_load, state) * dt)
	if state == Gear.ROLLER_WORKING:
		var sea: float = clampf(g.world.waves.strength, 0.0, 1.6)
		roller_condition = maxf(0.0, roller_condition - (0.0025 + 0.0035 * line_load + 0.0018 * sea) * dt)
		var jam_threshold: float = 0.90 + 0.0025 * roller_condition
		if line_load > jam_threshold:
			roller_stress_time += (line_load - jam_threshold) * dt
		else:
			roller_stress_time = maxf(0.0, roller_stress_time - 0.8 * dt)
		if roller_condition < 35.0 and roller_stress_time > 4.0:
			roller_jammed = true
			roller_snag_timer = 0.0
			if not _roller_warned:
				g.crew.say("The stern roller has seized under load! Stop hauling and send a hand aft to clear it.")
				_roller_warned = true
			return
	else:
		roller_stress_time = maxf(0.0, roller_stress_time - 0.5 * dt)

	if not roller_jammed:
		roller_snag_meter += Gear.roller_snag_rate(line_load, state, roller_condition) * dt
		if roller_snag_meter >= 8.0:
			roller_snag_meter -= 8.0
			roller_snag_timer = randf_range(1.2, 2.8)
			line_condition = maxf(0.0, line_condition - 0.8 * (2.0 if state != Gear.ROLLER_WORKING else 1.0))
			if not _roller_warned or state != Gear.ROLLER_WORKING:
				g.crew.say("The line snags at the %s stern gear! Ease the load." % ("bypassed" if state == Gear.ROLLER_BYPASSED else "worn"))
				_roller_warned = true
			var workers: Array = claims["stern"] if phase == Data.SETTING else claims["hauler"]
			if not g.harness and line_load > 0.8:
				for sailor in workers:
					if sailor.mode == Data.ABOARD and randf() < 0.16 * minf(line_load, 1.4):
						sailor.hurt(0.04 + 0.045 * line_load, "struck by line chafe at the stern gear")
						g.crew.say("%s is struck by a whipping section of line." % sailor.name)

	# A marker buoy can foul the starboard-quarter roller and the bight of the
	# mainline can ride over the rail. This is spatially triggered, pauses the
	# winch for a short clearing interval, and can be manually cleared by a hand aft.
	var exposure: float = _buoy_line_snag_exposure() if phase == Data.HAULING else 0.0
	if exposure > 0.05 and roller_snag_timer <= 0.0 and not roller_jammed:
		buoy_snag_meter += exposure * (0.45 + 0.55 * clampf(line_load, 0.0, 1.4)) * dt
	else:
		buoy_snag_meter = maxf(0.0, buoy_snag_meter - 0.75 * dt)
	if buoy_snag_meter >= 2.0 and roller_snag_timer <= 0.0 and not roller_jammed:
		buoy_snag_meter = 0.0
		roller_snag_timer = randf_range(1.8, 3.2)
		var roller := Vector2(-g.ship.length * 0.32, g.ship.beam * 0.50)
		var float_near := false
		for p in pts:
			if p.get("float", false) and not is_same(p, pts[0]) and g.world.deck_of(p["pos"]).distance_to(roller) < 132.0:
				float_near = true
				break
		last_buoy_snag_kind = "marker buoy" if float_near else "mainline"
		line_condition = maxf(0.0, line_condition - 0.45)
		g.record_log_entry("A %s fouled the starboard stern gear; the hauler paused for clearing." % last_buoy_snag_kind)
		var cap_kind: String = last_buoy_snag_kind.substr(0, 1).to_upper() + last_buoy_snag_kind.substr(1)
		g.crew.say("A %s fouls the starboard-quarter drum roller! Ease the load while the deckhand clears it." % cap_kind)
		_roller_warned = true

	if line_condition < 18.0 and line_load > 1.12:
		line_strain_time += dt
	else:
		line_strain_time = maxf(0.0, line_strain_time - 0.9 * dt)
	if line_strain_time > 2.2:
		_part_line_from_chafe()


# ---- orders from the player
func toggle_auto() -> void:
	auto = not auto
	if auto:
		g.crew.say("Captain: Right, we fish. Crew, get to it.")
	else:
		trip_end = null
		auto_hotspot_target = null
		auto_hotspot_destination = null
		g.crew.say("Captain: Stand down once this one's finished." if stage != "off" else "Captain: Standing down.")


func begin_manual_set() -> bool:
	## Start one player-ordered longline set without enabling auto-fishing.
	## The normal line state machine still handles the ship's slow setting run,
	## automatic crew assignment, soaking, and the following haul. This is a one-shot
	## order: when the haul finishes, fishing remains stopped.
	var w = g.world
	if auto:
		g.crew.say("Captain: Stand down auto-fishing before ordering a manual set.")
		return false
	if stage != "off" or phase != Data.IDLE:
		g.crew.say("Captain: The line is already out. Finish the current operation first.")
		return false
	if g.crew.alarm_target != null or w.dock_state != null or w.rescue_to != null:
		g.crew.say("Captain: We can't set the line during docking or a rescue.")
		return false
	if w.dist() < 900.0:
		g.crew.say("Not in the harbour. Take her out first.")
		return false

	# A set run needs a straight, uninterrupted stretch of water. Discard
	# only the committed course; the player's selected depth and bait remain.
	if w.route_waypoints.size() > 0:
		w.route_waypoints.clear()
		g.record_log_entry("Manual chart route cancelled to begin a manual line set.")
	w.destination = null
	w.manual_helm = false
	_begin_set()
	if phase == Data.SETTING and stage == "set":
		g.record_log_entry("Manual line setting started. Auto-fishing remains disabled.")
		return true
	return false


func haul_now() -> void:
	if stage == "soak":
		skip = true


func adjust_slack(d: float) -> void:
	slack = clampf(snappedf(slack + d, 0.01), Data.SLACK_MIN, Data.SLACK_MAX)
	var depth_word: String = "shallow" if slack < 1.15 else ("medium" if slack < 1.35 else "deep")
	g.crew.say("Line depth setting: x%.2f (%s). Applies to hooks set from now on." % [slack, depth_word])


# ---- the particles
func _new_point(pos: Vector2, link: float) -> Dictionary:
	var taken = g.take_bait()
	return {"pos": pos, "z": 0.0, "vel": Vector2.ZERO, "vz": 0.0, "link": link,
		"float": pts.size() % FLOAT_EVERY == 0,
		"bait": taken[0], "fresh": taken[1], "bottom": false, "fish": false, "value": 0, "name": ""}


func _reverse() -> void:
	var n: int = pts.size()
	var links: Array = []
	for p in pts:
		links.append(p["link"])
	pts.reverse()
	for j in range(1, n):                      # a segment's rest length belongs to its far end
		pts[j]["link"] = links[n - j]


func head_load() -> float:
	## How taut the line is at the winch, 0..1: what the fish's pull (and a ship steaming away) feels like to the brake.
	if pts.size() < 2:
		return 0.0
	var a = pts[0]
	var b = pts[1]
	var d: float = sqrt((a["pos"] - b["pos"]).length_squared() + pow(a["z"] - b["z"], 2))
	return Data.smooth(0.80, 1.0, d / maxf(b["link"], 1.0))


func hook_depth(p) -> float:
	return p["z"] * Data.DEPTH_M


func _inv_mass(i: int, p, hauling: bool) -> float:
	if i == 0 and hauling:
		return 0.0                              # the winch holds the head
	if p["float"]:
		return 0.5 if hauling else 0.0          # floats are dragged in with the line, but ride the surface otherwise
	return 1.0


func _physics(dt: float) -> void:
	var w = g.world
	var n: int = pts.size()
	if n == 0 or dt <= 0.0:
		return
	var hauling: bool = phase == Data.HAULING
	var sc: float = w.scale
	var old_pos := PackedVector2Array()
	var old_z := PackedFloat32Array()
	old_pos.resize(n)
	old_z.resize(n)
	for i in n:
		var p = pts[i]
		old_pos[i] = p["pos"]
		old_z[i] = p["z"]
		if i == 0 and hauling:
			p["pos"] += w.current(0.0) * dt * 0.3
			p["vel"] = Vector2.ZERO
			p["vz"] = 0.0
			continue
		if p["float"] and not hauling:
			p["pos"] += w.current(0.0) * dt
			p["z"] = 0.0
			p["vz"] = 0.0
			p["vel"] = Vector2.ZERO
			continue
		var target: Vector2 = w.current(p["z"] * Data.DEPTH_M)
		var vz_push := 0.0
		if p["fish"] and not p.get("tired", false):      # a hooked fish swims off and dives, and the line feels it
			var sp: float = Data.SPECIES.get(p["name"], 0.5)
			p["sw"] = p.get("sw", randf_range(0.0, TAU)) + randfn(0.0, 1.2) * sqrt(dt)
			target += Vector2.RIGHT.rotated(p["sw"]) * (25.0 + 55.0 * sp)
			vz_push = 25.0 * sin(w.time * 0.9 + p["sw"] * 2.0)
		p["vel"] = p["vel"].lerp(target, 1.0 - exp(-1.6 * dt))
		if p["float"]:
			p["vz"] = 0.0
		else:
			p["vz"] += (150.0 * (1.15 if p["fish"] else 1.0) + vz_push) * dt
			p["vz"] *= exp(-3.2 * dt)
		p["pos"] += p["vel"] * dt
		p["z"] += p["vz"] * dt

	var collided := PackedByteArray()
	collided.resize(n)
	for _pass in 6:                                 # rope: it can go slack but never stretch
		for i in range(1, n):
			var a = pts[i - 1]
			var b = pts[i]
			var ia: float = _inv_mass(i - 1, a, hauling)
			var ib: float = _inv_mass(i, b, hauling)
			var tot: float = ia + ib
			if tot <= 0.0:
				continue
			var dp: Vector2 = b["pos"] - a["pos"]
			var dz: float = b["z"] - a["z"]
			var d: float = sqrt(dp.length_squared() + dz * dz)
			var rest: float = b["link"]
			if d <= rest or d < 1e-6:
				continue
			var k: float = (d - rest) / d / tot
			a["pos"] += dp * (k * ia)
			a["z"] += dz * (k * ia)
			b["pos"] -= dp * (k * ib)
			b["z"] -= dz * (k * ib)
		# Surface gear cannot pass through the coast, reef, hull, or a deployed
		# rescue boat. Leave point zero anchored at the winch/stern connection.
		for i in n:
			var p = pts[i]
			if i > 0:
				var radius: float = 27.0 if p["float"] else 8.0
				var res = w.collide_longline_point(p["pos"], radius, false, p["z"] * Data.DEPTH_M)
				if res[1]:
					p["pos"] = res[0]
					collided[i] = 1
			# Clamp in the same pass; the rope loop is the only place this runs.
			if p["float"] or p["z"] < 0.0:
				p["z"] = 0.0
	# Point contacts alone are insufficient for a 260-unit rope segment: a
	# long edge could straddle a narrow reef/beach without any particle landing
	# inside it. Sweep segment interiors after constraint solving and move the
	# adjacent particles clear on contact. Keep the stern attachment anchored.
	for i in range(1, n):
		var a = pts[i - 1]
		var b = pts[i]
		var seg_radius: float = 20.0 if (a["float"] or b["float"]) else 6.0
		var depth_m: float = (float(a["z"]) + float(b["z"])) * 0.5 * Data.DEPTH_M
		var seg = w.collide_longline_segment(a["pos"], b["pos"], seg_radius, i == 1, depth_m)
		if seg[2]:
			var shift: Vector2 = seg[0] - seg[1]
			if i == 1:
				b["pos"] += shift
			else:
				a["pos"] -= shift * 0.5
				b["pos"] += shift * 0.5
			collided[i - 1] = 1
			collided[i] = 1
	for i in n:
		var p = pts[i]
		var seabed: float = w.bottom_m(p["pos"].distance_to(Data.HARBOUR) / sc) / Data.DEPTH_M      # the seabed stops the hooks
		p["bottom"] = (not p["float"]) and p["z"] >= seabed
		if p["bottom"]:
			p["z"] = seabed
		var kin: bool = (i == 0 and hauling) or (p["float"] and not hauling)
		if kin:
			continue
		var v := Vector2((p["pos"].x - old_pos[i].x) / dt, (p["pos"].y - old_pos[i].y) / dt)
		v = v.limit_length(400.0)
		p["vel"] = Vector2.ZERO if collided[i] == 1 else v
		p["vz"] = clampf((p["z"] - old_z[i]) / dt, -200.0, 200.0)


# ---- line phases
func _begin_set() -> void:
	var w = g.world
	laid_wait = 0.0
	auto_hotspot_target = null
	auto_hotspot_destination = null
	if w.dist() < 900.0:
		g.crew.say("Not in the harbour. Take her out first.")
		auto = false
		stage = "off"
		return
	if auto:                                       # the crew pick a depth for the hour and the bait they have most of
		slack = 1.35 if w.daylight() < 0.4 else 1.2
		g.auto_bait()
	pts = []
	landed = 0
	gaff = null
	phase = Data.SETTING
	stage = "set"
	var set_dir: float = w.waves.base_angle if auto else w.heading
	w.destination = w.ship_pos + Vector2.RIGHT.rotated(set_dir) * 40000.0
	w.ap_t = 0.0
	g.crew.say("Captain: Setting the line. Hands to the stern.")


func _end_setting(msg: String) -> void:
	if pts.is_empty():
		phase = Data.IDLE
		g.crew.say("Nothing was set.")
		return
	pts[-1]["float"] = true                        # the end of the line carries a buoy
	phase = Data.SOAKING
	soak_time = 0.0
	g.crew.say(msg)


func _begin_haul() -> void:
	var hp: Vector2 = _haul_world()
	if auto and pts.size() > 1:
		var run: Vector2 = pts[-1]["pos"] - pts[0]["pos"]
		if run.dot(Vector2.RIGHT.rotated(g.world.waves.base_angle)) > 0.0:
			_reverse()
	elif pts.size() > 1 and hp.distance_to(pts[-1]["pos"]) < hp.distance_to(pts[0]["pos"]):
		_reverse()
	engaged = false
	fight = null
	gaff = null
	phase = Data.HAULING
	stage = "haul"
	g.crew.say("Captain: Hauling. Bring her round to the buoy.")


func _hotspot_script():
	return load("res://sim/hotspot.gd")


func _best_detected_hotspot():
	## Return a live, strong hotspot seen confidently by an active main-deck lookout.
	var w = g.world
	if w.hotspots.is_empty():
		return null
	var lookouts: Array = []
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.level == Data.MAIN and s.ladder == null and s.health > 0.0:
			lookouts.append(s)
	return _hotspot_script().select_detected_hotspot(lookouts, w.hotspots)


func _route_to_hotspot(spot, announce: bool = true) -> void:
	## Steer toward the crew's plotted school position, including DR error.
	var w = g.world
	var target := Vector2(_hotspot_script().estimated_hotspot_destination(spot.pos(), w.position_error))
	auto_hotspot_target = spot
	auto_hotspot_destination = Vector2(target)
	w.set_destination(target)
	if announce:
		g.crew.say("Captain: The lookout has found birds. Let's work that water.")


func _route_to_best_hotspot_or_grounds(announce: bool = true):
	## Prefer a crew-detected school, otherwise use the established grounds route.
	var spot = _best_detected_hotspot()
	if spot == null:
		auto_hotspot_target = null
		auto_hotspot_destination = null
		g.world.set_destination(g.world.fishing_ground())
		if announce:
			g.crew.say("Captain: Heading for the fishing grounds.")
		return null
	_route_to_hotspot(spot, announce)
	return spot


func _auto_hotspot_is_live() -> bool:
	## Do not continue pursuing an expired or no-longer-productive school.
	var target = auto_hotspot_target
	if target == null:
		return false
	var found := false
	for spot in g.world.hotspots:
		if is_same(spot, target):
			found = true
			break
	if not found:
		return false
	var strength = target.get("strength_now")
	if strength == null:
		strength = 0.0
	return float(strength) > _hotspot_script().AUTO_HUNT_MIN_STRENGTH


func _trip_over() -> bool:
	## At the end of a haul on a multi-day trip: is it time to go home? (Says why, once.)
	var w = g.world
	# The passage home is part of the trip: start for home early enough to be alongside by trip_end.
	if w.time + w.dist() * Data.PASSAGE_S_PER_UNIT >= trip_end:
		g.crew.say("Captain: That's the time. Home we go.")
	elif g.fuel < w.dist() * 0.024 * 1.3 + 120.0:
		g.crew.say("Captain: Fuel's getting low. Back to the quay.")
	elif g.bait_total() < max_points:
		g.crew.say("Captain: The bait's about gone. Time to head in.")
	elif g.hold.size() > 0 and g.ice < 0.15 * Data.ICE_CAP:
		g.crew.say("Captain: The ice is nearly gone. In we go, before the catch spoils.")
	else:
		return false
	return true


func trip_hud() -> String:
	## 'TRIP 1.4/3d' while a captain-ordered trip is running, else ''.
	if trip_end == null:
		return ""
	var day: float = clampf((g.world.time - trip_start) / Data.DAY_LEN, 0.0, float(trip_days))
	return "TRIP %.1f/%dd" % [day, trip_days]


func _crew_short(dt: float) -> void:
	## A set or haul that nobody can work is cut away after 90 s, and with fewer than three hands
	## aboard the captain turns for home, so a trip that has lost its crew still gets back.
	var stuck: bool = (phase == Data.SETTING and power("stern") <= 0.0) or (phase == Data.HAULING and power("hauler") <= 0.0 and not engaged)
	if not stuck:
		_short_t = 0.0
		return
	_short_t += maxf(0.0, dt)
	if _short_t < 90.0:
		return
	_short_t = 0.0
	var hands: int = 0
	for s in g.sailors:
		if s.mode == Data.ABOARD:
			hands += 1
	g.crew.say("Captain: Not enough hands to work the line. Cutting it away.")
	g.record_log_entry("Longline cut away: too few hands to set or haul.")
	pts = []
	phase = Data.IDLE
	gaff = null
	fight = null
	engaged = false
	g.world.hold = false
	if hands < 3:
		trip_end = g.world.time


func _overdue_haul() -> void:
	## Long-trip rule: a worn-out crew can take a day over one line. Once the haul has run HAUL_GRACE_S past the
	## time to turn for home, the captain cuts away the rest; stage "haul" then ends as after any haul.
	if stage != "haul" or phase != Data.HAULING or trip_end == null or pts.is_empty():
		return
	if g.world.time + g.world.dist() * Data.PASSAGE_S_PER_UNIT < trip_end + Data.HAUL_GRACE_S:
		return
	g.crew.say("Captain: We can't stay for the rest of it. Cut the line away, we're going home.")
	g.record_log_entry("Longline cut away: %d hooks left behind, time to turn for home." % pts.size())
	pts = []
	phase = Data.IDLE
	gaff = null
	fight = null
	engaged = false
	g.world.hold = false


func laid_up_count() -> int:
	var n: int = 0
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.relieved:
			n += 1
	return n


func _nobody_fit_check() -> void:
	## Long-trip rule: no fit hand and no laid-up hand healthy enough to work the line: she goes home now.
	if not auto or stage == "off" or stage == "travel" or stage == "return":
		return
	if fit_count() > 0:
		return
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.role != Data.CAPTAIN and s.health >= 0.25:
			return
	trip_end = g.world.time
	pts = []
	phase = Data.IDLE
	gaff = null
	fight = null
	engaged = false
	stage = "off"
	g.crew.say("Captain: Nobody's fit for the line. We're going home.")


func _auto(dt: float) -> void:
	var w = g.world
	if g.crew.alarm_target != null:        # man overboard: nothing else matters until he's out
		return
	# Long-trip rule (D): a living man in the water is recovered before she goes anywhere, whatever the stage.
	var swimmer = null
	for s in g.sailors:
		if s.mode == Data.SWIMMING:
			swimmer = s
			break
	if swimmer != null:
		var noticers: Array = []
		for s in g.sailors:
			if s.mode == Data.ABOARD and s.role != Data.CAPTAIN and s.level == Data.MAIN:
				noticers.append(s)
		if not noticers.is_empty():
			g.crew._raise_mob_alarm(swimmer, noticers)
		return
	_crew_short(dt)
	_nobody_fit_check()
	_overdue_haul()
	w.cruise = 0.5 if stage == "set" else 0.9
	# Seamanship: while the line soaks or she waits between sets, she heads into the sea (see world._autopilot).
	if "seaman_heading" in w:
		w.seaman_heading = fposmod(w.waves.base_angle + PI, TAU) if (auto and (stage == "soak" or stage == "off" or (stage == "haul" and fight == null and gaff == null))) else null
	if stage != "set":
		w.hold = false
	if not auto and trip_end != null:
		trip_end = null                    # however fishing stopped (fuel, dock cancelled, stand down), the trip is over
	if stage == "off":
		if not auto:
			return
		if w.on_grounds() and laid_up_count() >= 2 and laid_wait < 300.0:
			# Long-trip rule: with two or more laid up the captain waits up to 12 game hours (300 s) before a set.
			if laid_wait <= 0.0:
				g.crew.say("Captain: Two men are laid up. We wait for them to rest before the next set.")
			laid_wait += maxf(0.0, dt)
			return
		if storm_wait and w.waves.strength < Data.STORM_OVER:
			storm_wait = false
		elif w.on_grounds() and not storm_wait and w.waves.strength > Data.STORM_SEA:
			storm_wait = true
			g.crew.say("Captain: Too much sea to set. We'll lie head to it till it eases.")
		if storm_wait and w.on_grounds() and not (trip_end != null and w.time + w.dist() * Data.PASSAGE_S_PER_UNIT >= trip_end):
			return
		if trip_end != null and w.time >= trip_end and w.dist() >= 900.0:
			g.crew.say("Captain: That's the time. Home we go.")          # the clock ran out between lines
			stage = "return"
			dock_started = false
			return
		if w.dist() < Data.NEAR_HARBOUR:
			if not g.fuel_ok_for_trip():
				g.crew.say("Captain: Not enough fuel for the grounds and back. Standing down.")
				auto = false
				auto_hotspot_target = null
				auto_hotspot_destination = null
				return
			stage = "travel"
			retries = 0
			_route_to_best_hotspot_or_grounds()
		else:
			# Offshore but not on the grounds (the passage was interrupted): steam on to them first.
			# On the grounds, hunt a confident lookout contact before starting another set. A nearby
			# school does not require needless manoeuvring; the set is long enough to work water close by.
			var spot = _best_detected_hotspot()
			if spot != null:
				var target := Vector2(_hotspot_script().estimated_hotspot_destination(spot.pos(), w.position_error))
				if w.ship_pos.distance_to(target) > maxf(w.arrive * 1.5, 650.0):
					stage = "travel"
					retries = 0
					_route_to_hotspot(spot)
				else:
					_begin_set()
			elif not w.on_grounds():
				auto_hotspot_target = null
				auto_hotspot_destination = null
				stage = "travel"
				retries = 0
				w.set_destination(w.fishing_ground())
				g.crew.say("Captain: Heading for the fishing grounds.")
			else:
				auto_hotspot_target = null
				auto_hotspot_destination = null
				_begin_set()
	elif stage == "travel":
		if not auto:
			stage = "off"
			auto_hotspot_target = null
			auto_hotspot_destination = null
			w.destination = null
		elif g.fuel < w.dist() * 0.024 * 1.3 + 40.0:
			g.crew.say("Captain: Fuel's getting low. Back to the quay.")
			w.destination = null
			auto_hotspot_target = null
			auto_hotspot_destination = null
			stage = "return"
			dock_started = false
		elif auto_hotspot_target != null and not _auto_hotspot_is_live():
			# The school expired or weakened below the useful threshold while
			# under way. Retarget another currently detected school, or resume
			# the normal grounds route; never chase an obsolete coordinate.
			var replacement = _best_detected_hotspot()
			if replacement != null:
				_route_to_hotspot(replacement)
			else:
				auto_hotspot_target = null
				auto_hotspot_destination = null
				w.set_destination(w.fishing_ground())
				g.crew.say("Captain: That school has faded. We'll search the usual grounds.")
		elif w.destination == null:
			if auto_hotspot_target != null and _auto_hotspot_is_live():
				var target2 = auto_hotspot_destination
				if target2 != null and w.ship_pos.distance_to(target2) <= maxf(w.arrive * 1.5, 650.0):
					_begin_set()
				elif target2 != null:
					# A diversion cleared the destination before arrival; resume
					# the stored plot rather than setting far away from the school.
					w.set_destination(target2)
				else:
					_route_to_hotspot(auto_hotspot_target, false)
			elif w.on_grounds():
				_begin_set()
			elif retries < 4:                  # e.g. we stopped for a man overboard: carry on
				retries += 1
				w.set_destination(w.fishing_ground())
			else:
				g.crew.say("Captain: Can't make the grounds from here. Standing down.")
				auto = false
				stage = "off"
				auto_hotspot_target = null
				auto_hotspot_destination = null
	elif stage == "set":
		if phase != Data.SETTING:
			w.hold = false
			w.destination = null
			stage = "soak" if pts.size() > 0 else "off"
			stage_t = 0.0
			if pts.size() > 0:
				g.crew.say("Captain: Line's out. We wait.")
		else:
			w.hold = power("stern") <= 0.0        # don't move off until someone is on the roller
			if w.destination == null:
				w.destination = w.ship_pos + Vector2.RIGHT.rotated(w.heading) * 40000.0
	elif stage == "soak":
		stage_t += dt
		w.destination = null
		if stage_t >= soak_goal or skip:
			skip = false
			_begin_haul()
	elif stage == "haul":
		if phase == Data.IDLE:
			w.destination = null
			if auto and trip_end != null:
				# A multi-day trip: set again out here and keep the catch in the ice hold, until time, fuel, bait or ice say go home.
				if _trip_over():
					stage = "return"
					dock_started = false
				else:
					stage = "off"
			elif auto and (g.hold.size() > 0 or g.items.size() > 0 or g.table.raw.size() > 0 or landed > 0):
				stage = "return"                  # a catch to sell: back to the quay
				dock_started = false
			else:
				stage = "off"
		elif pts.size() > 0:
			var head: Vector2 = pts[0]["pos"]
			var haul_offset: Vector2 = Vector2(-g.ship.length * 0.32, g.ship.beam * 0.5).rotated(w.heading)
			# destination is the ship centre; targeting the underwater hook
			# directly leaves the hauler station permanently offset from it.
			var station_gap: float = _haul_world().distance_to(head)
			if station_gap > 320.0:
				w.destination = head - haul_offset
			else:
				w.destination = null
	elif stage == "return":
		var busy: bool = g.items.size() > 0 or g.table.raw.size() > 0
		if not busy:
			for s in g.sailors:
				if s.carry:
					busy = true
					break
		if not auto:
			stage = "off"
		elif not dock_started:
			if not busy:                                              # get the catch below first
				dock_started = g.begin_autodock()
				if not dock_started:
					stage = "off"
		elif w.dock_result == "arrived" and g.arrival_done:           # alongside, sold and paid
			stage = "off"
			dock_started = false
			if trip_end != null:
				auto = false
				trip_end = null
				g.crew.say("Captain: That's the trip done. Sold up and paid.")
				g.record_log_entry("Trip complete: back alongside, catch sold, crew paid.")
			else:
				g.crew.say("Captain: Sold up and paid. Back out we go.")
		elif w.dock_state == null and w.dock_result != "arrived":     # the approach broke off
			# Long-trip rule (F): she always comes home, so the autodock is tried again rather than standing down.
			dock_started = false
			g.crew.say("Captain: The approach broke off. We'll try the quay again.")


func update(dt: float, keys: Dictionary) -> void:
	for k in claims:
		var lst: Array = claims[k]
		for j in range(lst.size() - 1, -1, -1):
			if lst[j].mode != Data.ABOARD:
				lst.remove_at(j)
	_auto(dt)
	_update_roller_and_line(dt)
	if phase == Data.SETTING:
		_tick_setting()
	elif phase == Data.SOAKING:
		_tick_soaking(dt)
	elif phase == Data.HAULING:
		_tick_hauling(dt, keys)
	if phase != Data.IDLE:
		_physics(dt)


func _stern_world() -> Vector2:
	return g.world.world_of(Vector2(-g.ship.length * 0.5, 0.0))


func _haul_world() -> Vector2:
	return g.world.world_of(Vector2(g.ship.length * -0.32, g.ship.beam * 0.5))


func _tick_setting() -> void:
	if roller_jammed or roller_snag_timer > 0.0:
		return
	var stern: Vector2 = _stern_world()
	var gap: float = spacing
	if pts.size() > 0:
		gap = stern.distance_to(pts[-1]["pos"])
		if gap > spacing * 3.5:
			_end_setting("Nobody on the roller. The line ends here.")
			return
	if power("stern") <= 0.0 or g.world.speed < 40.0:
		return
	if pts.is_empty() or gap >= spacing:
		pts.append(_new_point(stern, maxf(gap, spacing) * slack))
		if pts.size() >= max_points:
			_end_setting("Line set, %d hooks." % pts.size())


# ---- ecology: what bites depends on how deep the hook hangs, the water there, the hour and the bait
func bite_weights(p, hd: float) -> Array:
	var w = g.world
	var dm: float = hook_depth(p)
	var temp: float = w.temp_at(dm, hd)
	var night: float = 1.0 - w.daylight()
	var bottom: float = w.bottom_m(hd)
	var result: Array = []
	for entry in FISH:
		var sp_name: String = entry[0]
		var e = Data.ECO[sp_name]
		var dpt: float = e[0]
		var dsd: float = e[1]
		var tm: float = e[2]
		var ts: float = e[3]
		var dg: float = e[4]
		var ng: float = e[5]
		var hab = Data.HABITAT[sp_name]
		var s: float = exp(-0.5 * pow((dm - dpt) / dsd, 2)) * exp(-0.5 * pow((temp - tm) / ts, 2))
		s *= lerpf(dg, ng, night) * Data.smooth(hab[0], hab[1], bottom)
		var aff: float = 0.25
		if p["bait"]:
			aff = Data.BAIT_AFF[sp_name].get(p["bait"], 0.25)
		var base_weight: float = s * aff * (0.35 + 0.65 * p["fresh"])
		# Hotspots modulate the existing species/ecology/bait result; they
		# do not bypass it or stack multiple schools without a bound.
		var mult: float = 1.0
		if not w.hotspots.is_empty():
			mult = _hotspot_script().hotspot_multiplier(w.hotspots, p["pos"], sp_name)
		result.append(base_weight * mult)
	return result


func _tick_soaking(dt: float) -> void:
	soak_time += dt
	var w = g.world
	for p in pts:
		if p["bait"]:
			p["fresh"] = maxf(0.0, p["fresh"] - 0.0012 * dt)       # bait washes out in the water
		if p["fish"] or p["float"] or p["bottom"]:
			continue
		var hd: float = p["pos"].distance_to(Data.HARBOUR) / w.scale
		var mult: float = 1.6 if hd >= 5000.0 else (0.5 if hd >= 900.0 else 0.0)
		if mult <= 0.0:
			continue
		var weights: Array = bite_weights(p, hd)
		var tot := 0.0
		for x in weights:
			tot += x
		if tot > 0.0 and randf() < bite_rate * mult * g.weather.bite_mod() * tot / NORM * dt:
			var pick = Data.choices(FISH, weights)
			p["fish"] = true
			p["value"] = pick[1]
			p["name"] = pick[0]
			p["bite"] = w.time
			p["bait"] = null


func _finish_head() -> void:
	pts.pop_front()
	engaged = false
	fight = null
	gaff = null


func _land(head, gaffed: float) -> void:
	var m: Dictionary = g.ship.markers
	var fish: Catch = Catch.landed(head["name"], head["value"], g.world.time - head.get("bite", g.world.time),
		head.get("fought", 0.0), head.get("rough", 0.0), gaffed, g.gaffs <= 0)
	g.items.append(FishItem.new(m["landing"] + Vector2(randf_range(-25.0, 25.0), randf_range(-15.0, 15.0)), fish))
	g.splash_blood(m["landing"], 4)
	g.patches.append(Patch.new(m["haul_station"] + Vector2(randf_range(-70.0, 70.0), randf_range(-70.0, -10.0)), "slime"))
	landed += 1
	if head["value"] >= 5000:
		g.crew.say("A %s comes over the rail!" % head["name"])


func _working_hauler() -> Array:
	var hands: Array = []
	for s in claims["hauler"]:
		if s.working and s.mode == Data.ABOARD:
			hands.append(s)
	return hands


func _tick_gaff(dt: float, keys: Dictionary, head, hands: Array):
	## A tired fish alongside: get the gaff or tail rope into it and heave it over the roller. It thrashes, the ship
	## rolls, and a hand can be struck. Returns null, "landed" or "lost".
	var w = g.world
	var gf = gaff
	var sp: float = Data.SPECIES.get(head["name"], 0.5)
	if hands.is_empty():
		return null                                        # nobody on the rail: the fish just lies there
	var skill := 0.0
	for s in hands:
		skill += s.skill
	skill /= hands.size()
	var sea: float = clampf(w.waves.strength + 1.2 * g.eff_tilt(), 0.0, 1.6)
	gf["t"] += dt
	gf["manual"] = bool(keys.get("space", false))
	if gf["thrash"] > 0.0:                                 # it throws itself about and gains back what we won
		gf["thrash"] -= dt
		gf["prog"] -= 0.11 * gf["power"] * dt
	else:
		var tool_mult: float = 1.0 if g.gaffs > 0 else 0.55        # no gaff left: a tail rope and bare hands
		var rate: float = (0.10 + 0.22 * skill) * tool_mult * (0.6 + 0.5 * mini(hands.size(), 2)) / (0.5 + 1.2 * sp)
		if gf["manual"]:
			rate *= 1.6
		gf["prog"] += rate * dt
		gf["next"] -= dt
		if gf["next"] <= 0.0:
			gf["thrash"] = randf_range(0.7, 1.4)
			gf["power"] = sp * randf_range(0.7, 1.3) * (1.0 + 0.6 * sea)
			gf["next"] = randf_range(1.6, 3.2)
			g.splash_blood(g.ship.markers["landing"], 2)
			var p_hit: float = clampf(0.30 * gf["power"] * (1.15 - skill) * (1.0 if g.gaffs > 0 else 1.5), 0.0, 0.85)
			if randf() < p_hit:
				# Long-trip rule: the strike falls on the hands by health, so the same man is not always the one hit.
				var weights: Array = []
				for hs in hands:
					weights.append(maxf(0.05, hs.health))
				var v = Data.choices(hands, weights)
				v.hurt_fish(0.05 + 0.18 * gf["power"], "struck by a thrashing %s" % head["name"])
				g.crew.say("%s is struck by the thrashing %s!" % [v.name, head["name"]])
	gf["prog"] = clampf(gf["prog"], -0.3, 1.0)
	if gf["prog"] >= 1.0:
		return "landed"
	if gf["prog"] <= -0.25 or gf["t"] > 30.0:
		return "lost"
	return null


func _tick_hauling(dt: float, keys: Dictionary) -> void:
	if pts.is_empty():
		phase = Data.IDLE
		gaff = null
		g.crew.say("Haul complete: %d fish landed. Get them stowed." % landed)
		g.crew.headcount()
		return
	var hp: Vector2 = _haul_world()
	var head = pts[0]
	var dist: float = hp.distance_to(head["pos"])
	if dist <= reach:
		engaged = true
	if engaged and dist > snap:
		g.crew.say("The line parted! Lost %d hooks." % pts.size())
		pts = []
		phase = Data.IDLE
		gaff = null
		return
	if not g.engine_running() or not g.engine_ok:
		if not g.hauler_engine_warned:
			g.crew.say("The hauler belt is slack; the main engine is stopped.")
			g.hauler_engine_warned = true
		return
	g.hauler_engine_warned = false
	if roller_jammed:
		if not _roller_warned:
			g.crew.say("The seized stern roller is holding the line. Clear the jam before hauling can continue.")
			_roller_warned = true
		return
	if roller_snag_timer > 0.0:
		return
	var crew_power: float = power("hauler")
	var base_power: float = crew_power * clampf(g.engine_power, 0.0, 1.0)
	var line_load: float = _line_load(head)
	var working_hands: int = _working_hauler().size()
	var requested_slip: float = Gear.calculate_hauler_slip(line_load, g.engine_power, working_hands, hauler_drum_condition)
	hauler_slip = lerpf(hauler_slip, requested_slip, 1.0 - exp(-3.2 * dt))
	# Repeated slipping heats/glazes the friction drum and reduces its available bite.
	if hauler_slip > 0.42:
		hauler_drum_condition = maxf(35.0, hauler_drum_condition - (0.012 + hauler_slip * 0.028) * dt)
		if not _slip_warned:
			g.crew.say("The hauler friction drum is slipping under load. Reduce strain or improve engine power.")
			_slip_warned = true
	elif hauler_slip < 0.18:
		_slip_warned = false
		hauler_drum_condition = minf(100.0, hauler_drum_condition + 0.004 * dt)
	var pw: float = base_power * (1.0 - 0.72 * hauler_slip)
	if pw <= 0.0 or dist > reach:
		return
	if head["fish"] and not head.get("tired", false) and dist <= fight_range:
		if fight == null or not is_same(fight.hook, head):      # the fish is alongside and fights the winch
			fight = Fight.new(head)
			if head["value"] >= 5000:
				g.crew.say("A %s on the line! Mind the brake." % head["name"])
		var hands: Array = _working_hauler()
		var skill := 0.0
		for s in hands:
			skill += s.skill
		skill /= maxf(float(hands.size()), 1.0)
		var f = fight
		head["z"] = maxf(0.0, head["z"] - 40.0 * dt)                   # it is coming up as it tires
		var res = f.update(dt, g.world, skill, keys, head_load())
		if res == "tired":
			head["tired"] = true
			head["fought"] = f.time
			head["rough"] = f.rough / maxf(f.time, 1.0)
			fight = null
		elif res == "escaped":
			g.crew.say("The %s threw the hook." % head["name"])
			head["fish"] = false
			fight = null
		elif res == "snood":
			g.crew.say("The snood parted. We lost the %s." % head["name"])
			head["fish"] = false
			fight = null
		elif res == "parted":
			g.crew.say("The mainline parted under the strain! Lost %d hooks." % pts.size())
			pts = []
			fight = null
			phase = Data.IDLE
		return
	if head["bottom"] and not head.get("snagchk", false):       # a hook lying on the seabed may foul
		head["snagchk"] = true
		if randf() < 0.12:
			g.crew.say("A hook fouled the bottom and was lost.")
			_finish_head()
			return
	var v: Vector2 = hp - head["pos"]
	var step: float = haul_speed * pw * dt
	if v.length() <= step:
		head["pos"] = hp
	else:
		head["pos"] = head["pos"] + v.normalized() * step
	head["z"] = maxf(0.0, head["z"] - 150.0 * pw * dt)            # the winch lifts it as well as drawing it in
	if head["pos"].distance_to(hp) < 50.0 and head["z"] < 25.0:
		if head["fish"]:
			if gaff == null or not is_same(gaff["hook"], head):     # at the rail: gaff it
				gaff = {"hook": head, "prog": 0.12, "t": 0.0, "thrash": 0.0, "power": 0.0,
					"next": randf_range(1.0, 2.2), "manual": false}
				if g.gaffs > 0:
					g.crew.say("The %s is alongside. Gaff!" % head["name"])
				else:
					g.crew.say("The %s is alongside and there's no gaff! Tail rope!" % head["name"])
			head["pos"] = Vector2(hp)
			var res2 = _tick_gaff(dt, keys, head, _working_hauler())
			if res2 == "landed":
				_land(head, gaff["t"])
				_finish_head()
			elif res2 == "lost":
				g.crew.say("The %s tore free of the gaff and slid away." % head["name"])
				_finish_head()
			return
		_finish_head()


func status_text() -> String:
	var n: int = pts.size()
	var busy := ""
	if fight != null:
		busy = " - fighting a %s" % fight.name
	elif gaff != null and pts.size() > 0 and is_same(pts[0], gaff["hook"]):
		busy = " - gaffing a %s" % gaff["hook"]["name"]
	var base: String
	if phase == Data.IDLE:
		base = "Line: out of the water"
	elif phase == Data.SETTING:
		base = "Line: being set, %d hooks" % n
	elif phase == Data.SOAKING:
		base = "Line: soaking %ds, %d hooks" % [int(soak_time), n]
	else:
		base = "Line: hauling, %d hooks left%s" % [n, busy]
	var roller: String = "JAM" if roller_jammed else ("BYPASS" if roller_bypassed else "OK")
	var stage_text: String = (" (%s)" % stage) if stage != "off" else ""
	return "%s | Auto: %s%s | Roller %s %d%% | Line %d%% | Drum slip %d%%" % [
		base, "ON" if auto else "off", stage_text,
		roller, roundi(roller_condition), roundi(line_condition), roundi(100.0 * hauler_slip)]


func end_buoys() -> Array:
	if pts.is_empty():
		return []
	return [pts[0]["pos"], pts[-1]["pos"]]
