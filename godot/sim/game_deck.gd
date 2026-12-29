extends "res://sim/game_engine.gd"
## Deck side: stations and the helm, wheelhouse exits, separation of crew, hatches, the deck catch,
## blood, the bucket line, muster, anchor, sea hazards and man-overboard (lifeline and ship turn only).
## Port of game.py. The hose wash, radio, boat launch and rescue-operation code are left out.


# --- crew separation ---

func separate_crew() -> void:
	var crew_list: Array = []
	for s in sailors:
		if s.mode == Data.ABOARD and not (s.sleeping_in_bunk and s.task == "rest"):
			crew_list.append(s)
	for i in range(crew_list.size()):
		for j in range(i + 1, crew_list.size()):
			var a = crew_list[i]
			var b = crew_list[j]
			if a.level != b.level or a.ladder != null or b.ladder != null:
				continue
			var d: Vector2 = a.pos - b.pos
			var dist: float = d.length()
			var min_d: float = a.body_r + b.body_r
			if dist >= min_d:
				continue
			var n: Vector2
			if dist > 1e-6:
				n = d / dist
			else:
				n = Vector2(1, 0).rotated(randf_range(0.0, TAU))
			var over: float = min_d - dist
			var wa: float = 3.0 if (a.working or a.at_post or a.at_engine) else 1.0
			var wb: float = 3.0 if (b.working or b.at_post or b.at_engine) else 1.0
			a.pos += n * over * (wb / (wa + wb))
			b.pos -= n * over * (wa / (wa + wb))
			var rel: float = (a.vel - b.vel).dot(n)
			if rel < 0.0:
				a.vel -= n * rel * (wb / (wa + wb))
				b.vel += n * rel * (wa / (wa + wb))
	for s in crew_list:
		if s.ladder == null:
			var res: Array = ship.collide(s.pos, s.vel, s.radius, s.level)
			s.pos = res[0]
			s.vel = res[1]


# --- finding crew ---

func _first_with_role(role: int):
	for s in sailors:
		if s.role == role:
			return s
	return null


func _find_aboard(role: int, exclude, skip_radio: bool):
	for x in sailors:
		if x.role == role and x.mode == Data.ABOARD and x != exclude and (not skip_radio or x != radio_operator):
			return x
	return null


# --- helm and wheelhouse ---

func can_enter_wheelhouse(sailor) -> bool:
	## Only the current helm operator and the radio operator may enter.
	return sailor != null and sailor.mode == Data.ABOARD and (sailor == helm_operator or sailor == radio_operator)


func wheelhouse_goal_allowed(sailor, goal) -> bool:
	## A station keeper can route only to their own station.
	if not can_enter_wheelhouse(sailor):
		return false
	var g: Vector2 = Vector2(goal)
	if sailor == helm_operator:
		var target: Vector2 = ship.wheelhouse_stations["helm"]
		return g.distance_to(target) <= 42.0
	return false


func _set_helm_operator(operator) -> bool:
	## Only the captain or the veteran may hold the helm.
	# game.py tests `operator is radio_operator` here, which also returns early when both are
	# None. The radio is left out, so that would block clearing the helm. Only a real operator is refused.
	if operator != null and operator == radio_operator:
		return false
	if operator != null and (operator.mode != Data.ABOARD
			or (operator.role != Data.CAPTAIN and operator.role != Data.VETERAN)):
		return false
	var old = helm_operator
	if old == operator:
		return true
	if old != null and old != _first_with_role(Data.CAPTAIN):
		old._release()
		old.duty = _helm_previous_duty
		old.ordering = false
		old.order_hold = 0.0
		old.task = "idle"
		old.think_t = 0.0
	if operator != null and operator.role != Data.CAPTAIN:
		_helm_previous_duty = operator.duty if operator.duty != "post" else ""
		operator._release()
		operator.duty = "post"
		operator.ordering = false
		operator.order_hold = 0.0
		operator.task = "idle"
		operator.think_t = 0.0
	helm_operator = operator
	var captain = _first_with_role(Data.CAPTAIN)
	if captain != null:
		captain.duty = "rest" if captain_resting else ""
		captain.ordering = false
		captain.order_hold = 0.0
		captain.task = "idle"
		captain.think_t = 0.0
	if operator != null:
		operator.think_t = 0.0
	# A relieved helmsman must physically leave the wheelhouse.
	if (old != null and old != operator and old.mode == Data.ABOARD and old.level == Data.WHEELHOUSE):
		old.order_to(ship.markers["rest_spot"], Data.MAIN)
	if old != null and old.role == Data.CAPTAIN and operator != null and operator != old:
		crew.say("Captain: I'm taking a rest. %s has the helm." % operator.name)
	elif operator != null and operator.role == Data.CAPTAIN and old != null and old != operator:
		crew.say("Captain: I'm back on watch. %s is relieved." % old.name)
	return true


func _update_station_roles(dt: float = 0.0) -> void:
	## Keep the helm exclusive, and use the veteran as the captain's relief.
	# A muster is a ship-wide order: station automation must not send the watch back to its posts.
	if muster_active:
		helm_operator = null
		radio_duty_active = false
		radio_operator = null
		return
	var captain = _first_with_role(Data.CAPTAIN)
	if captain != null and captain.mode == Data.ABOARD:
		if captain.duty == "rest" and not captain_resting:
			captain_resting = true
			captain_rest_elapsed = 0.0
		if not captain_resting and captain.fatigue >= 0.78:
			captain_resting = true
			captain_rest_elapsed = 0.0
		if captain_resting:
			if captain.duty != "rest":
				captain.duty = "rest"
				captain.ordering = false
				captain.order_hold = 0.0
				captain.think_t = 0.0
			var rest_pos: Vector2 = ship.markers["rest_spot"]
			if captain.sleeping_in_bunk and captain.level == Data.BELOW:
				captain_rest_elapsed += maxf(0.0, dt)
			elif captain.level == Data.MAIN and captain.pos.distance_to(rest_pos) < 85.0:
				captain_rest_elapsed += maxf(0.0, dt)
			if captain_rest_elapsed >= 6.0 and captain.fatigue <= 0.20:
				captain_resting = false
				captain_rest_elapsed = 0.0
				captain.duty = ""
		elif captain.duty == "rest":
			captain.duty = ""
	if captain_resting or captain == null or captain.mode != Data.ABOARD:
		# Only the veteran is qualified as relief.
		var relief = relief_helmsman
		if relief != null and relief.mode == Data.ABOARD and relief != radio_operator:
			_set_helm_operator(relief)
		elif helm_operator != null and helm_operator.mode != Data.ABOARD:
			_set_helm_operator(null)
	else:
		_set_helm_operator(captain)


func _recover_wheelhouse_exit(sailor) -> bool:
	## Retry a blocked wheelhouse exit; after a second failed route, use the ladder itself.
	if sailor == null or sailor.mode != Data.ABOARD or sailor.level != Data.WHEELHOUSE or sailor.ladder != null:
		return false
	var link = null
	for lk in ship.links:
		if lk.ends.has(Data.WHEELHOUSE) and lk.ends.has(Data.MAIN):
			link = lk
			break
	if link == null:
		return false
	if sailor == helm_operator:
		var captain = _find_aboard(Data.CAPTAIN, sailor, false)
		var veteran = _find_aboard(Data.VETERAN, sailor, true)
		if sailor.role == Data.CAPTAIN:
			if veteran != null:
				captain_resting = true
				captain_rest_elapsed = 0.0
				sailor.duty = "rest"
				_set_helm_operator(veteran)
			else:
				captain_resting = true
				_set_helm_operator(null)
		elif captain != null and not captain_resting:
			_set_helm_operator(captain)
		else:
			_set_helm_operator(null)
	sailor._release()
	sailor.wheelhouse_exit_attempts += 1
	var entry: Vector2 = ship.wheelhouse_floor_point(link.pos(Data.WHEELHOUSE))
	if sailor.wheelhouse_exit_attempts >= 2:
		# Last resort: reposition only to the wheelhouse's own ladder landing.
		sailor.pos = Vector2(entry)
		sailor.vel = Vector2.ZERO
		sailor.has_target = false
		sailor.ordering = false
		sailor.path = []
		sailor.path_goal = null
		sailor.task = "idle"
		sailor.duty = ""
		sailor.start_climb(link)
		crew.say("Crew: The wheelhouse passage was blocked; clearing the ladder landing to get out safely.")
		return true
	sailor.task = "order"
	sailor.order_goal = Vector2(link.pos(Data.MAIN))
	sailor.order_level = Data.MAIN
	sailor.order_planned = false
	sailor.ordering = true
	sailor.order_hold = 999.0
	sailor.think_t = 0.0
	sailor.target = Vector2(entry)
	sailor.has_target = true
	sailor.path = sailor._plan_path(sailor.pos, entry, Data.WHEELHOUSE)
	if sailor.path.is_empty():
		sailor.path = [Vector2(entry)]
	sailor.path_goal = Vector2(entry)
	sailor.stuck_t = 0.0
	crew.say("Crew: The wheelhouse exit is blocked; trying the ladder route again.")
	return true


func request_wheelhouse_exit(sailor, destination = null, link = null) -> bool:
	## Hand over a station safely, then route the sailor out through the wheelhouse ladder.
	if sailor == null or sailor.mode != Data.ABOARD or sailor.level != Data.WHEELHOUSE:
		return false
	if sailor == helm_operator:
		var captain = _find_aboard(Data.CAPTAIN, sailor, false)
		var veteran = _find_aboard(Data.VETERAN, sailor, true)
		if sailor.role == Data.CAPTAIN:
			if veteran != null:
				captain_resting = true
				captain_rest_elapsed = 0.0
				sailor.duty = "rest"
				_set_helm_operator(veteran)
			else:
				captain_resting = true
				_set_helm_operator(null)
			destination = ship.markers["rest_spot"]
		elif captain != null and not captain_resting:
			_set_helm_operator(captain)
		else:
			_set_helm_operator(null)
	if link != null and sailor.pos.distance_to(link.pos(sailor.level)) <= ship.LINK_REACH:
		sailor._release()
		sailor.ordering = false
		sailor.order_hold = 0.0
		sailor.start_climb(link)
		sailor.wheelhouse_exit_elapsed = 0.0
		sailor.wheelhouse_exit_attempts = 0
		return true
	var goal: Vector2 = Vector2(destination) if destination != null else Vector2(ship.markers["rest_spot"])
	sailor.order_to(goal, Data.MAIN)
	sailor.wheelhouse_exit_elapsed = 0.0
	sailor.wheelhouse_exit_attempts = 0
	return true


# --- man overboard: lifeline or ship turn only (no launch) ---

func _switch_rescue_to_ship_turn(message: String) -> void:
	mob_rescue_mode = "ship_turn"
	world.rescue_to = null
	rescue_engineer = null
	crew.say(message)


func begin_mob_rescue(swimmer) -> void:
	## Called only after a real sighting. All stop comes first.
	if swimmer == null or swimmer.mode != Data.SWIMMING:
		return
	var w = world
	var was_docking: bool = w.dock_state != null
	w.brake = true
	w.throttle = 0.0
	w.destination = null
	w.route_waypoints.clear()
	w.route_origin = null
	w.route_arrival_hold = false
	w.ocean_quick_target = null
	w.rescue_to = null
	w.manual_helm = false
	w.requested_prop_direction = 1
	w.cancel_dock()
	if was_docking:
		w.dock_result = "cancelled by man overboard"
	rescue_engineer = null
	var captain_aboard: bool = false
	for s in sailors:
		if s.role == Data.CAPTAIN and s.mode == Data.ABOARD:
			captain_aboard = true
	if captain_aboard:
		crew.say("Captain: ALL STOP! Man overboard! Hold position and prepare to recover %s!" % swimmer.name)
	else:
		crew.say("Mate: ALL STOP! Captain overboard! Hold position and prepare to recover %s!" % swimmer.name)
	# If the captain was the casualty, appoint the relief before anyone is tasked.
	_update_station_roles(0.0)
	var local: Vector2 = w.deck_of(swimmer.wpos)
	var edge_distance: float = local.distance_to(ship.nearest_hull_point(local))
	if edge_distance <= DAVIT_LIFELINE_EDGE_RANGE:
		mob_rescue_mode = "lifeline"
		crew.say("The swimmer is within davit-lifeline range. Keep her stopped and throw a line.")
		return
	_switch_rescue_to_ship_turn("The swimmer is beyond davit-lifeline range. Captain is coming about: the ship will turn back slowly and bring the starboard rail to the swimmer.")


func finish_mob_rescue(swimmer, survivor: bool = true) -> void:
	## Clear the all-stop after recovery or loss of the casualty.
	rescue_engineer = null
	mob_rescue_mode = "idle"
	world.rescue_to = null
	world.destination = null
	world.throttle = 0.0
	world.manual_helm = false
	world.brake = false
	if survivor:
		crew.say("Captain: Survivor recovered. Hold position; confirm the next course before making way.")
	else:
		crew.say("Captain: Casualty lost. The vessel remains stopped.")


# --- hull, flooding and the bucket line ---

func _apply_hull_strikes(dt: float) -> void:
	## What a wave does to the hull: bows slam and lose way, beam seas kick the roll.
	var w = world
	for st in w.hull_strikes:
		var e: float = st.energy
		var side: float = {"stbd": 1.0, "port": -1.0}.get(st.zone, 0.0)
		if st.kind == "overtop":
			if st.zone == "bow":
				w.speed *= 1.0 - 0.10 * e
			roll_v += side * 0.9 * e
		else:
			if st.zone == "bow":
				w.speed *= 1.0 - 0.03 * e
			roll_v += -side * 1.4 * e
		slam_t = maxf(slam_t, 0.6 * e)
	slam_t = maxf(0.0, slam_t - dt)


func _update_flood_alerts(dt: float) -> void:
	## Crew calls for the flooding state machine, the list, and the bilge pump.
	var sh = ship
	var rep = sh.last_flood_report
	flood_msg_t = maxf(0.0, flood_msg_t - dt)
	if rep != null and rep.changed:
		var text: String = {
			"TAKING_ON_WATER": "Captain: We're taking on water. Shut every hatch and keep the bilge pump running.",
			"FLOODED": "Captain: She's flooding! Buckets to the water, hatches dogged, and get her head into it!",
			"CRITICAL": "Captain: She's going down by the weight of the water! Stand by to abandon ship!",
		}.get(rep.state, "")
		if text != "":
			crew.say(text)
			flood_msg_t = 12.0
	if absf(sh.list_trim) > 0.22 and sh.flood > 0.30 and flood_msg_t <= 0.0:
		crew.say("Captain: She's lolling %s with water on deck! Clear the scuppers and bail!" %
				("to starboard" if sh.list_trim > 0.0 else "to port"))
		flood_msg_t = 25.0
	if sh.engine_flood > 0.20 and not _pump_warn_pump and sh.pump_flow > 0.0:
		_pump_warn_pump = true
		crew.say("Engine room: Bilge pump is running and pulling on the bilge.")
	elif sh.engine_flood > 0.30 and sh.pump_flow <= 0.0 and flood_msg_t <= 0.0:
		crew.say("Engine room: No power to the bilge pump! Get the diesel back, or bucket her out!")
		flood_msg_t = 30.0
	if sh.engine_flood < 0.05:
		_pump_warn_pump = false


func _bucket_water_needed() -> bool:
	## Hysteresis, so the bucket team does not start and stop in rough weather.
	if ship.bucket_count < 2:
		return false
	# Long-trip rule: nobody stands in a bucket line at the open stern in a storm. The scuppers must do the work.
	if world.waves.strength > (Data.STORM_OVER if storm_rule else Data.STORM_SEA):
		storm_rule = true
		return false
	storm_rule = false
	# Long-trip rule: the stern bucket line is not started for a little water in ordinary seas. Python: start at
	# wet > 0.66 or flood > 0.28, keep at wet > 0.48 or flood > 0.12. Now start at wet > 0.80 or flood > 0.45.
	if bucket_chain_active:
		return ship.wet > 0.60 or ship.flood > 0.25
	return ship.wet > 0.80 or ship.flood > 0.45


func _bucket_priority(task) -> int:
	return {"bucket": 0, "idle": 1, "clean": 2, "rest": 3, "social": 4, "order": 5, "post": 6}.get(task, 7)


func _bucket_sort_before(a, b) -> bool:
	var pa: int = _bucket_priority(a.task)
	var pb: int = _bucket_priority(b.task)
	if pa != pb:
		return pa < pb
	var sa: int = 0 if a.bucket_slot != null else 1
	var sb: int = 0 if b.bucket_slot != null else 1
	if sa != sb:
		return sa < sb
	return str(a.name) < str(b.name)


func _update_bucket_chain(dt: float) -> void:
	## Assign deckhands, send them to the stern, and remove water only while the line works.
	bucket_work_t = maxf(0.0, bucket_work_t - dt)
	bucket_log_t = maxf(0.0, bucket_log_t - dt)
	var need_line: bool = _bucket_water_needed()
	var excluded: Array = ["set", "haul", "engine", "rescue", "rush", "muster", "gaff", "dress"]
	var candidates: Array = []
	if need_line:
		for sailor in sailors:
			if (sailor.mode != Data.ABOARD or sailor.level != Data.MAIN or sailor.ladder != null
					or sailor.health <= 0.35 or sailor.role == Data.CAPTAIN
					or sailor == helm_operator or sailor == radio_operator
					or excluded.has(sailor.task) or ["engine", "haul", "set", "radio"].has(sailor.duty)
					or (sailor.relieved and not line.relief_exempt(sailor))):
				continue
			candidates.append(sailor)
	candidates.sort_custom(_bucket_sort_before)
	var team_size: int = mini(3, mini(ship.bucket_count, candidates.size())) if need_line else 0
	var team: Array = candidates.slice(0, team_size) if team_size >= 2 else []
	var old_team: Array = bucket_chain_hands.duplicate()
	for sailor in old_team:
		if not team.has(sailor):
			sailor.bucket_slot = null
			if sailor.task == "bucket":
				sailor._enter("idle")
				sailor.think_t = 0.0
	var was_active: bool = bucket_chain_active
	bucket_chain_hands = team
	bucket_chain_active = team.size() >= 2
	for slot in range(team.size()):
		var member = team[slot]
		member.bucket_slot = slot
		if member.task != "bucket":
			member._enter("bucket")
			member.think_t = 0.0
	if bucket_chain_active and not was_active:
		crew.say("Deckhands grab buckets and move into position to form a line at the stern.")
	elif was_active and not bucket_chain_active:
		crew.say("The deck bucket line breaks off; the standing water is under control or too few hands remain.")

	var working: Array = []
	for s in team:
		if s.task == "bucket" and s.working and s.mode == Data.ABOARD and s.level == Data.MAIN:
			var slot_n: float = float(s.bucket_slot if s.bucket_slot != null else 0)
			var spot: Vector2 = Vector2(-ship.length * 0.5 + 100.0, (slot_n - 1.0) * 52.0)
			if s.pos.distance_to(spot) < 45.0:
				working.append(s)
	if bucket_chain_active and working.size() >= 2 and bucket_work_t <= 0.0:
		bucket_work_t = 1.8
		var hands: int = mini(3, working.size())
		var old_wet: float = ship.wet
		var old_flood: float = ship.flood
		# Water is removed only when at least two sailors have reached the line.
		ship.wet = maxf(0.20, ship.wet - 0.055 * hands)
		ship.flood = maxf(0.0, ship.flood - 0.018 * hands)
		if bucket_log_t <= 0.0 and (ship.wet < old_wet or ship.flood < old_flood):
			crew.say("The bucket line passes water hand-to-hand and throws it over the stern.")
			bucket_log_t = 8.0

	# The engine-room bilge and the ice hold are separate compartments.
	engine_bail_t = maxf(0.0, engine_bail_t - dt)
	if ship.engine_flood > 0.20 and engine_bail_t <= 0.0:
		engine_bail_t = 5.0
		var engine_rect: Rect2 = ship.below_rooms[0]
		var engine_hands: Array = []
		for s in sailors:
			if (s.mode == Data.ABOARD and s.level == Data.BELOW and Data.rect_has(engine_rect, s.pos)
					and s.health > 0.35 and not ["rescue", "rush", "muster"].has(s.task)):
				engine_hands.append(s)
		if not engine_hands.is_empty() and ship.bucket_count > 0:
			var before: float = ship.engine_flood
			ship.engine_flood = maxf(0.0, ship.engine_flood - 0.035 * mini(2, engine_hands.size()))
			if ship.engine_flood < before:
				crew.say("A hand below bails water from the engine-room bilge with a bucket.")
	hold_bail_t = maxf(0.0, hold_bail_t - dt)
	if ship.hold_flood > 0.12 and hold_bail_t <= 0.0:
		hold_bail_t = 5.0
		var hold_rect: Rect2 = ship.below_rooms[1]
		var hold_hands: Array = []
		for s in sailors:
			if (s.mode == Data.ABOARD and s.level == Data.BELOW and Data.rect_has(hold_rect, s.pos)
					and s.health > 0.35 and not ["rescue", "rush", "muster"].has(s.task)):
				hold_hands.append(s)
		if not hold_hands.is_empty() and ship.bucket_count > 0:
			var before2: float = ship.hold_flood
			ship.hold_flood = maxf(0.0, ship.hold_flood - 0.03 * mini(2, hold_hands.size()))
			if ship.hold_flood < before2:
				crew.say("A hand bails wash water from the ice hold; dog the hold hatches to keep it dry.")
	if ship.engine_flood > 0.65:
		engine_room_damage = minf(1.0, engine_room_damage + 0.0008 * dt)
		if randf() < 0.025 * dt:
			crew.say("Engine-room bilge is high! Bucket-bail the water before machinery suffers.")


# --- muster ---

func start_muster() -> bool:
	## Call a headcount. Eligible crew walk to the deck muster point.
	if muster_active:
		crew.say("Captain: The muster is already under way.")
		return false
	muster_active = true
	muster_elapsed = 0.0
	muster_expected = []
	muster_reports = []
	muster_unavailable = {}
	var assembly: Vector2 = Vector2(ship.markers["rest_spot"])
	var slot: int = 0
	for sailor in sailors:
		var reason = null
		if sailor.mode == Data.SHORE:
			reason = "ashore"
		elif sailor.mode == Data.DEAD:
			reason = "dead"
		elif sailor.mode == Data.SWIMMING:
			reason = "overboard / in the water"
		elif sailor.mode == Data.RESCUE_BOAT:
			reason = "on rescue boat"
		elif sailor.mode == Data.CLIMBING or sailor.ladder != null:
			reason = "on a ladder"
		elif sailor.health < 0.25:
			reason = "too badly injured"
		elif sailor.task == "rest" and sailor.fatigue >= 0.92:
			reason = "exhausted / resting"
		if reason != null:
			muster_unavailable[sailor.name] = reason
			continue
		if sailor.mode != Data.ABOARD:
			muster_unavailable[sailor.name] = "not aboard"
			continue
		muster_expected.append(sailor)
		var offset: Vector2 = Vector2((slot % 3 - 1) * 58.0, (float(slot / 3) - 0.5) * 46.0)
		sailor.muster_target = assembly + offset
		slot += 1
		sailor._enter("muster")
		sailor.think_t = 999.0
	crew.say("Captain: HEADCOUNT! All available hands to the main-deck muster point. Report in!")
	if muster_expected.is_empty():
		_finish_muster()
	return true


func _muster_arrive(sailor) -> void:
	if muster_active and muster_expected.has(sailor) and not muster_reports.has(sailor):
		muster_reports.append(sailor)
		crew.say("%s reports for headcount." % sailor.name)


func _update_muster(dt: float) -> void:
	if not muster_active:
		return
	muster_elapsed += dt
	for sailor in muster_expected.duplicate():
		if sailor.mode != Data.ABOARD:
			if sailor.mode == Data.SWIMMING:
				muster_unavailable[sailor.name] = "overboard / in the water"
			elif sailor.mode == Data.DEAD:
				muster_unavailable[sailor.name] = "dead"
			else:
				muster_unavailable[sailor.name] = "no longer aboard"
			muster_expected.erase(sailor)
			muster_reports.erase(sailor)
		elif sailor.health < 0.25 and not muster_reports.has(sailor):
			muster_unavailable[sailor.name] = "too badly injured"
			muster_expected.erase(sailor)
	var pending: Array = []
	for s in muster_expected:
		if not muster_reports.has(s):
			pending.append(s)
	if pending.is_empty():
		_finish_muster()
	elif muster_elapsed >= 60.0:
		for s in pending:
			muster_unavailable[s.name] = "unable to reach muster point"
		_finish_muster()


func _finish_muster() -> void:
	if not muster_active:
		return
	var reports_n: int = muster_reports.size()
	var groups: Dictionary = {}
	for name_key in muster_unavailable.keys():
		var reason = muster_unavailable[name_key]
		if not groups.has(reason):
			groups[reason] = []
		groups[reason].append(name_key)
	var parts: Array = []
	var priority: Array = ["ashore", "on helm watch", "on radio watch", "on engine watch",
			"responding to man overboard", "too badly injured", "exhausted / resting",
			"on a ladder", "overboard / in the water", "dead", "unable to reach muster point",
			"not aboard", "no longer aboard"]
	for reason in priority:
		var names: Array = groups.get(reason, [])
		if not names.is_empty():
			parts.append("%s: %s" % [reason, ", ".join(PackedStringArray(names))])
	for reason in groups.keys():
		if not priority.has(reason) and not groups[reason].is_empty():
			parts.append("%s: %s" % [reason, ", ".join(PackedStringArray(groups[reason]))])
	var detail: String = "; ".join(PackedStringArray(parts)) if not parts.is_empty() else "everyone available reported"
	crew.say("Headcount complete: %d reported in, %d accounted separately (%s)." %
			[reports_n, muster_unavailable.size(), detail])
	for name_key in crew.status.keys():
		var st: String = crew.status[name_key]
		if st != "aboard" and st != "shore":
			crew._mark(name_key, true)
	for sailor in sailors:
		sailor.muster_target = null
		if sailor.task == "muster":
			sailor._enter("idle")
			sailor.think_t = 0.0
	muster_active = false
	muster_elapsed = 0.0


# --- anchor ---

func toggle_anchor() -> bool:
	## Drop or weigh anchor. Deploying cancels travel orders and arrests drift.
	if tow_transit_active:
		crew.say("Captain: We are under tow; the anchor cannot be worked until the tug releases us.")
		return false
	anchor_deployed = not anchor_deployed
	var w = world
	if anchor_deployed:
		w.destination = null
		w.route_waypoints.clear()
		w.route_origin = null
		w.route_arrival_hold = false
		w.ocean_quick_target = null
		w.cancel_dock()
		w.throttle = 0.0
		w.speed = minf(w.speed, 8.0)
		w.manual_helm = false
		w.brake = true
		crew.say("Captain: Let go the anchor. Cancel the course and hold position.")
		radio_message = "ANCHOR DOWN - DRIFT REDUCED"
	else:
		w.brake = false
		crew.say("Captain: Weigh anchor. Ready to manoeuvre.")
		radio_message = "ANCHOR UP"
	radio_message_t = 5.0
	return true


# --- sea hazards and the deck catch ---

func _sea_hazards(dt: float) -> void:
	## A heeling deck slides loose fish about. A heavy roll can sweep an unclipped man over the rail.
	var sh = ship
	var tilt: float = eff_tilt()
	if tilt > 0.18:
		for it in items:
			it.pos += sh.slope * ((tilt - 0.18) * 320.0 * dt)
	if harness or tilt < 0.36:
		return
	for sl in sailors:
		if sl.mode != Data.ABOARD or sl.level != Data.MAIN:
			continue
		var best = null
		var bd: float = 1e9
		for edge in sh.open_edges:
			var c: Vector2 = Data.closest_on_seg(sl.pos, edge[0], edge[1])
			var d: float = sl.pos.distance_to(c)
			if d < bd:
				best = c
				bd = d
		if best == null or bd > 70.0:
			continue
		var p: float = 0.10 * (tilt - 0.36) + 0.03 * clampf(sh.wash_push(sl.pos).length(), 0.0, 1.0)
		if randf() < p * dt:
			var out: Vector2 = best.normalized() if best.length() > 1e-6 else Vector2(0, 1)
			sl.pos = best + out * 40.0
			sl.vel = out * 120.0
			crew.say("A sea sweeps %s over the rail!" % sl.name)


func find_loose_fish(s):
	var best = null
	var best_d: float = 1e18
	for it in items:
		if it.free_for(s):
			var d: float = s.pos.distance_to(it.pos)
			if d < best_d:
				best = it
				best_d = d
	return best


func _update_deck_fish(dt: float) -> void:
	## Deck catch deteriorates, and a live unsecured fish thrashes into nearby hands.
	for item in items.duplicate():
		item.thrash_anim = maxf(0.0, item.thrash_anim - dt * 1.8)
		if not item.fish.alive:
			continue
		item.thrash_timer -= dt
		if item.thrash_timer > 0.0:
			continue
		item.thrash_timer = randf_range(5.5, 9.0)
		item.thrash_count += 1
		item.thrash_anim = 1.0
		var fish = item.fish
		crew.say("The live %s thrashes on deck!" % fish.name)

		# Reinforce an existing slime patch rather than adding a second hazard.
		var patch = null
		for p in patches:
			if p.kind == "slime" and p.pos.distance_to(item.pos) < p.radius + 35.0:
				patch = p
				break
		if patch == null:
			patches.append(load(PATCH_SCRIPT).new(item.pos, "slime", 55.0))
		else:
			patch.radius = minf(120.0, patch.radius + 6.0)
			patch.life = minf(360.0, patch.life + 25.0)
			patch.age = maxf(0.0, patch.age - 8.0)
			patch.grip = minf(patch.grip, 0.12)

		var nearby: Array = []
		for sailor in sailors:
			if sailor.mode != Data.ABOARD or sailor.level != Data.MAIN or sailor.ladder != null:
				continue
			var distance: float = sailor.pos.distance_to(item.pos)
			if distance < 112.0:
				nearby.append([distance, sailor])
		nearby.sort_custom(func(a, b): return a[0] < b[0])
		var damaged: float = 0.0
		var damage_budget: float = 0.025
		for pair in nearby.slice(0, 2):
			var near_dist: float = pair[0]
			var hand = pair[1]
			var severity: float = clampf((112.0 - near_dist) / 112.0, 0.0, 1.0)
			var direction: Vector2 = hand.pos - item.pos
			if direction.length() < 1e-5:
				direction = Vector2(1, 0).rotated(randf_range(0.0, TAU))
			else:
				direction = direction.normalized()
			hand.vel += direction * (55.0 + 100.0 * severity)
			# A shove delays optional work; safety-critical station and rescue tasks keep control.
			if ["clean", "social", "rest", "idle", "order"].has(hand.task):
				hand._enter("idle")
				hand.think_t = minf(hand.think_t, 0.1)
			var handling_hit: float = fish.damage_from_handling(minf(damage_budget, 0.004 + 0.010 * severity))
			damage_budget = maxf(0.0, damage_budget - handling_hit)
			damaged += handling_hit
			if hand.hit_cd <= 0.0:
				hand.hurt_fish(0.008 + 0.025 * severity, "struck by a thrashing %s" % fish.name)
				hand.hit_cd = 1.0
				var on_slime: bool = false
				for p2 in patches:
					if p2.kind == "slime" and p2.pos.distance_to(hand.pos) < p2.radius:
						on_slime = true
				if hand.grip_mult < 0.5 or on_slime:
					crew.say("%s slips on fish slime and is shoved aside!" % hand.name)
				else:
					crew.say("%s is shoved by the thrashing %s!" % [hand.name, fish.name])
		if damaged > 0.0:
			crew.say("Rough handling bruises the %s; quality falls to %d%%." % [fish.name, int(round(fish.quality * 100.0))])


# --- blood: cutting splashes the table and the deck round it ---

func splash_blood(pos: Vector2, n: int, _spread: float = 60.0) -> void:
	for _i in range(n):
		if splats.size() < 160:
			var v: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * randf_range(40.0, 140.0)
			splats.append([pos + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)), v, 0.0,
					randf_range(14.0, 28.0), randf_range(2.0, 5.0)])


func add_blood(pos: Vector2, amount: float) -> void:
	for p in patches:
		if p.kind == "blood" and p.pos.distance_to(pos) < 45.0:
			p.radius = minf(p.radius + 7.0 * amount, 80.0)
			p.age = minf(p.age, 20.0)
			p.cleaning = maxf(p.cleaning - 0.2, 0.0)
			return
	var blood_count: int = 0
	for p in patches:
		if p.kind == "blood":
			blood_count += 1
	if blood_count < 12:
		patches.append(load(PATCH_SCRIPT).new(pos, "blood", randf_range(20.0, 32.0) * (0.7 + 0.5 * amount)))


func cut_blood(stand: Vector2, amount: float) -> void:
	table_blood = minf(1.0, table_blood + 0.3 * amount)
	splash_blood(stand + Vector2(randf_range(-15.0, 15.0), 26.0), int(5 + 4 * amount))
	add_blood(stand + Vector2(randf_range(-40.0, 40.0), randf_range(-4.0, 14.0)), amount)


# --- hatches and ice trim ---

func pick_hatch() -> int:
	## Alternate between open hatch covers when possible. If none is open, pick the next one.
	var order: Array = [hatch_flip, 1 - hatch_flip]
	var i: int = order[0]
	for idx in order:
		if ship.hatch_is_open("hold_%d" % (idx + 1)):
			i = idx
			break
	hatch_flip = 1 - i
	return i


func _hatch_in_use(key: String, except_sailor = null) -> bool:
	## A hatch cannot be dogged while anyone is in its ladder animation.
	for person in sailors:
		if person == except_sailor or person.ladder == null:
			continue
		var link = person.ladder.get("link")
		if link != null and ship.hatch_key_for_link(link) == key:
			return true
	return false


func _nearest_hatch_action(sailor):
	if sailor == null or sailor.mode != Data.ABOARD or sailor.ladder != null:
		return null
	var candidates: Array = []
	for row in ship.hatch_interaction_points(sailor.level):
		var key = row[0]
		var label = row[1]
		var pos: Vector2 = row[2]
		if sailor.level == Data.BELOW:
			# The engine room and the ice hold are bulkheaded off from one another.
			var nav = ship.maps[Data.BELOW]
			if not nav.connected(sailor.pos, pos):
				continue
		var distance: float = sailor.pos.distance_to(pos)
		if distance <= 56.0:
			candidates.append([distance, key, label, pos])
	var best = null
	for c in candidates:
		if best == null or c[0] < best[0]:
			best = c
	return best


func _start_hatch_action(sailor, key: String, automatic: bool = false) -> bool:
	if sailor == null or sailor.mode != Data.ABOARD or sailor.ladder != null or sailor.deck_action != null:
		return false
	var opening: bool = not ship.hatch_is_open(key)
	if not opening and _hatch_in_use(key, sailor):
		if not automatic:
			crew.say("Someone is still on that ladder. Wait before dogging the hatch.")
		return false
	if automatic:
		# A crew member opens a cover only at its landing, and dogs it again after crossing.
		var links: Array = []
		for lk in ship.links:
			if ship.hatch_key_for_link(lk) == key and lk.ends.has(sailor.level):
				links.append(lk)
		if not links.is_empty():
			var nearest: float = INF
			for lk2 in links:
				nearest = minf(nearest, sailor.pos.distance_to(lk2.pos(sailor.level)))
			if nearest > 62.0:
				return false
	sailor.deck_action = {"kind": "hatch", "key": key, "opening": opening,
			"automatic": automatic, "elapsed": 0.0, "duration": 1.35}
	sailor.vel = Vector2.ZERO
	if not automatic:
		sailor.has_target = false
	if automatic and opening:
		sailor.auto_close_hatch = key
	return true


func toggle_nearby_hatch(sailor) -> bool:
	var nearest = _nearest_hatch_action(sailor)
	if nearest == null:
		crew.say("Captain: Stand within arm's reach of an engine or hold hatch to work its dogs. (U)")
		return false
	var key: String = nearest[1]
	var label: String = nearest[2]
	if sailor.deck_action != null:
		crew.say("Finish the current job before working another hatch.")
		return false
	if not _start_hatch_action(sailor, key, false):
		return false
	var opening: bool = not ship.hatch_is_open(key)
	crew.say("%s: %s %s." % [sailor.name, "Opening" if opening else "Dogging", label])
	return true


func _finish_deck_action(sailor) -> void:
	var action = sailor.deck_action
	if action == null:
		return
	var kind: String = action["kind"]
	if kind == "hatch":
		var key: String = action["key"]
		var opening: bool = bool(action["opening"])
		if not opening and _hatch_in_use(key, sailor):
			crew.say("Someone is still on the ladder; the hatch stays open.")
			sailor.deck_action = null
			return
		ship.hatch_states[key] = opening
		hatch_ordered[key] = opening and not bool(action.get("automatic", false))
		var label: String = {"engine": "engine-room hatch", "hold_1": "aft ice-hold hatch",
				"hold_2": "forward ice-hold hatch"}.get(key, key)
		if action.get("automatic", false):
			if opening:
				sailor.auto_close_hatch = key
			elif sailor.auto_close_hatch == key:
				sailor.auto_close_hatch = null
			record_log_entry("%s %s the %s automatically." % [sailor.name, "opened" if opening else "closed", label])
		else:
			crew.say("%s: %s the %s." % [sailor.name, "Hatch open" if opening else "Hatch dogged shut", label])
			record_log_entry("%s %s the %s." % [sailor.name, "opened" if opening else "dogged shut", label])
	elif kind == "ice_trim":
		if ice <= 0.0:
			crew.say("There is no ice left to trim. The hold is warming.")
		elif ship.hold_flood > 0.45:
			crew.say("Too much water is in the ice hold to trim safely. Dog the hatch and bail it first.")
		else:
			ice_trimmed_time = 180.0
			hold_temp = minf(hold_temp, 0.25)
			crew.say("%s levels the flake ice around the catch. The hold should stay colder and use less ice for a while." % sailor.name)
			record_log_entry("Ice hold flake ice trimmed and packed around the catch; cooling efficiency improved for three minutes.")
	sailor.deck_action = null


func start_ice_trim(sailor) -> bool:
	if sailor == null or sailor.mode != Data.ABOARD or sailor.level != Data.BELOW or sailor.ladder != null:
		crew.say("Captain: Ice trimming is done inside the below-deck ice hold. (V)")
		return false
	if not Data.rect_has(ship.below_rooms[1], sailor.pos):
		crew.say("%s: I need to be inside the ice hold to trim the flake ice." % sailor.name)
		return false
	if sailor.deck_action != null:
		return false
	sailor.deck_action = {"kind": "ice_trim", "elapsed": 0.0, "duration": 3.2}
	sailor.vel = Vector2.ZERO
	crew.say("%s starts trimming and leveling the flake ice around the catch." % sailor.name)
	return true


func _dog_loose_hatches(dt: float) -> void:
	## Long-trip rule, not in the Python game: a man who opened a hatch and was then called to other work left it
	## open for good, and one such hatch filled the hold and sank her. Any hand dogs it after HATCH_LOOSE_S.
	## A hatch the player ordered open stays open, unless there is water on deck to run down it.
	for key in ship.hatch_states:
		if not ship.hatch_is_open(key) or _hatch_in_use(key):
			hatch_loose_t[key] = 0.0
			continue
		if bool(hatch_ordered.get(key, false)) and ship.flood <= 0.15:
			hatch_loose_t[key] = 0.0
			continue
		hatch_loose_t[key] = float(hatch_loose_t.get(key, 0.0)) + dt
		if hatch_loose_t[key] < Data.HATCH_LOOSE_S:
			continue
		ship.hatch_states[key] = false
		hatch_ordered[key] = false
		hatch_loose_t[key] = 0.0
		for s in sailors:
			if s.auto_close_hatch == key:
				s.auto_close_hatch = null
		record_log_entry("The %s was found open and dogged shut." % ("engine-room hatch" if key == "engine" else "ice-hold hatch"))


func _close_hatch_after_crossing(sailor, key: String) -> void:
	if not ship.hatch_states.has(key) or not ship.hatch_is_open(key):
		return
	if _hatch_in_use(key, sailor):
		return
	ship.hatch_states[key] = false
	record_log_entry("%s dogged the %s after crossing." %
			[sailor.name, "engine-room hatch" if key == "engine" else "ice-hold hatch"])


# --- captain's orders: autodock, fishing trip, return to port ---

const TRIP_DAYS := Data.TRIP_DAYS


func begin_autodock() -> bool:
	var w = world
	if w.ship_pos.distance_to(w.berth) < 90.0 and w.speed < 80.0:
		crew.say("Captain: We're already alongside.")
		arrival_done = false
		return false
	w.start_dock()
	crew.say("Captain: Autodock. Making for the quay.")
	return true


func start_fishing_trip(days = null) -> bool:
	## The captain's order to fish: stay out `days` game days.
	var d: int = TRIP_DAYS if days == null else int(days)
	var w = world
	var ln = line
	if w.dock_state != null:
		crew.say("Captain: We're still coming alongside. Ask again once she's tied up.")
		return false
	if ln.phase != Data.IDLE and not ln.auto:
		crew.say("Captain: Finish with this line first.")
		return false
	if not w.route_waypoints.is_empty():
		w.route_waypoints.clear()
		w.destination = null
		record_log_entry("Manual chart route cancelled because the fishing trip took priority.")
	if docked():
		_recall_shore_leave(true)
	ln.trip_days = d
	ln.trip_start = w.time
	ln.trip_end = w.time + d * Data.DAY_LEN
	if not ln.auto:
		ln.auto = true
		if ln.phase == Data.IDLE:
			ln.stage = "off"
			ln.dock_started = false
	crew.say("Captain: Right, we fish. %d days out, then we come home. Crew, get to it." % d)
	record_log_entry("Captain's order: fishing trip of %d days." % d)
	return true


func order_return_to_port() -> bool:
	## The captain's order to take her home. A line that is still out is hauled first.
	var w = world
	var ln = line
	if w.dock_state != null:
		crew.say("Captain: We're already making for the quay.")
		return false
	if w.ship_pos.distance_to(w.berth) < 90.0 and w.speed < 80.0:
		crew.say("Captain: We're already alongside.")
		return false
	if ln.phase != Data.IDLE:
		if not ln.auto:
			crew.say("Captain: The line is still out. Haul it first.")
			return false
		if ln.trip_end == null:
			ln.trip_days = 1
			ln.trip_start = w.time
		ln.trip_end = w.time
		crew.say("Captain: The line's still out. We haul it in, then head for port.")
		record_log_entry("Captain's order: return to port after hauling the line.")
		return true
	w.route_waypoints.clear()
	ln.auto = false
	ln.stage = "off"
	ln.dock_started = false
	ln.trip_end = null
	w.destination = null
	record_log_entry("Captain's order: return to port.")
	return begin_autodock()


func toggle_autodock() -> void:
	var w = world
	var ln = line
	if w.dock_state != null:
		w.cancel_dock()
		crew.say("Captain: Cancelling the approach.")
		return
	if ln.phase != Data.IDLE:
		crew.say("Captain: The line is still out. Haul it first.")
		return
	if ln.auto:
		ln.auto = false
		ln.stage = "off"
		ln.dock_started = false
	begin_autodock()
