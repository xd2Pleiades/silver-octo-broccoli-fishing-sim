extends "res://sim/game_shore.gd"
## Engine room, logistics (fuel, drift, sinking) and the tow. Port of game.py update_engine_room,
## _logistics, tow_in and _update_tow_transit. The tow is simplified: no escort object. After
## 30 + min(24, distance / 300) seconds of tow request, tow_in() runs.


static func is_unpowered_adrift(stw: float, engine_on_flag: bool, engine_ok_flag: bool, power: float,
		fuel_left: float, anchored: bool, is_docked: bool, in_tow: bool, speed_threshold: float = 8.0) -> bool:
	## Port of systems/tow_assistance.py: no propulsion and near-zero speed through water.
	var no_propulsion: bool = (not engine_on_flag) or (not engine_ok_flag) or power <= 0.01 or fuel_left <= 0.0
	return ((not is_docked) and (not in_tow) and (not anchored) and no_propulsion
			and maxf(0.0, stw) < maxf(0.0, speed_threshold))


func update_engine_room(dt: float, engineer) -> void:
	## Wear the diesel's three service points down at sea, and let an engineer at the station repair them.
	var sea: float = clampf(world.waves.strength, 0.0, 1.0)
	var demand: bool = (world.throttle > 0.025 or world.speed > 25.0 or world.destination != null
			or world.rescue_to != null or world.dock_state != null or [Data.SETTING, Data.HAULING].has(line.phase))
	# The diesel keeps turning while demanded even if its watchkeeper leaves.
	var running: bool = fuel > 0.0 and engine_ok and demand
	var staffed: bool = engineer != null and engineer.mode == Data.ABOARD and engineer.at_engine
	if running:
		engine_runtime += dt
		var load_frac: float = clampf(0.25 + 0.45 * world.throttle
				+ 0.25 * (world.speed / maxf(1.0, world.max_speed)) + 0.10 * sea, 0.0, 1.25)
		var wear_mult: float
		if staffed:
			# A qualified hand at the station checks the engine and clears built-up strain.
			engine_unattended_time = maxf(0.0, engine_unattended_time - 2.5 * dt)
			if engine_unattended_time < 30.0:
				engine_unattended_warning_stage = 0
			wear_mult = 0.68
		else:
			engine_unattended_time += dt
			wear_mult = 1.35
		engine_oil = maxf(0.0, engine_oil - (0.010 + 0.009 * sea) * wear_mult * dt)
		cooling_intake = maxf(0.0, cooling_intake - (0.006 + 0.020 * sea + 0.006 * ship.flood) * wear_mult * dt)
		shaft_seal = maxf(0.0, shaft_seal - (0.004 + 0.014 * sea) * wear_mult * dt)
		if not staffed:
			if engine_unattended_time >= 300.0 and engine_unattended_warning_stage < 2:
				engine_unattended_warning_stage = 2
				crew.say("Engine strain is building: the station has been unattended for five minutes. Fault risk is rising.")
			elif engine_unattended_time >= 120.0 and engine_unattended_warning_stage < 1:
				engine_unattended_warning_stage = 1
				crew.say("Engine checks are overdue. Unattended running is increasing wear and fault risk.")
			# A fault is a chance, not a timer. Risk rises with load and time left unwatched.
			var exposure: float = minf(3.0, 0.5 + engine_unattended_time / 300.0)
			var fault_rate: float = (0.00004 + 0.00008 * load_frac) * exposure
			if randf() < 1.0 - exp(-fault_rate * dt):
				var pick: Array = [["engine_oil", "oil pressure"], ["cooling_intake", "cooling-water intake"],
						["shaft_seal", "shaft seal"]].pick_random()
				var attr: String = pick[0]
				var label: String = pick[1]
				var before: float = get(attr)
				var damage: float = randf_range(5.0, 12.0) * (0.7 + 0.6 * load_frac)
				set(attr, maxf(0.0, before - damage))
				engine_fault_count += 1
				crew.say("Unattended engine fault: %s is deteriorating (%d%%). Send a qualified hand below." %
						[_capfirst(label), int(round(float(get(attr))))])
	elif staffed:
		engine_unattended_time = maxf(0.0, engine_unattended_time - 2.5 * dt)
		if engine_unattended_time < 30.0:
			engine_unattended_warning_stage = 0

	# A flooded engine-room bilge trips the diesel. It can only restart after bailing.
	if ship.engine_flood >= 0.90 and engine_ok:
		engine_ok = false
		_engine_bilge_trip = true
		crew.say("ENGINE TRIP: water has reached the machinery in the engine-room bilge. Dog the hatch and bail her down before restarting.")

	# Automatic maintenance, only while the engineer is physically at the station.
	var components := {
		"oil": [engine_oil, "engine_oil", "lubricating oil"],
		"cooling intake": [cooling_intake, "cooling_intake", "cooling-water intake"],
		"shaft seal": [shaft_seal, "shaft_seal", "shaft seal"],
	}
	var low: Array = []
	for label_key in components.keys():
		var row: Array = components[label_key]
		if row[0] < 80.0:
			low.append([row[0], label_key, row[1]])
	if engineer != null and engineer.at_engine and not low.is_empty():
		var best = low[0]
		for item in low:
			if item[0] < best[0]:
				best = item
		var svc_label: String = best[1]
		var attr2: String = best[2]
		if svc_label != engine_service_component:
			engine_service_component = svc_label
			engine_service_t = 0.0
		engine_service_t += dt
		if engine_service_t >= 2.4:
			var old: float = get(attr2)
			set(attr2, minf(100.0, old + 34.0 + 12.0 * engineer.skill))
			var new_value: float = get(attr2)
			engine_service_t = 0.0
			var desc: String = components[svc_label][2]
			crew.say("Engineer %s checks the %s (%d%%)." % [engineer.name, desc, int(round(new_value))])
			if new_value >= 80.0:
				engine_service_component = null
	else:
		engine_service_component = null
		engine_service_t = 0.0

	# Notify when a reading first becomes poor; reset the notice once it is maintained.
	var readings: Array = [["oil", "Oil level", engine_oil], ["cooling", "Cooling-water intake", cooling_intake],
			["seal", "Shaft seal", shaft_seal]]
	for row2 in readings:
		var rkey: String = row2[0]
		var rlabel: String = row2[1]
		var rvalue: float = row2[2]
		if rvalue < 45.0 and not engine_condition_warnings.has(rkey):
			engine_condition_warnings.append(rkey)
			crew.say("Engine room: %s is low (%d%%). Send the engineer below." % [rlabel, int(round(rvalue))])
		elif rvalue > 60.0 and engine_condition_warnings.has(rkey):
			engine_condition_warnings.erase(rkey)

	# A critical loss trips the engine. It clears only after an engineer brings all three checks
	# out of the danger band.
	if engine_ok and (engine_oil <= 7.0 or cooling_intake <= 7.0 or shaft_seal <= 4.0):
		engine_ok = false
		var cause: String
		if cooling_intake <= 7.0:
			cause = "cooling-water failure"
		elif engine_oil <= 7.0:
			cause = "oil starvation"
		else:
			cause = "shaft-seal failure"
		crew.say("ENGINE TRIP: %s. Propulsion and the hauler have stopped." % _capfirst(cause))
	elif (not engine_ok and engineer != null and engineer.at_engine
			and minf(engine_oil, minf(cooling_intake, shaft_seal)) > 25.0 and ship.engine_flood < 0.60):
		engine_ok = true
		_engine_bilge_trip = false
		crew.say("Engineer %s restores the engine. Keep the three checks in hand." % engineer.name)

	var oil_factor: float = 0.55 + 0.45 * clampf(engine_oil / 100.0, 0.0, 1.0)
	var cooling_factor: float = 0.40 + 0.60 * clampf(cooling_intake / 100.0, 0.0, 1.0)
	var seal_factor: float = 0.70 + 0.30 * clampf(shaft_seal / 100.0, 0.0, 1.0)
	var bilge_factor: float = 1.0 - 0.42 * clampf((ship.engine_flood - 0.30) / 0.60, 0.0, 1.0)
	engine_power = minf(oil_factor, minf(cooling_factor, seal_factor)) if engine_ok else 0.0
	if engine_ok:
		engine_power *= bilge_factor
	_engine_on = running and engine_ok and fuel > 0.0


func _capfirst(text: String) -> String:
	## Python str.capitalize() for the first letter only, as the crew messages use it.
	if text.is_empty():
		return text
	return text.substr(0, 1).to_upper() + text.substr(1)


func _logistics(dt: float) -> void:
	var w = world
	# Tow requests come from low fuel, or from drifting with no propulsion. Use speed through
	# water, not ground movement: current and wind can move a stopped hull.
	var adrift: bool = is_unpowered_adrift(w.speed_through_water(), _engine_on, engine_ok, engine_power,
			fuel, anchor_deployed, docked(), tow_transit_active, Data.TOW_ADRIFT_SPEED)
	if adrift:
		adrift_elapsed += maxf(0.0, dt)
	else:
		adrift_elapsed = 0.0
	var fuel_trigger: bool = fuel <= Data.FUEL_CAP * Data.TOW_TRIGGER_FUEL_FRACTION
	var drift_trigger: bool = adrift_elapsed >= Data.TOW_TRIGGER_DRIFT_SECONDS
	if (not docked() and not tow_transit_active and (fuel_trigger or drift_trigger) and not tow_request_active):
		tow_request_active = true
		tow_retry_elapsed = 0.0
		tow_failed_call_count = 0
		tow_arrival_t = 0.0
		if fuel_trigger:
			crew.say("Fuel is critically low. Repeatedly calling for a tow; we will not jump to harbour.")
		else:
			crew.say("We have been adrift without power for six in-game hours. Repeatedly calling for a tow.")

	# Progressive foundering: combined flooding can overwhelm the hull. Abandon ship follows
	# 18 seconds of sinking.
	var reserve: float = reserve_buoyancy(ship)
	var foundering: bool = ((ship.engine_flood >= 0.97 and ship.hold_flood >= 0.90) or ship.flood >= 0.995
			or reserve <= founder_reserve())
	if foundering and not abandon_ship_started:
		sinking_elapsed += dt
		if sinking_elapsed >= 18.0:
			abandon_ship_started = true
			world.brake = true
			world.throttle = 0.0
			crew.say("Captain: Abandon ship! Take to the emergency boat and stay together!")
			for sailor in sailors:
				if sailor.mode == Data.ABOARD and sailor.level != Data.BELOW:
					sailor._fall()
			game_over = true
			game_over_reason = "Abandoned ship: the crew went over the side in a foundering vessel."
	else:
		if not abandon_ship_started:
			sinking_elapsed = maxf(0.0, sinking_elapsed - 0.2 * dt)

	if _engine_on:
		var burn: float = (0.12 + 4.5 * pow(w.speed / w.max_speed, 2.0) * (1.0 + 0.5 * w.waves.strength)) * dt
		fuel = maxf(0.0, fuel - burn)
	if fuel <= 0.0:
		if fuel_warn < 2:
			fuel_warn = 2
			crew.say("The tank is dry! The engine has stopped. The tow request stays on the radio; no position jump will occur.")
		if not docked() and not tow_transit_active:
			tow_t += dt
		else:
			tow_t = 0.0
	else:
		tow_t = 0.0
		if fuel < 120.0 and fuel_warn < 1:
			fuel_warn = 1
			crew.say("Fuel is low. Think about the quay; an automatic tow request starts at 5% tank capacity.")
	for k in bait_fresh.keys():
		bait_fresh[k] = maxf(0.0, bait_fresh[k] - (0.0004 + (0.0010 if ice <= 0.0 else 0.0)) * dt)

	var alive: int = 0
	for s in sailors:
		if s.mode != Data.DEAD:
			alive += 1
	if alive == 0 and not game_over:
		game_over = true
		game_over_reason = "No living crew remain."


func _tow_arrival_duration() -> float:
	var scale_v: float = maxf(0.001, float(world.scale))
	var distance: float = world.ship_pos.distance_to(world.berth) / scale_v
	return 30.0 + minf(24.0, distance / 300.0)


func _update_tow_arrival(dt: float) -> void:
	## While a tow is requested, count time until the tug can take the line.
	if not tow_request_active or tow_transit_active:
		return
	if docked():
		tow_arrival_t = 0.0
		return
	tow_arrival_t += maxf(0.0, dt)
	if tow_arrival_t >= _tow_arrival_duration():
		tow_in()


func tow_in() -> bool:
	## The tow takes the line: fee charged, longline dropped, ship moved to the berth under tow.
	if tow_transit_active or docked():
		return false
	var w = world
	var ln = line
	cash -= Data.TOW_FEE
	if ln.phase != Data.IDLE:
		ln.pts = []
		ln.phase = Data.IDLE
		ln.fight = null
		ln.gaff = null
		crew.say("The tow cuts the longline clear to make the tow safe.")
	ln.auto = false
	ln.stage = "off"
	ln.dock_started = false
	anchor_deployed = false
	w.brake = false
	w.throttle = 0.0
	w.speed = 0.0
	w.destination = null
	w.route_waypoints.clear()
	w.route_origin = null
	w.ocean_quick_target = null
	w.route_arrival_hold = false
	w.cancel_dock()
	tow_transit_active = true
	tow_transit_elapsed = 0.0
	tow_transit_target = Vector2(w.berth)
	tow_arrival_t = 0.0
	tow_transit_distance_start = w.ship_pos.distance_to(tow_transit_target)
	arrival_done = false
	crew.say("The tow has the towline fast. We are being towed toward the berth; hold position and stand by.")
	radio_message = "TOW UNDER WAY - RETURNING TO BERTH"
	radio_message_t = 8.0
	return true


func _update_tow_transit(dt: float) -> void:
	## Advance the vessel at a controlled tow speed until it is within 18 units of the berth.
	if not tow_transit_active or tow_transit_target == null:
		return
	var w = world
	var to: Vector2 = tow_transit_target - w.ship_pos
	var remaining: float = to.length()
	tow_transit_elapsed += maxf(0.0, dt)
	if remaining <= 18.0:
		w.ship_pos = Vector2(tow_transit_target)
		w.speed = 0.0
		w.throttle = 0.0
		w.destination = null
		w.dock_state = null
		w.cancel_dock()
		w.zone = 0
		w.reset_position_fix("TOW ARRIVAL")
		fuel = minf(Data.FUEL_CAP, maxf(30.0, fuel))
		fuel_warn = 0
		tow_t = 0.0
		tow_transit_active = false
		tow_transit_target = null
		tow_retry_elapsed = 0.0
		tow_request_active = false
		tow_failed_call_count = 0
		adrift_elapsed = 0.0
		arrival_done = true
		crew.say("The tow is alongside the berth. Emergency fuel supplied; the vessel is safe to dock and refuel.")
		radio_message = "TOW COMPLETE - BERTH REACHED"
		radio_message_t = 8.0
		return
	var direction: Vector2 = to / maxf(remaining, 1e-6)
	var tow_speed: float = 85.0
	var step: float = minf(remaining, tow_speed * maxf(0.0, dt))
	w.ship_pos += direction * step
	w.believed_pos += direction * step
	w.heading = fposmod(atan2(direction.y, direction.x), TAU)
	w.believed_heading = w.heading
	w.speed = tow_speed
	w.throttle = 0.0
	w.destination = null
	w.dock_state = null
	w.zone = 0 if w.dist() < 900.0 else (1 if w.dist() < 5000.0 else 2)
