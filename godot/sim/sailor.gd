class_name Sailor
## Port of class Sailor in fishing_sim/core/game.py (lines 5398-6684, no draw code) and the
## sailor_motion.py helpers that Sailor calls (static functions at the bottom of this file).
## Names match the Python. Simulation only: no nodes, no drawing, runs headless.
## Left out (per docs/godot-porting.md): rescue launch (boat_launch), crew conversations and
## gathering (social, gather, conversation_hold), gut book, radio duty beyond the g.radio_operator checks.
extends RefCounted

const DECK_PX_PER_METRE := 75.0
const VIEW_HALF_ANGLE := 55.0 * PI / 180.0      # 110-degree forward field of view
const VISIBILITY_UNITS_PER_KM := 100.0
const CLIMB_TIME := 1.3
const LINE_RANGE := 330.0

# --- sailor_motion.py: BALANCE (copied exactly)
const BALANCE := {
	"max_speed": 1.4, "accel": 3.0, "decel": 4.5, "turn_rate": 5.0, "radius": 0.35,
	"arrive_radius": 0.8, "brace_speed_cut": 0.6,
	"brace_walk_roll_deg": 6.0, "grab_rail_roll_deg": 10.0, "grab_rail_flooding": 0.4,
	"brace_walk_target": 0.5, "brace_rise_per_s": 3.0, "brace_fall_per_s": 2.0,
	"separation_gain": 10.0,
	"push_damping": 6.0,
	"waypoint_radius": 0.4, "block_repath_s": 1.5, "repath_min_interval_s": 0.5,
	"stagger_roll_rate_deg_s": 8.0, "stagger_gain": 0.02, "stagger_cap": 0.6,
	"anim_blend_s": 0.2, "conversation_radius": 3.0, "gather_stop_m": 1.2,
	"queue_spacing": 0.15,
}

# Animation states (B5)
const IDLE_SWAY := "idle_sway"
const WALK := "walk"
const BRACE_WALK := "brace_walk"
const BRACE_HOLD := "brace_hold"
const WORK_CROUCH := "work_crouch"
const STAND_WATCH := "stand_watch"
const CROUCH_TASKS := ["bail", "stow", "clear_gear", "clear-gear"]
const WATCH_TASKS := ["helm", "lookout", "radio", "post"]

# Brace modes (B4)
const BRACE_NONE := "none"
const BRACE_WALK_MODE := "brace_walk"
const BRACE_GRAB := "grab_rail"

# Public fields read by other workers (see the brief); the rest mirror the Python attributes.
var gut_spot = null              # school this man thinks he sees (Orders.update writes it)
var gut_confidence: float = 0.0
var g                                   # Game, untyped
var name := ""
var role: int = Data.DECKHAND
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var scale := 2.2
var radius := 0.0                       # for walls
var body_r := 0.0                       # personal space, for other sailors
var mode: int = Data.ABOARD
var keep_ashore := false
var shore_since := 0.0
var wheelhouse_exit_elapsed := 0.0
var wheelhouse_exit_attempts := 0
var selected := false
var target := Vector2.ZERO
var has_target := false
var order_hold := 0.0
var ordering := false
var fatigue := 0.1
var morale := 0.7
var breath := 1.0
var task := "idle"
var duty := ""
var working := false
var grip_mult := 1.0
var facing := 0.0
var phase := 0.0
var flail := 0.0
var time := 0.0
var think_t := 0.0
var spot_off := Vector2.ZERO
var wander_t := 0.0
var loiter = null
var brace := 0.0
var brace_mode := BRACE_NONE
var rail_goal = null
var anim := IDLE_SWAY
var anim_prev := IDLE_SWAY
var anim_t := 1.0
var lean_deg := 0.0
var rescue_target = null
var rescue_t := 0.0
var clean_patch = null                  # patch he is cleaning
var social_cd := 0.0                    # seconds before he may look for a chat again
var chat_partner = null                 # crewmate he is talking to
var chat_t := 0.0
var carry: Array = []                   # fish in hand
var item = null                         # fish being fetched
var dress_fish = null                   # the fish he is cutting
var hatch_idx = null                    # hold hatch he is carrying a dressed fish to
var deck_action = null                  # timed hatch, hose, or ice-trimming action
var auto_close_hatch = null             # AI hatch opened for a level transition
var hatch_order = null                  # queued context-menu order: {key, open, level, pos}
var gear_order = null                   # queued stern-gear clear
var hatch_wait_warning_t := 0.0
var drip_t := 0.0
var stuck_t := 0.0
var no_progress_t := 0.0
var progress_distance = null
var stage := "fetch"
var work_t := 0.0
var at_post := false
var at_engine := false
var at_radio := false
var alert_target = null
var alert_delay := 0.0
var wash_push := Vector2.ZERO
var path: Array = []
var path_goal = null
var last_plan := -99.0
var path_target = null                  # safe reachable endpoint for an awkward task coordinate
var wpos := Vector2.ZERO
var swim_goal = null
var speech_bubble := ""
var speech_t := 0.0
var level: int = Data.MAIN
var ladder = null                       # {link, to, t, from, dest, flipped} while on a ladder
var level_goal = null
var rest_bunk_index = null
var sleeping_in_bunk := false
var order_goal := Vector2.ZERO
var order_level: int = Data.MAIN
var order_planned := false
var muster_target = null
var bucket_slot = null
var climb_t := 0.0
var climb_to := Vector2.ZERO
var dead_t := 0.0
var health := 1.0
var relieved := false          # long trips: below 0.40 health he is off the line until back above 0.65
var relief_said := false       # the captain says it once per man
var half_drowned := false      # long-trip rule: pulled from the sea, he goes to his bunk until fatigue is below 0.5
var wounded_rest := false      # long-trip rule: once relieved he rests in his bunk until health is 0.90 while the line is off
var lifeline = null
var line_state := ""
var wvel := Vector2.ZERO
var hit_cd := 0.0
var hit_say := -99.0
var wage := 0
var owed := 0.0
var skill := 0.5
var caution := 0.5
var jacket := Color.WHITE
var hair := Color.BLACK
var skin := Color.WHITE


func _init(p_g, p_name: String, p_role: int, p_pos: Vector2) -> void:
	g = p_g
	name = p_name
	role = p_role
	pos = p_pos
	scale = 2.2
	radius = 7.5 * scale
	body_r = 12.0 * scale
	facing = randf_range(0.0, TAU)
	think_t = randf_range(0.0, 0.35)
	spot_off = Vector2(randf_range(-35.0, 35.0), randf_range(-35.0, 35.0))
	wage = {Data.CAPTAIN: 6000, Data.VETERAN: 4500, Data.DECKHAND: 2500}[role]
	if role == Data.CAPTAIN:
		skill = 0.7
		caution = 0.8
		jacket = Color.html("#1f2f45")
		hair = Color.html("#2a2a2a")
	elif role == Data.VETERAN:
		skill = 0.8
		caution = randf_range(0.6, 0.9)
		jacket = [Color.html("#4c5a3c"), Color.html("#6b4f2f"), Color.html("#2f4a6b")].pick_random()
		hair = Color.html("#9a9a9a")
	else:
		skill = randf_range(0.1, 0.3)
		caution = randf_range(0.2, 0.6)
		jacket = [Color.html("#2f4a6b"), Color.html("#3d5c4a"), Color.html("#7a3f35"), Color.html("#c9a227")].pick_random()
		hair = [Color.html("#1b1b1b"), Color.html("#2a1f18")].pick_random()
	skin = [Color.html("#d9a577"), Color.html("#c98f62"), Color.html("#e2b58a"), Color.html("#b9794f")].pick_random()


static func _lerp_angle(a: float, b: float, t: float) -> float:
	## game.py lerp_angle: shortest-way interpolation.
	return a + Data.shortest_angle(b, a) * t


func vision_range() -> float:
	## Deck-space sight distance derived from the same visibility value shown in weather HUD.
	var km: float = g.weather.visibility_km()
	var level_scale := 0.78 if level == Data.WHEELHOUSE else 1.0
	return minf(1000.0, maxf(45.0, km * VISIBILITY_UNITS_PER_KM)) * level_scale


func can_see_position(target_pos) -> bool:
	## Whether target_pos falls inside this sailor's forward cone and visible range.
	if mode != Data.ABOARD or level == Data.BELOW or ladder != null:
		return false
	var delta: Vector2 = Vector2(target_pos) - pos
	var distance: float = delta.length()
	if distance < 1e-6 or distance > vision_range():
		return false
	var bearing: float = atan2(delta.y, delta.x)
	var difference: float = absf(Data.shortest_angle(bearing, facing))
	# A nearby person at the rail still has to be inside the forward view cone.
	return difference <= VIEW_HALF_ANGLE


func alert(sw, delay: float) -> void:
	if mode == Data.ABOARD:
		alert_target = sw
		alert_delay = delay


func add_morale(a: float) -> void:
	morale = clampf(morale + a, 0.0, 1.0)


# --- player commands
func order_to(deck_pos: Vector2, lvl: int = Data.MAIN) -> void:
	if mode == Data.ABOARD:
		if ladder != null:
			return                                  # he is on a ladder: ask again when he is off it
		var dest: Vector2 = deck_pos
		if lvl == Data.WHEELHOUSE:
			var hit = g.ship.station_at(dest, 34.0)
			if hit != null and hit[0] == "radio":
				g.assign_radio_operator(self, true)
				return
			if hit != null and hit[0] == "helm":
				if not g._set_helm_operator(self):
					g.crew.say("Only Captain Ishida or the veteran relief can take the helm.")
					return
				g.captain_resting = role != Data.CAPTAIN
				g.captain_rest_elapsed = 0.0
				g._update_station_roles(0.0)
				return
			if not g.wheelhouse_goal_allowed(self, dest):
				g.crew.say("Wheelhouse stations are assigned: captain/relief at the helm, one hand at the radio.")
				return
		if level == Data.WHEELHOUSE and lvl != Data.WHEELHOUSE and (is_same(self, g.helm_operator) or is_same(self, g.radio_operator)):
			g.request_wheelhouse_exit(self, dest)
			return
		if is_same(self, g.helm_operator):
			var helm = g.ship.wheelhouse_stations["helm"]
			if lvl != Data.WHEELHOUSE or dest.distance_to(helm) > 42.0:
				g.crew.say("Helm watch stays at the wheel. Order the captain to rest to hand over to the veteran.")
				return
		if is_same(self, g.radio_operator):
			var radio = g.ship.wheelhouse_stations["radio"]
			if lvl != Data.WHEELHOUSE or dest.distance_to(radio) > 42.0:
				g.crew.say("Radio watch stays on 2182 kHz until another hand is assigned.")
				return
		_release()
		level_goal = dest if lvl == Data.WHEELHOUSE else null
		task = "order"
		working = false
		order_goal = dest
		order_level = lvl
		order_planned = false
		target = dest
		has_target = false
		path = []
		path_goal = null
		no_progress_t = 0.0
		progress_distance = null
		ordering = true
		order_hold = 999.0
	elif mode == Data.SWIMMING:
		swim_goal = g.world.world_of(deck_pos)


func start_climb(link) -> void:
	var to: int = link.other(level)
	if to == Data.WHEELHOUSE and not g.can_enter_wheelhouse(self):
		return
	if level == Data.WHEELHOUSE and to != Data.WHEELHOUSE and (is_same(self, g.helm_operator) or is_same(self, g.radio_operator)):
		return                                      # station keepers never leave by an accidental ladder command
	ladder = {"link": link, "to": to, "t": 0.0, "from": pos, "dest": Vector2(link.pos(to)), "flipped": false}
	working = false
	at_post = false
	at_engine = false                               # no work while on a ladder
	has_target = false
	path = []
	vel = Vector2.ZERO


func _ladder_step(dt: float) -> void:
	var L: Dictionary = ladder
	L["t"] = float(L["t"]) + dt
	var k: float = clampf(float(L["t"]) / (CLIMB_TIME * lerpf(1.0, 0.75, skill)), 0.0, 1.0)
	var from_pos: Vector2 = L["from"]
	var dest_pos: Vector2 = L["dest"]
	pos = from_pos.lerp(dest_pos, k * k * (3.0 - 2.0 * k))
	# Keep the sailor on the departure level throughout the ladder animation; switch the
	# level only when both feet reach the destination.
	if k >= 1.0:
		pos = dest_pos
		level = L["to"]
		vel = Vector2.ZERO
		ladder = null
		wheelhouse_exit_elapsed = 0.0
		wheelhouse_exit_attempts = 0
		think_t = 0.0
		g._update_station_roles(0.0)
		if auto_close_hatch != null:
			g._close_hatch_after_crossing(self, auto_close_hatch)
			auto_close_hatch = null


func set_duty(new_duty: String) -> void:
	if mode != Data.ABOARD:
		return
	if new_duty == "post":
		if role == Data.CAPTAIN:
			g.captain_resting = false
			g.captain_rest_elapsed = 0.0
			g._update_station_roles(0.0)
			duty = ""
			task = "idle"
			think_t = 0.0
			return
		if role != Data.VETERAN or (not g.captain_resting and not is_same(g.helm_operator, self)):
			g.crew.say("Only the captain or the assigned veteran relief can take the helm.")
			return
		if not is_same(self, g.helm_operator):
			if not g._set_helm_operator(self):
				return
		duty = "post"
		task = "idle"
		think_t = 0.0
		return
	if new_duty == "radio":
		g.assign_radio_operator(self, false)
		return
	if is_same(self, g.radio_operator) and new_duty != "":
		g.crew.say("Radio watch cannot leave the wireless until another hand takes over.")
		return
	if is_same(self, g.helm_operator) and role != Data.CAPTAIN and new_duty == "rest":
		g.crew.say("Relief helm stays manned until the captain is rested and back on watch.")
		return
	if is_same(self, g.helm_operator) and new_duty != "" and new_duty != "rest":
		g.crew.say("The helmsman stays on watch; only the captain can request a rest handover.")
		return
	if role == Data.CAPTAIN and new_duty != "" and new_duty != "rest":
		g.crew.say("Captain's duty is the helm. Assign deck work to another sailor.")
		return
	if new_duty == "rest" and role == Data.CAPTAIN:
		g.captain_resting = true
		g.captain_rest_elapsed = 0.0
		duty = "rest"
		g._update_station_roles(0.0)
	else:
		duty = new_duty
	think_t = 0.0
	order_hold = 0.0
	ordering = false


# --- update
func update(dt: float) -> void:
	time += dt
	speech_t = maxf(0.0, speech_t - dt)
	if speech_t <= 0.0:
		speech_bubble = ""
	if mode == Data.ABOARD:
		_aboard(dt)
	elif mode == Data.SWIMMING:
		_swim(dt)
	elif mode == Data.CLIMBING:
		_climb(dt)
	elif mode == Data.SHORE:
		# Shore leave is an off-ship simulation state: recover without walking around the vessel.
		shore_since += dt
		health = minf(1.0, health + 0.075 * dt)
		fatigue = maxf(0.0, fatigue - 0.055 * dt)
		morale = minf(1.0, morale + 0.018 * dt)
		vel = Vector2.ZERO
	elif mode == Data.RESCUE_BOAT:
		vel = Vector2.ZERO
	else:
		_dead(dt)


func _aboard(dt: float) -> void:
	order_hold = maxf(order_hold - dt, 0.0)
	if ordering and not has_target and order_planned and ladder == null:
		ordering = false
		order_hold = 3.0
	# Quiet cabin rest gradually treats injuries, but prolonged fishing trips cap
	# passive recovery at 60%; full recovery still requires harbour medical rest.
	var cabin: Rect2 = g.ship.crew_quarters
	var in_cabin: bool = (level == Data.BELOW and Data.rect_has(cabin, pos)
			and not working and not has_target and fatigue < 0.82)
	if in_cabin and health < 0.60:
		health = minf(0.60, health + 0.0011 * dt)
	# Long-trip rule (not in the Python game): below 0.40 health a man is relieved, and he is back on the line
	# only above 0.65. The captain says so once per man.
	if not relieved and health < 0.40:
		relieved = true
		wounded_rest = true
		if not relief_said:
			relief_said = true
			g.crew.say("Captain: %s is laid up with his hurts. Off the line; he goes to his bunk." % name)
	elif relieved and health > 0.65:
		relieved = false
	# needs
	var effort: float = 0.0003 + (0.003 if working else (0.0012 if has_target else 0.0))
	fatigue = clampf(fatigue + effort * dt, 0.0, 1.0)
	morale = clampf(morale - (0.0012 + 0.004 * g.world.waves.strength) * dt, 0.0, 1.0)
	social_cd = maxf(social_cd - dt, 0.0)
	if ladder != null:                              # on a ladder: nothing else happens until he is off it
		_ladder_step(dt)
		return
	hatch_wait_warning_t = maxf(0.0, hatch_wait_warning_t - dt)
	if deck_action != null:
		# A hatch/sluice/ice operation occupies the sailor; tasks and station ownership pause.
		vel = Vector2.ZERO
		working = true
		at_post = false
		at_engine = false
		at_radio = false
		deck_action["elapsed"] = float(deck_action["elapsed"]) + dt
		if float(deck_action["elapsed"]) >= float(deck_action["duration"]):
			g._finish_deck_action(self)
		return
	if level == Data.MAIN:                          # slime, seas and wet steel are all deck matters
		var slime = null
		for p in g.patches:
			if pos.distance_to(p.pos) < p.radius:
				slime = p.grip if slime == null else minf(slime, p.grip)
		if slime == null:
			slime = 1.0
		wash_push = g.ship.wash_push(pos)
		var wet: float = maxf(0.3, 1.0 - 0.5 * g.ship.wet - 0.3 * g.ship.flood)
		var wind_cap: float = 0.35 if wash_push.length() > 0.05 else 1.0
		grip_mult = minf(minf(slime, wet), minf(g.ship.steel_grip(pos), wind_cap))
	else:
		wash_push = Vector2.ZERO
		grip_mult = 1.0
	# A context-menu snag order is a real crew task: the selected hand walks aft
	# and works at the roller, rather than the menu magically clearing the gear.
	if (gear_order == "clear_snag" and mode == Data.ABOARD
			and level == Data.MAIN and ladder == null and deck_action == null):
		var stern_work := Vector2(-g.ship.length * 0.45, 0.0)
		if pos.distance_to(stern_work) <= 245.0:
			if g.line.roller_snag_timer > 0.0 or g.line.roller_jammed:
				g.line.operate_roller(self)
			gear_order = null
	# Context-menu hatch orders are queued while the sailor walks to the cover.
	# Execute only on the correct deck and within arm's reach; never toggle a
	# remote hatch through walls or while another sailor is on its ladder.
	if hatch_order != null and ladder == null and deck_action == null:
		var order = hatch_order
		if level == order.get("level") and pos.distance_to(order.get("pos", pos)) <= 58.0:
			var key = order["key"]
			var should_open: bool = bool(order["open"])
			if g.ship.hatch_is_open(key) == should_open:
				hatch_order = null
			elif g._start_hatch_action(self, key, false):
				hatch_order = null
				return
	alert_delay = maxf(alert_delay - dt, 0.0)
	if alert_target != null and alert_delay <= 0.0 and task != "rush":
		order_hold = 0.0                            # drop everything
		ordering = false
		think_t = 0.0
	think_t -= dt
	if think_t <= 0.0 and order_hold <= 0.0:
		think_t = 0.35
		_think()
	_update_bracing(dt)
	_do_task(dt)
	_move(dt)
	if level == Data.WHEELHOUSE and ladder == null and task == "order" and order_level != Data.WHEELHOUSE:
		# Track elapsed exit time, not instantaneous velocity: shoving/avoidance
		# can keep velocity nonzero even while the sailor makes no useful progress.
		wheelhouse_exit_elapsed += dt
		if wheelhouse_exit_elapsed >= 2.4:
			wheelhouse_exit_elapsed = 0.0
			g._recover_wheelhouse_exit(self)
	else:
		wheelhouse_exit_elapsed = 0.0
		if level != Data.WHEELHOUSE:
			wheelhouse_exit_attempts = 0
	if mode == Data.ABOARD and level == Data.MAIN and not g.ship.on_deck(pos):
		_fall()


func _update_bracing(dt: float) -> void:
	## Part B4: brace against the roll (walk slower, lean, grab the rail when idle).
	if level != Data.MAIN or ladder != null:
		brace = approach(brace, 0.0, BALANCE["brace_fall_per_s"], dt)
		brace_mode = BRACE_NONE
		rail_goal = null
		lean_deg = 0.0
		return
	var roll_deg: float = g.roll_degrees()
	var moving: bool = has_target or vel.length() >= 0.05 * DECK_PX_PER_METRE
	var mode_now: String = classify_brace(absf(roll_deg), g.ship.flood, moving)
	var free: bool = (task == "idle" and not working and not ordering and deck_action == null
			and not is_same(self, g.helm_operator) and not is_same(self, g.radio_operator))
	if mode_now == BRACE_GRAB:
		brace = approach(brace, 1.0, BALANCE["brace_rise_per_s"], dt)
		if free and rail_goal == null:
			var rail: Vector2 = g.ship.nearest_hull_point(pos)
			if rail.length() > 1e-6:
				rail_goal = rail - rail.normalized() * (radius + 6.0)
			else:
				rail_goal = rail
	elif mode_now == BRACE_WALK_MODE:
		brace = approach(brace, BALANCE["brace_walk_target"], BALANCE["brace_rise_per_s"], dt)
	else:
		brace = approach(brace, 0.0, BALANCE["brace_fall_per_s"], dt)
	if brace_mode == BRACE_GRAB and mode_now != BRACE_GRAB:
		# Released from a rail grab: drop the stale rail target so he does not keep walking to it.
		if rail_goal != null and task == "idle":
			has_target = false
			path = []
		rail_goal = null
	brace_mode = mode_now
	lean_deg = lean_angle_deg(brace, roll_deg)


func _plan_path(start: Vector2, goal: Vector2, lvl = null, ignore_crew: bool = false) -> Array:
	## Plan around nearby crew, with a crowd-escape retry for stalled sailors.
	## Obstacles are [Vector2 centre, float radius] pairs.
	var lv: int = level if lvl == null else int(lvl)
	var obstacles: Array = []
	if not ignore_crew:
		for other in g.sailors:
			if (is_same(other, self) or other.mode != Data.ABOARD or other.ladder != null
					or other.level != lv or (other.sleeping_in_bunk and other.task == "rest")):
				continue
			# Don't make the destination unreachable when a crewmate is already near it.
			if other.pos.distance_to(goal) <= 62.0:
				continue
			obstacles.append([Vector2(other.pos), maxf(72.0, float(other.body_r) + 58.0)])
	return g.ship.find_path(start, goal, lv, obstacles)


func _move(dt: float) -> void:
	if sleeping_in_bunk and task == "rest" and mode == Data.ABOARD and level == Data.BELOW:
		vel = Vector2.ZERO
		has_target = false
		path = []
		return
	var slope: Vector2 = g.ship.slope
	var remaining: float = 0.0
	if has_target:                                  # judge progress toward the goal, not speed alone
		remaining = pos.distance_to(target)
		if progress_distance == null or remaining < float(progress_distance) - 10.0:
			progress_distance = remaining
			no_progress_t = 0.0
		else:
			no_progress_t += dt
		stuck_t = (stuck_t + dt) if vel.length() < 25.0 else 0.0
		# A sailor can be moving quickly while pressed against a wall or pushing
		# into a crowd. Replan when the goal distance stops improving.
		if (stuck_t > 0.8 or no_progress_t > 1.0) and time - last_plan >= 0.35:
			# On a stall, retry against the ship's static map without dynamic crew blockers.
			path = _plan_path(pos, target, level, true)
			path_goal = target
			last_plan = time
			stuck_t = 0.0
			no_progress_t = 0.0
			progress_distance = remaining
	else:
		stuck_t = 0.0
		no_progress_t = 0.0
		progress_distance = null
	var wish := Vector2.ZERO
	if has_target:
		while path.size() > 1 and pos.distance_to(path[0]) < 16.0:
			path.pop_front()
		# An empty route means A* could not currently reach the target. Do not steer in a
		# straight line through the engine casing/bunks; slow down and let a timed re-plan try again.
		if path.is_empty():
			vel *= exp(-8.0 * dt)
			stuck_t += dt
			if stuck_t > 0.8:
				stuck_t = 0.0
				path = _plan_path(pos, target, level)
				path_goal = target
			return
		var goal_pt: Vector2 = path[0]
		var to: Vector2 = goal_pt - pos
		if to.length() > 8.0:
			wish = to.normalized()
		else:
			path.pop_front()
			if path.is_empty() and pos.distance_to(target) <= 12.0:
				has_target = false
	# Reciprocal collision avoidance: react both to close bodies and to a likely
	# future crossing, before the personal-space solver has to separate the pair.
	var avoid := Vector2.ZERO
	var side_bias := Vector2.ZERO
	for o in g.sailors:
		if (is_same(o, self) or o.mode != Data.ABOARD or o.level != level
				or o.ladder != null or (o.sleeping_in_bunk and o.task == "rest")):
			continue
		var d: Vector2 = pos - Vector2(o.pos)
		var dist: float = d.length()
		if 1e-6 < dist and dist < 150.0:
			var urgency: float = clampf((150.0 - dist) / 150.0, 0.0, 1.0)
			var away: Vector2 = d / dist
			avoid += away * pow(urgency, 1.35)
			# Predict whether our relative motion will intersect within 0.7 seconds.
			var relative_v: Vector2 = vel - Vector2(o.vel)
			var vv: float = relative_v.length_squared()
			if vv > 1e-6:
				var t_closest: float = clampf(-d.dot(relative_v) / vv, 0.0, 0.7)
				var future: Vector2 = d + relative_v * t_closest
				var future_dist: float = future.length()
				var clearance: float = body_r + float(o.body_r) + 12.0
				if future_dist < clearance:
					var future_away: Vector2 = future / future_dist if future_dist > 1e-6 else away
					avoid += future_away * (1.0 - future_dist / clearance) * 1.4
			# Keep to the right of our travel direction. Opposing sailors then
			# naturally choose opposite sides instead of converging on one side.
			if wish.length() > 0.0 and dist < 125.0:
				var side: Vector2 = Vector2(wish.y, -wish.x)
				side_bias += side * (0.55 * urgency)
	if wish.length() > 0.0:
		if avoid.length() > 0.02 or side_bias.length() > 0.02:
			wish = wish + avoid * 2.3 + side_bias
			if wish.length() > 1e-6:
				wish = wish.normalized()
	elif avoid.length() > 0.35 and not (working or at_post or at_engine):
		wish = avoid.normalized() * 0.4
	var danger: float = clampf(slope.length() / 0.7 + (0.6 if grip_mult < 0.5 else 0.0), 0.0, 1.0)
	var sp: float = (300.0 * lerpf(1.0, 0.5, caution * danger) * lerpf(1.0, 0.7, fatigue)
			* (0.8 if not carry.is_empty() else 1.0) * (1.0 - 0.25 * g.ship.flood) * lerpf(0.55, 1.0, health))
	sp *= 1.0 - BALANCE["brace_speed_cut"] * clampf(brace, 0.0, 1.0)     # B4: caps desired speed only
	var grip: float = 8.0 * grip_mult
	vel = vel.lerp(wish * sp, clampf(grip * dt, 0.0, 1.0))
	if level == Data.MAIN and brace < 0.5:          # B6: half-step to catch himself
		var imp: float = stagger_impulse(g.roll_rate_deg_s, brace)
		if imp != 0.0:
			vel.y += imp * DECK_PX_PER_METRE * dt
	vel += slope * 500.0 * dt + wash_push * 300.0 * dt
	if level == Data.MAIN and mode == Data.ABOARD and grip_mult < 0.22 and pos.length() > 0.0:
		# A bad slip near an open rail can carry a sailor off the side, not just collide with the hull boundary.
		var edge = null
		var edge_d := 1e9
		for pair in g.ship.open_edges:
			var cp: Vector2 = Data.closest_on_seg(pos, pair[0], pair[1])
			var dd: float = pos.distance_to(cp)
			if dd < edge_d:
				edge = cp
				edge_d = dd
		if edge != null and edge_d < 18.0 and randf() < 0.12 * dt:
			var outward: Vector2 = edge.normalized() if edge.length() > 0.0 else Vector2(0, 1)
			pos = edge + outward * 35.0
			vel = vel + outward * 90.0
			g.crew.say("%s loses footing on the wet deck and slips over the side!" % name)
			_fall()
			return
	pos += vel * dt
	var moved = g.ship.collide(pos, vel, radius, level)
	pos = moved[0]
	vel = moved[1]
	# Long-trip rule (A): on deck, a man who is not being swept keeps his feet at an open edge (lifelines are rigged, however far she leans). He is put back 14
	# units inside it and the outward part of his velocity is taken away. Python (game.py) has no such rule. The real
	# ways over the side stay: the slip rule above, and a sea sweeping over the rail (game_deck).
	if level == Data.MAIN and mode == Data.ABOARD and wash_push.length() <= 0.05 and not g.ship.open_edges.is_empty():
		var keep_edge = null
		var keep_d := 1e9
		for pair in g.ship.open_edges:
			var cpe: Vector2 = Data.closest_on_seg(pos, pair[0], pair[1])
			var de: float = pos.distance_to(cpe)
			if de < keep_d:
				keep_edge = cpe
				keep_d = de
		if keep_edge != null and keep_d < 14.0:
			var out_dir: Vector2 = keep_edge.normalized() if keep_edge.length() > 0.0 else Vector2(0, 1)
			pos = keep_edge - out_dir * 14.0
			vel -= out_dir * maxf(0.0, vel.dot(out_dir))
	var desired: float = facing
	if wish.length() > 0.0:
		desired = atan2(wish.y, wish.x)
	elif vel.length() > 30.0:
		desired = atan2(vel.y, vel.x)
	facing = _lerp_angle(facing, desired, 1.0 - exp(-(6.0 if grip_mult < 0.5 else 12.0) * dt))
	var speed: float = vel.length()
	var new_anim: String = select_anim(speed / DECK_PX_PER_METRE, brace, task)
	if new_anim != anim:
		anim_prev = anim
		anim = new_anim
		anim_t = 0.0
	anim_t = minf(1.0, anim_t + dt / BALANCE["anim_blend_s"])
	if speed > 15.0:
		phase += speed * dt * 0.09
	flail = lerpf(flail, 1.0 if (grip_mult < 0.5 and speed > 30.0) else 0.0, 1.0 - exp(-8.0 * dt))


# --- AI
func _think() -> void:
	if is_same(self, g.helm_operator):
		_enter("post")
		return
	if is_same(self, g.radio_operator):
		_enter("radio")
		return
	if role == Data.CAPTAIN and g.captain_resting:
		_enter("rest")
		return
	if role == Data.CAPTAIN and fatigue >= 0.78:
		g.captain_resting = true
		g.captain_rest_elapsed = 0.0
		g._update_station_roles(0.0)
		_enter("rest")
		return
	if is_same(g.rescue_engineer, self):            # the ship is being brought round: this man is on the engine
		alert_target = null
		_enter("engine")
		return
	var t = rescue_target
	if t != null and t.mode == Data.SWIMMING:
		_enter("rescue")
		return
	if half_drowned and duty == "":
		if fatigue < 0.5:
			half_drowned = false
		else:
			_enter("rest")
			return
	if relieved and duty == "" and not g.line.relief_exempt(self):
		_enter("rest")
		return
	if health >= 0.90:
		wounded_rest = false
	if wounded_rest and duty == "" and str(g.line.get("stage")) in ["off", "travel", "return"]:
		_enter("rest")                              # between sets and on passage the wounded rest first
		return
	rescue_target = null
	var a = alert_target
	if a != null:
		if a.mode == Data.SWIMMING and is_same(g.crew.alarm_target, a):
			if alert_delay <= 0.0:
				_enter("rush")
				return
		else:
			alert_target = null
	# Fresh catch outranks optional cleaning, rest and standby. Keep the helm, radio,
	# engine watch, active line work, rescue, and an already-started fish-handling task
	# under their existing assignments.
	var critical_task: bool = task in ["set", "haul", "engine", "rescue", "rush", "gaff", "dress"]
	var critical_station: bool = is_same(self, g.helm_operator) or is_same(self, g.radio_operator) or at_engine
	if role != Data.CAPTAIN and not critical_task and not critical_station:
		if duty not in ["engine", "haul", "set"]:
			if g.table.has_work(self) and g.line.room("dress", self):
				_enter("dress")
				return
			if g.table.room() and g.find_loose_fish(self) != null and g.line.room("gaff", self):
				_enter("gaff")
				return
	# Once assigned to the bucket line, remain on the job while water is hazardous.
	if task == "bucket" and g._bucket_water_needed():
		_enter("bucket")
		return
	_enter(duty if duty != "" else _pick_task())


func _pick_task() -> String:
	var ln = g.line
	if is_same(self, g.helm_operator):
		return "post"
	if is_same(self, g.radio_operator):
		return "radio"
	if role == Data.CAPTAIN:
		if g.captain_resting or fatigue >= 0.78:
			if not g.captain_resting:
				g.captain_resting = true
				g.captain_rest_elapsed = 0.0
				g._update_station_roles(0.0)
			return "rest"
		return "post"
	if task == "gaff" and (not carry.is_empty() or item != null):
		return "gaff"                               # finish what we've started
	if task == "dress" and (dress_fish != null or not carry.is_empty() or g.table.has_work(self)):
		return "dress"
	if task == "rest" and fatigue > 0.15:
		return "rest"
	if fatigue > 0.8:
		return "rest"
	# The engineer keeps watch underway and is recalled immediately for a neglected check.
	var checks_due: bool = minf(minf(g.engine_oil, g.cooling_intake), g.shaft_seal) < 80.0 or not g.engine_ok
	if g.engine_hold > 0 and ln.room("engine", self) and (role == Data.VETERAN or g.engine_wait > 4.0 or checks_due):
		return "engine"
	var stage_now = ln.get("stage")                 # a stub line in some tests has no stage
	if (stage_now == "travel" or stage_now == "return") and role != Data.CAPTAIN:
		return _passage_watch()                     # days underway: sleep in turns, watch from the wheelhouse
	if ln.wants("stern") and ln.room("stern", self):
		return "set"
	if ln.wants("hauler") and ln.room("hauler", self):
		return "haul"
	if g.table.has_work(self) and ln.room("dress", self):
		return "dress"
	if g.find_loose_fish(self) != null and g.table.room() and ln.room("gaff", self):
		return "gaff"
	if _find_patch() != null:
		return "clean"
	if morale < 0.45 and social_cd <= 0.0:
		return "social"
	if fatigue > 0.55:
		return "rest"
	return "post" if role == Data.CAPTAIN else "idle"


func _passage_watch() -> String:
	## Underway for days. Each hand sleeps in one of two groups, a watch of four game hours each turn, and
	## the other group stands watch in the wheelhouse out of the sea. Nobody idles on deck in the weather.
	var turn: int = int(g.world.time / (Data.DAY_LEN / 6.0))
	var group: int = absi(String(name).hash()) % 2
	return "rest" if (turn + group) % 2 == 0 else "watch"


func _enter(t: String) -> void:
	if t == task and t != "idle":
		return
	if sleeping_in_bunk and t != "rest":
		var idx = rest_bunk_index
		if idx != null and idx >= 0 and idx < g.ship.bunk_stands.size():
			pos = Vector2(g.ship.bunk_stands[idx])
		sleeping_in_bunk = false
		vel = Vector2.ZERO
		has_target = false
		path = []
		path_goal = null
	_release()
	level_goal = null
	if t == "set" and not g.line.claim("stern", self):
		t = "idle"
	elif t == "haul" and not g.line.claim("hauler", self):
		t = "idle"
	elif t == "clean":
		clean_patch = _find_patch()
		if clean_patch == null:
			t = "idle"
		else:
			clean_patch.claimed_by = self
	elif t == "engine":
		if not g.line.claim("engine", self):
			t = "idle"
	elif t == "gaff":
		item = g.find_loose_fish(self)
		if item == null or not g.line.claim("gaff", self):
			item = null
			t = "idle"
		else:
			item.claimed_by = self
			stage = "fetch"
			work_t = 0.0
	elif t == "dress":
		if not g.table.has_work(self) or not g.line.claim("dress", self):
			t = "idle"
	elif t == "social":
		chat_partner = _find_partner()
		if chat_partner == null:
			social_cd = 15.0
			t = "idle"
		else:
			chat_t = 0.0
	task = t
	working = false


func _release() -> void:
	g.line.release(self)
	if not carry.is_empty():                        # put down whatever we were carrying
		var fish_item_script = load("res://sim/fish_item.gd")
		for c in carry:
			g.items.append(fish_item_script.new(pos, c))
		carry = []
	hatch_idx = null
	if item != null and is_same(item.claimed_by, self):
		item.claimed_by = null
	item = null
	if dress_fish != null:                          # leave the fish on the table, with whatever has been done to it
		if is_same(dress_fish.claimed_by, self):
			dress_fish.claimed_by = null
		dress_fish = null
	if clean_patch != null and is_same(clean_patch.claimed_by, self):
		clean_patch.claimed_by = null
	clean_patch = null
	chat_partner = null


func _go_to(dest: Vector2, tol: float, lvl: int = Data.MAIN) -> bool:
	## Walk to dest on the given level, changing levels only when the destination has space.
	if lvl == Data.WHEELHOUSE and not g.wheelhouse_goal_allowed(self, dest):
		has_target = false
		path = []
		vel *= 0.25
		return false
	if is_same(self, g.helm_operator):
		var helm = g.ship.wheelhouse_stations["helm"]
		if lvl != Data.WHEELHOUSE or dest.distance_to(helm) > 42.0:
			return false
	if is_same(self, g.radio_operator):
		var radio = g.ship.wheelhouse_stations["radio"]
		if lvl != Data.WHEELHOUSE or dest.distance_to(radio) > 42.0:
			return false
	if lvl == Data.WHEELHOUSE:
		level_goal = dest
	elif level != lvl:
		level_goal = null
	if _needs_hop(dest, lvl):
		# Never climb into a full/blocked wheelhouse. Stop the approach rather than
		# walking into the ladder forever; the task can retry when the space opens.
		if lvl == Data.WHEELHOUSE and not g.ship.wheelhouse_entry_space(dest, self):
			has_target = false
			path = []
			vel *= 0.25
			return false
		var lk = g.ship.next_link(level, lvl, pos, dest)
		if lk == null:
			return false
		var ent: Vector2 = lk.pos(level)
		if pos.distance_to(ent) <= 30.0:
			var hatch_key = g.ship.hatch_key_for_link(lk)
			var has_key: bool = hatch_key != null and hatch_key != ""
			if has_key and not g.ship.hatch_is_open(hatch_key):
				g._start_hatch_action(self, hatch_key, true)
				return false
			if has_key:
				auto_close_hatch = hatch_key if auto_close_hatch == null else auto_close_hatch
			start_climb(lk)
		else:
			_walk(ent, 24.0)
		return false
	return _walk(dest, tol)


func _needs_hop(dest: Vector2, lvl: int) -> bool:
	## True if dest is on another level, or in a compartment he cannot walk to from here.
	return level != lvl or not g.ship.maps[lvl].connected(pos, dest)


func _walk(dest: Vector2, tol: float) -> bool:
	var requested: Vector2 = dest
	var same_goal: bool = path_goal != null and path_goal.distance_to(requested) <= 30.0 and path_target != null
	var aim: Vector2 = path_target if same_goal else requested
	# Check arrival against the *reachable* endpoint, not the original coordinate.
	if pos.distance_to(aim) <= tol:
		has_target = false
		path = []
		return true
	target = aim
	has_target = true
	var stale: bool = path_goal == null or path_goal.distance_to(requested) > 30.0 or path.is_empty()
	if stale and time - last_plan > 0.25:           # replan at most 4x a second
		var planned: Array = _plan_path(pos, requested, level)
		path = planned
		path_goal = requested
		last_plan = time
		# The final node is either the true safe goal or the closest safe cell
		# in this connected component. Persist it across retries and task ticks.
		path_target = planned[-1] if not planned.is_empty() else requested
		target = path_target
		no_progress_t = 0.0
		progress_distance = pos.distance_to(target)
		if pos.distance_to(target) <= tol:
			has_target = false
			path = []
			return true
	return false


func _do_task(dt: float) -> void:
	var m = g.ship.markers
	working = false
	at_post = false
	var was_at_engine: bool = at_engine             # remembered for the engine watch's hysteresis below
	at_engine = false
	at_radio = false
	var t: String = task
	if t == "set":
		working = _go_to(m["stern_set"] + Vector2(40.0, spot_off.y * 1.5), 40.0)
	elif t == "haul":
		working = _go_to(m["haul_station"] + spot_off * 0.5, 40.0)
	elif t == "clean":
		_task_clean(dt)
	elif t == "rush":
		_task_rush(dt)
	elif t == "order":
		if _needs_hop(order_goal, order_level):
			_go_to(order_goal, 10.0, order_level)  # by ladder
		elif not order_planned:                     # on the right level: the last stretch
			order_planned = true
			target = order_goal
			has_target = true
			path = _plan_path(pos, order_goal, level)
			path_goal = order_goal
	elif t == "engine":
		var station: Vector2 = m["engine"] + Vector2(0.0, spot_off.y * 0.4)
		var station_level: int = g.ship.marker_level.get("engine", Data.MAIN)
		var was_on_watch: bool = was_at_engine
		at_engine = _go_to(station, 30.0, station_level)
		# Hysteresis: deck tilt nudges him a few units off his spot. He steps back to it, but
		# stays on watch (and keeps the engine staffed) while he is still close.
		if not at_engine and was_on_watch and level == station_level and pos.distance_to(station) < 48.0:
			at_engine = true
		working = at_engine
	elif t == "watch":
		working = false                             # standing the passage watch in the wheelhouse
		_go_to(g.ship.wheelhouse_stations["compass"] + spot_off * 0.3, 30.0, Data.WHEELHOUSE)
	elif t == "radio":
		var radio_station: Vector2 = g.ship.wheelhouse_stations["radio"]
		at_radio = _go_to(radio_station, 24.0, Data.WHEELHOUSE)
		working = false                             # standing wireless watch is not heavy labour
	elif t == "muster":
		if muster_target == null or not g.muster_active:
			_enter("idle")
		elif _go_to(muster_target, 28.0, Data.MAIN):
			vel *= 0.0
			g._muster_arrive(self)
	elif t == "bucket":
		_task_bucket(dt)
	elif t == "gaff":
		_task_gaff(dt)
	elif t == "dress":
		_task_dress(dt)
	elif t == "rest":
		# Rest duty uses the aisle to approach a reserved full-size berth, then the
		# sailor's physical position moves onto the mattress.
		var rest_pos: Vector2 = g.rest_bunk_for(self)
		var approach_pos: Vector2 = g.rest_bunk_approach_for(self)
		if sleeping_in_bunk:
			vel = Vector2.ZERO
		elif _go_to(approach_pos, 10.0, Data.BELOW):
			pos = rest_pos
			vel = Vector2.ZERO
			has_target = false
			path = []
			path_goal = null
			sleeping_in_bunk = true
		var asleep: bool = sleeping_in_bunk
		fatigue = maxf(fatigue - (0.045 if asleep else 0.028) * dt, 0.0)
		# Long-trip rule: asleep in a bunk, health comes back to 0.90 at about 0.35 per 8 game hours (25 s a game hour).
		if asleep and health < 0.90:
			health = minf(0.90, health + 0.00175 * dt)
		morale = minf(morale + (0.008 if asleep else 0.005) * dt, 1.0)
	elif t == "social":
		_task_social(dt)
	elif t == "post":
		var post_level: int = g.ship.marker_level.get("captain_post", Data.MAIN)
		at_post = _go_to(m["captain_post"], 18.0, post_level)
	elif t == "rescue":
		_task_rescue(dt)
	elif t == "idle":
		if level == Data.BELOW and not sleeping_in_bunk:
			# Nobody lingers in the cabin or the engine room between jobs: back up to the deck standby.
			_go_to(m["rest_spot"] + spot_off * 0.25, 40.0, Data.MAIN)
			return
		if level != Data.MAIN:
			return                                  # idle in the wheelhouse: he stays put until there is work on deck
		if rail_goal != null:                       # B4: heavy roll, idle hand holds the rail
			_go_to(rail_goal, 30.0)
			return
		wander_t -= dt
		if wander_t <= 0.0:
			var base: Vector2 = m[["bow_lookout", "rest_spot"].pick_random()]   # keep idle hands away from the open gap
			loiter = base + Vector2(randf_range(-60.0, 20.0), randf_range(-45.0, 45.0))
			wander_t = randf_range(5.0, 10.0)
		if loiter != null:
			_go_to(loiter, 40.0)


func _task_rush(dt: float) -> void:
	## Everyone runs to the rail nearest the man in the water and stands there, watching.
	var sw = alert_target
	if sw == null or sw.mode != Data.SWIMMING or not is_same(g.crew.alarm_target, sw):
		alert_target = null
		_enter("idle")
		return
	var frame = g.ship.hull_frame(sw.pos)
	var pt: Vector2 = frame[0]
	var tan: Vector2 = frame[1]
	var inward: Vector2 = frame[2]
	var h: int = 0
	for i in name.length():
		h += name.unicode_at(i)
	var slot: int = (h % 5) - 2                     # spread along the rail instead of piling up
	var post_pt: Vector2 = pt + inward * 45.0 * scale + tan * float(slot) * 60.0
	if _go_to(post_pt, 40.0):
		var d: Vector2 = Vector2(sw.pos) - pos
		facing = _lerp_angle(facing, atan2(d.y, d.x), 1.0 - exp(-6.0 * dt))


func _task_gaff(dt: float) -> void:
	## Take a fish off the deck and lay it on the cutting table.
	if stage == "fetch":
		var it = item
		if it == null or not g.items.has(it):
			item = null
			_enter("idle")
			return
		if _go_to(it.pos, 30.0):
			working = true
			work_t += dt
			if work_t >= 1.0 - 0.5 * skill:
				g.items.erase(it)
				carry = [it.fish]
				item = null
				stage = "deliver"
				work_t = 0.0
	elif _go_to(g.ship.markers["table_stand"] + Vector2(spot_off.x * 0.6, 0.0), 34.0) and g.table.room():
		working = true
		work_t += dt
		if work_t >= 0.8:
			g.table.raw.append_array(carry)
			carry = []
			_enter("idle")


func _task_dress(dt: float) -> void:
	## Bleed, gut/de-gill, slice, then carry the finished fish through an open hold hatch into the ice.
	var tb = g.table
	var m = g.ship.markers
	if not carry.is_empty():                        # a dressed fish: down through an open hatch to the ice
		if hatch_idx == null:
			hatch_idx = g.pick_hatch()
		var hatch_key: String = "hold_%d" % (int(hatch_idx) + 1)
		if not g.ship.hatch_is_open(hatch_key) and g.ship.hatch_is_open("hold_%d" % (2 - int(hatch_idx))):
			hatch_idx = 1 - int(hatch_idx)
			hatch_key = "hold_%d" % (int(hatch_idx) + 1)
		if _go_to(m["hatch_%d" % (int(hatch_idx) + 1)], 30.0):
			if not g.ship.hatch_is_open(hatch_key):
				# Fish processing is a normal deck workflow: the hand at the hatch dogs it
				# open, stows the catch, then closes it again.
				working = false
				work_t = 0.0
				if not g._start_hatch_action(self, hatch_key, true):
					if hatch_wait_warning_t <= 0.0:
						g.crew.say("%s: I can't work this hold cover yet; clearing the landing first." % name)
						hatch_wait_warning_t = 8.0
				return
			working = true
			work_t += dt
			if work_t >= 1.2 - 0.6 * skill:
				for c in carry:
					g.stow(c, hatch_idx)
					g.crew.add_catch(c.value)
					g.crew.say("Catch stowed: %s (%s grade, quality %d%%)." % [c.name, c.grade(), roundi(float(c.quality) * 100.0)])
				carry = []
				work_t = 0.0
				hatch_idx = null
				# A hatch opened for stowing is a temporary opening. Dog it once the fish is below.
				if g.ship.hatch_is_open(hatch_key) and not g._hatch_in_use(hatch_key, self):
					g._start_hatch_action(self, hatch_key, true)
		elif vel.length() > 40.0:
			drip_t -= dt
			if drip_t <= 0.0:
				drip_t = 0.22
				g.splats.append([pos + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)), Vector2.ZERO, 0.0, 14.0, randf_range(2.0, 3.5)])
		return
	var stand: Vector2 = m["table_stand"] + Vector2(spot_off.x * 0.6, 0.0)
	if not _go_to(stand, 28.0):
		return
	var f = dress_fish
	if f == null or not tb.raw.has(f):
		f = tb.take(self)
		dress_fish = f
		work_t = 0.0
		if f == null:
			_enter("idle")
			return
	working = true
	work_t += dt
	var sloppy: float = 0.05 * (1.0 - skill)
	if not f.bled:
		if work_t >= 2.2 - 1.2 * skill:
			f.bled = true
			f.quality = float(f.quality) - sloppy
			work_t = 0.0
			f.alive = false
			g.crew.say("%s bleeds out the %s; it stops thrashing." % [name, f.name])
			g.cut_blood(stand, 1.0)
	elif not f.gutted:
		if work_t >= 3.6 - 2.0 * skill:
			f.gutted = true
			f.quality = float(f.quality) - sloppy
			work_t = 0.0
			g.cut_blood(stand, 1.6)
	elif not f.sliced:
		if work_t >= 2.0 - 0.7 * skill:
			f.sliced = true
			f.quality = maxf(0.0, float(f.quality) - sloppy * 0.35)
			work_t = 0.0
			g.cut_blood(stand, 0.45)
			g.crew.say("%s finishes slicing the %s for the hold." % [name, f.name])
	else:                                           # fully dressed: pick it up and take it below
		tb.raw.erase(f)
		f.claimed_by = null
		carry = [f]
		dress_fish = null
		work_t = 0.0


func _task_bucket(dt: float) -> void:
	## Walk to the stern bucket-line station, then pass/throw water over the open rail.
	var slot: int = 1 if bucket_slot == null else int(bucket_slot)
	var aim: Vector2 = Vector2(-g.ship.length * 0.5 + 100.0, float(slot - 1) * 52.0)
	if level != Data.MAIN:
		return
	if _go_to(aim, 28.0, Data.MAIN):
		working = true
		work_t += dt
		facing = _lerp_angle(facing, PI, 1.0 - exp(-4.0 * dt))


func _task_clean(dt: float) -> void:
	var p = clean_patch
	if p == null or not g.patches.has(p):
		clean_patch = null
		_enter("idle")
		return
	if _go_to(p.pos, 40.0):
		working = true
		p.cleaning = float(p.cleaning) + dt / (3.5 - 1.5 * skill)
		if p.cleaning >= 1.0:
			g.patches.erase(p)
			clean_patch = null
			add_morale(0.02)
			_enter("idle")


func _find_patch():
	var best = null
	var best_d := 1e18
	for p in g.patches:
		if p.free_for(self):
			var d: float = pos.distance_to(p.pos)
			if d < best_d:
				best = p
				best_d = d
	return best


func _find_partner():
	## Nearest crewmate on this deck, with veterans preferred by a deckhand.
	var best = null
	var best_s := 1e18
	for o in g.sailors:
		if is_same(o, self) or o.mode != Data.ABOARD:
			continue
		if o.level != level or o.sleeping_in_bunk:
			continue
		var score: float = pos.distance_to(Vector2(o.pos)) - 500.0 * float(o.morale)
		if o.role == Data.VETERAN and role == Data.DECKHAND:
			score -= 300.0
		if score < best_s:
			best = o
			best_s = score
	return best


func _task_social(dt: float) -> void:
	## Chat with a crewmate: morale and caution drift together; a veteran mentors a deckhand.
	var p = chat_partner
	if p == null or p.mode != Data.ABOARD:
		social_cd = 15.0
		_enter("idle")
		return
	if _go_to(Vector2(p.pos), 80.0, p.level):
		chat_t += dt
		add_morale((0.03 + 0.05 * float(p.morale)) * dt)     # company cheers people up
		p.add_morale(0.02 * dt)
		caution = lerpf(caution, float(p.caution), 1.0 - exp(-0.04 * dt))     # philosophy bleeds both ways
		p.caution = lerpf(float(p.caution), caution, 1.0 - exp(-0.02 * dt))
		if p.role == Data.VETERAN and role == Data.DECKHAND:
			skill = minf(skill + 0.01 * float(p.skill) * dt, 1.0)            # mentoring
		if chat_t > 8.0:
			social_cd = 30.0
			_enter("idle")


# --- rescue
func start_rescue(sw) -> void:
	if mode != Data.ABOARD:
		return
	rescue_target = sw
	rescue_t = 0.0
	order_hold = 0.0
	ordering = false
	_enter("rescue")


func _rail_post(from_pos: Vector2) -> Vector2:
	var best: Vector2 = g.ship.nearest_hull_point(from_pos)
	return best + (-best).normalized() * 45.0 * scale


func throw_time() -> float:
	return 1.2 - 0.6 * skill


func _task_rescue(dt: float) -> void:
	## Throw a lifeline to the man in the water and reel him in. Out of reach? The ship is brought round.
	var w = g.world
	var sw = rescue_target
	if sw == null or sw.mode != Data.SWIMMING:
		if sw != null and is_same(sw.lifeline, self):
			sw.lifeline = null
		rescue_target = null
		line_state = ""
		_enter("idle")
		return
	if not _go_to(_rail_post(Vector2(sw.pos)), 30.0):
		line_state = ""
		return
	working = true
	var reach: float = pos.distance_to(Vector2(sw.pos))
	if is_same(sw.lifeline, self):                  # he has the line: haul away
		if reach > LINE_RANGE * 1.4 or w.speed > 220.0:
			sw.lifeline = null
			line_state = "adjust"
			rescue_t = 0.0
			g.crew.say("%s: The line's come up short! Bring her closer!" % name)
			return
		line_state = "haul"
		var hp: Vector2 = g.ship.nearest_hull_point(Vector2(sw.pos))
		var gap: Vector2 = hp - Vector2(sw.pos)
		var step := Vector2.ZERO
		if gap.length() > 1e-6:
			step = gap.normalized() * minf((60.0 + 70.0 * skill) * dt, gap.length())
		sw.wpos += step.rotated(w.heading)
		sw.pos = w.deck_of(sw.wpos)
		if Vector2(sw.pos).distance_to(hp) < 45.0:
			sw.pull_aboard(pos)
			rescue_target = null
			line_state = ""
			add_morale(0.15)
			g.crew.say("%s hauls %s back aboard." % [name, sw.name])
		return
	if sw.lifeline != null:                         # a shipmate already has him on the line
		line_state = ""
		return
	if reach > LINE_RANGE or w.speed >= 140.0:      # out of range / still carrying way: wait for the ship to be adjusted
		rescue_t = 0.0
		line_state = "adjust"
		return
	line_state = "throw"
	rescue_t += dt
	if rescue_t >= throw_time():
		sw.lifeline = self
		line_state = "haul"
		g.crew.say("%s throws a lifeline to %s - he's got it!" % [name, sw.name])


# --- falling, swimming, dying
func _fall() -> void:
	carry = []                                      # whatever he was carrying goes with him
	_release()
	mode = Data.SWIMMING
	task = "swim"
	has_target = false
	working = false
	ordering = false
	order_hold = 0.0
	path = []
	path_goal = null
	wpos = g.world.world_of(pos)
	breath = clampf(1.0 - fatigue, 0.0, 1.0)        # stamina: swimming wears it down
	vel = Vector2.ZERO
	swim_goal = null
	lifeline = null
	wvel = Vector2.ZERO
	hit_cd = 0.0
	line_state = ""
	climb_t = 0.0
	add_morale(-0.2)
	g.crew.on_fell(self)


func _hull_push():
	## If the ship has run into a person in the water, the hull shoves him aside instead of passing over him.
	## Returns [impact 0..1, depth] on contact, otherwise null.
	var w = g.world
	var ship = g.ship
	if not ship.on_deck(pos):
		return null
	var pt: Vector2 = ship.nearest_hull_point(pos)
	var out: Vector2 = pt - pos
	var depth: float = out.length()
	if depth > 1e-6:
		out = out / depth
	else:
		out = pt.normalized() if pt.length() > 1e-6 else Vector2(0, 1)
	pos = pt + out * 12.0
	wpos = w.world_of(pos)
	var impact: float = clampf(float(w.speed) / float(w.max_speed), 0.0, 1.0)
	wvel += out.rotated(w.heading) * (30.0 + 200.0 * impact) * 0.3
	if wvel.length() > 380.0:
		wvel = wvel.limit_length(380.0)
	return [impact, depth]


func hurt_fish(amount: float, cause: String) -> void:
	## A fish strike wounds but never kills: it cannot take health below 0.15 (long-trip rule).
	hurt(maxf(0.0, minf(amount, health - 0.15)), cause)


func hurt(amount: float, cause: String = "struck by the ship") -> void:
	if mode == Data.DEAD or amount <= 0.0:
		return
	health = clampf(health - amount, 0.0, 1.0)
	if health <= 0.0:
		mode = Data.DEAD
		selected = false
		dead_t = 0.0
		lifeline = null
		g.crew.on_killed(self, cause)


func _swim(dt: float) -> void:
	var w = g.world
	var strength: float = w.waves.strength
	if lifeline != null and (lifeline.mode != Data.ABOARD or not is_same(lifeline.rescue_target, self)):
		lifeline = null
	hit_cd = maxf(hit_cd - dt, 0.0)
	var hull_pt: Vector2 = g.ship.nearest_hull_point(pos)
	var d_hull: float = pos.distance_to(hull_pt)
	var held: bool = lifeline != null
	var v := Vector2.ZERO
	# A fallen sailor does not magically know where the ship is. He scans forward using
	# his own visibility cone, and only then commits to swimming toward the hull.
	var ship_world: Vector2 = w.ship_pos
	if swim_goal == null:
		var delta_ship: Vector2 = ship_world - wpos
		var distance_ship: float = delta_ship.length()
		# Sailor facing is ship-local; transform the world bearing back into the deck frame.
		var bearing_world: float = atan2(delta_ship.y, delta_ship.x) if distance_ship > 1e-6 else float(w.heading) + facing
		var bearing: float = fposmod(bearing_world - float(w.heading), TAU)
		var diff: float = absf(Data.shortest_angle(bearing, facing))
		var sight_range: float = minf(1000.0, maxf(45.0, float(g.weather.visibility_km()) * VISIBILITY_UNITS_PER_KM))
		if distance_ship <= sight_range and diff <= VIEW_HALF_ANGLE:
			swim_goal = ship_world
			g.crew.say("%s spots the ship through the spray and starts swimming for the hull." % name)
		else:
			# Slow scan while treading water; wave drift remains active.
			facing = fposmod(facing + 0.45 * dt, TAU)
	else:
		swim_goal = ship_world
	var goal = swim_goal if swim_goal != null else wpos
	var to_goal: Vector2 = Vector2(goal) - wpos
	if not held and swim_goal != null and to_goal.length() > 15.0:
		v = to_goal.normalized() * 90.0 * lerpf(1.0, 0.25, fatigue) * lerpf(0.6, 1.0, health)
	var drift: Vector2 = Vector2(1, 0).rotated(w.wave_direction) * (12.0 + 40.0 * strength) * float(w.scale) * 0.33
	wvel *= exp(-2.0 * dt)
	wpos += (v + drift + wvel) * dt
	pos = w.deck_of(wpos)
	var hit = _hull_push()                          # the ship pushes him aside; a fast ship hurts
	if hit != null and hit[0] > 0.12:
		var impact: float = hit[0]
		var depth: float = hit[1]
		hurt(0.25 * impact * dt)                    # grinding along the hull
		if mode != Data.SWIMMING:
			return
		if hit_cd <= 0.0:
			hit_cd = 0.7
			var run_over: bool = depth > 30.0
			hurt(0.04 + 0.45 * impact + (0.15 if run_over else 0.0))
			if mode != Data.SWIMMING:
				return
			if time - hit_say > 6.0:
				hit_say = time
				var how: String = "run down by the ship" if (run_over or impact > 0.5) else "struck by the hull"
				g.crew.say("%s is %s!" % [name, how])
	var want: Vector2 = Vector2(w.deck_of(goal)) - pos
	if want.length() > 5.0:
		facing = _lerp_angle(facing, atan2(want.y, want.x), 1.0 - exp(-6.0 * dt))
	# Swimming never drowns him outright: it wears him out. Holding a line costs almost nothing.
	var rate: float
	if held:
		rate = 0.0015
	else:
		rate = (1.0 / 110.0) * (1.0 + strength) * (1.0 + 0.6 * (1.0 - health)) * (1.0 if v.length() > 1.0 else 0.6)
	fatigue = clampf(fatigue + rate * dt, 0.0, 1.0)
	breath = 1.0 - fatigue
	if fatigue >= 1.0 and not held:                 # too tired to keep his head up
		mode = Data.DEAD
		selected = false
		dead_t = 0.0
		lifeline = null
		g.crew.on_drowned(self)
		return
	if d_hull < 110.0 and float(w.speed) < 90.0:
		climb_t += dt
		if climb_t >= 3.0 - 1.5 * skill:
			climb_to = _rail_post(pos)
			mode = Data.CLIMBING
			lifeline = null
	else:
		climb_t = maxf(climb_t - dt, 0.0)


func pull_aboard(from_pos: Vector2) -> void:
	if mode == Data.SWIMMING:
		climb_to = from_pos + Vector2(randf_range(-20.0, 20.0), randf_range(-20.0, 20.0))
		mode = Data.CLIMBING
		lifeline = null


func _climb(dt: float) -> void:
	pos = pos.lerp(climb_to, 1.0 - exp(-8.0 * dt))
	if pos.distance_to(climb_to) < 12.0:
		pos = climb_to
		mode = Data.ABOARD
		half_drowned = true
		task = "idle"
		vel = Vector2.ZERO
		swim_goal = null
		fatigue = clampf(fatigue + 0.25, 0.0, 1.0)
		add_morale(-0.1)
		order_hold = 0.0
		g.crew.on_back(self)


func _dead(dt: float) -> void:
	var w = g.world
	dead_t += dt
	wvel *= exp(-2.0 * dt)
	wpos += (Vector2(1, 0).rotated(w.wave_direction) * (12.0 + 40.0 * float(w.waves.strength)) * float(w.scale) * 0.2 + wvel) * dt
	pos = w.deck_of(wpos)
	_hull_push()                                    # the ship doesn't pass over the body either


# --- sailor_motion.py helpers (static; Sailor calls these as motion.* in the Python)
static func approach(cur: float, target_value: float, rate: float, dt: float) -> float:
	## Move cur toward target by at most rate*dt (linear, frame-rate independent).
	var step: float = rate * dt
	if absf(target_value - cur) <= step:
		return target_value
	return cur + step if target_value > cur else cur - step


static func classify_brace(abs_roll_deg: float, flooding: float, moving: bool) -> String:
	if abs_roll_deg >= BALANCE["grab_rail_roll_deg"] or flooding > BALANCE["grab_rail_flooding"]:
		return BRACE_GRAB
	if abs_roll_deg >= BALANCE["brace_walk_roll_deg"] and moving:
		return BRACE_WALK_MODE
	return BRACE_NONE


static func lean_angle_deg(brace_value: float, roll_deg: float) -> float:
	## B4 render lean: about -0.7 x roll at full brace.
	return -0.7 * clampf(brace_value, 0.0, 1.0) * roll_deg


static func select_anim(speed: float, brace_value: float, task_name: String) -> String:
	if brace_value >= 0.7:
		return BRACE_HOLD
	if speed >= 0.05:
		return BRACE_WALK if brace_value >= 0.3 else WALK
	if task_name in CROUCH_TASKS:
		return WORK_CROUCH
	if task_name in WATCH_TASKS:
		return STAND_WATCH
	return IDLE_SWAY


static func stagger_impulse(roll_rate_deg_s: float, brace_value: float) -> float:
	## Signed lateral (+y) velocity impulse opposing the roll rate, capped.
	if brace_value >= 0.5 or absf(roll_rate_deg_s) < BALANCE["stagger_roll_rate_deg_s"]:
		return 0.0
	var mag: float = clampf(absf(roll_rate_deg_s) * BALANCE["stagger_gain"] * (1.0 - brace_value), 0.0, BALANCE["stagger_cap"])
	return -mag * signf(roll_rate_deg_s)
