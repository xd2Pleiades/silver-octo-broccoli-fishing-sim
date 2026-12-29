class_name Game
extends "res://sim/game_deck.gd"
## The Game object: builds the world, and runs the per-frame update in the order of game.py.
## Left out of the core loop: fleet traffic, radio, broadcasts, crew conversations, notebook,
## crew and chart reports, career saves, the high-seas phase, the Coast Guard escort, the rescue
## boat, seabird flocks, hose wash, diagnostics and all drawing. Nothing here may await or touch nodes.


func _init() -> void:
	# Same order as game.py: ship, world, crew, line, weather, table, then the six sailors.
	ship = load("res://sim/ship.gd").new()
	world = load("res://sim/world.gd").new(self)
	crew = load("res://sim/crew.gd").new(self)
	line = load("res://sim/longline.gd").new(self)
	weather = load("res://sim/weather.gd").new(self, null)
	table = load("res://sim/fish_table.gd").new()
	bait["saury"] = Data.BAIT_FILL
	var m = ship.markers
	var roster: Array = [
		["Captain Ishida", Data.CAPTAIN, m["captain_post"]],
		["Takeda", Data.VETERAN, m["haul_station"] + Vector2(-100, -40)],
		["Yamamoto", Data.DECKHAND, m["stern_set"] + Vector2(100, -70)],
		["Sato", Data.DECKHAND, m["stern_set"] + Vector2(100, 70)],
		["Kondo", Data.DECKHAND, m["bow_lookout"] + Vector2(-100, 0)],
		["Mori", Data.DECKHAND, m["rest_spot"]],
	]
	for row in roster:
		var sailor = load(SAILOR_SCRIPT).new(self, row[0], row[1], row[2])
		if row[0] == "Captain Ishida":
			sailor.level = ship.marker_level.get("captain_post", Data.MAIN)
		sailors.append(sailor)
		crew.status[row[0]] = "aboard"
	sailors[0].selected = true
	helm_operator = sailors[0]
	relief_helmsman = _first_with_role(Data.VETERAN)


func update(dt: float, keys: Dictionary) -> void:
	var w = world
	# The auction is modal: it pauses the world.
	if auction_active:
		return
	if shore_wait_active:
		var returning: Array = _shore_returning_crew()
		if not docked() or returning.is_empty():
			if not docked():
				_stop_shore_wait("Dockmaster: Waiting stopped because the vessel is no longer alongside.")
			else:
				_stop_shore_wait("Dockmaster: Waiting stopped; no automatic shore party remains.")
		else:
			var all_ready: bool = true
			for s in returning:
				if not shore_recovery_ready(s):
					all_ready = false
			if all_ready:
				_stop_shore_wait()
				_recall_shore_leave(false)
				# Waiting is not a new docking event: keep the shore-leave trigger latched.
				dock_shore_leave_started = true
				crew.say("Dockmaster: Shore party recovered. All returning hands are aboard.")
	# Steering with the wheel keys at the quay recalls the shore party first.
	var steering: bool = (keys.get("left", false) or keys.get("right", false)
			or keys.get("up", false) or keys.get("down", false))
	if docked() and steering:
		_recall_shore_leave(true)
	_update_station_roles(dt)
	var sel = selected()
	var q: bool = keys.get("q", false)
	var e: bool = keys.get("e", false)
	if not (q or e):
		climb_used = false
	peek = null
	if q != e and not climb_used and sel != null and sel.mode == Data.ABOARD and sel.ladder == null:
		var lv: int = int(clampf(sel.level + (1 if q else -1), -1.0, 1.0))
		if lv != sel.level:
			peek = lv
	# In rough weather the launch is forbidden: stop first, then creep back until the lifeline reaches.
	var tgt = crew.alarm_target
	w.rescue_to = null
	if mob_rescue_mode == "ship_turn" and tgt != null and tgt.mode == Data.SWIMMING and tgt.lifeline == null:
		var swimmer_local: Vector2 = w.deck_of(tgt.wpos)
		# Keep manoeuvring until the swimmer is close to the rail.
		if ship.nearest_hull_point(swimmer_local).distance_to(swimmer_local) > 80.0:
			w.rescue_to = Vector2(tgt.wpos)
	if w.rescue_to != null:
		var eng_rescue = rescue_engineer
		if eng_rescue == null or eng_rescue.mode != Data.ABOARD or eng_rescue.rescue_target != null:
			var cands: Array = []
			for o in sailors:
				if (o.mode == Data.ABOARD and o.role != Data.CAPTAIN and o != helm_operator
						and o != radio_operator and o.rescue_target == null):
					cands.append(o)
			var em: Vector2 = ship.markers["engine"]
			var best = null
			var best_score: float = INF
			for o2 in cands:
				var score: float = o2.pos.distance_to(em) + (0.0 if o2.level == Data.BELOW else 400.0)
				if score < best_score:
					best_score = score
					best = o2
			rescue_engineer = best
	else:
		rescue_engineer = null
	var helm_pos: Vector2 = ship.wheelhouse_stations["helm"]
	var helm_ok: bool = false
	for s in sailors:
		if (s == helm_operator and s.mode == Data.ABOARD and s.level == Data.WHEELHOUSE
				and s.task == "post" and s.at_post and s.pos.distance_to(helm_pos) <= 55.0):
			helm_ok = true
			break
	var eng = null
	for s in sailors:
		if s.mode == Data.ABOARD and s.at_engine:
			eng = s
			break
	var engine_demand: bool = (w.destination != null or w.rescue_to != null or w.dock_state != null
			or w.throttle > 0.025 or w.speed > 25.0 or [Data.SETTING, Data.HAULING].has(line.phase))
	if engine_demand:
		engine_hold = 8.0
	else:
		engine_hold = maxf(engine_hold - dt, 0.0)
	if engine_hold > 0.0 and eng == null:
		engine_wait += dt
		if engine_wait > 6.0 and not engine_warned:
			crew.say("No engineer below. The engine checks are going unattended.")
			engine_warned = true
	else:
		engine_wait = 0.0
		engine_warned = false
	update_engine_room(dt, eng)
	if (w.destination != null or w.dock_state != null) and not helm_ok:
		no_helm_t += dt
		if no_helm_t > 4.0 and not helm_warned:
			crew.say("Nobody at the helm. We're losing way.")
			helm_warned = true
	elif helm_ok:
		no_helm_t = 0.0
		helm_warned = false
	time_since_wave_msg += dt
	w.brake = crew.alarm_target != null
	weather.update(dt)
	_update_market_surge(dt)
	var engine_run_ok: bool = engine_ok and fuel > 0.0
	var watch_skill: float = (0.75 + 0.25 * eng.skill) if eng != null else 1.0
	if tow_transit_active:
		# The tow controls the vessel: suppress ordinary propulsion and drift.
		w.speed = 0.0
		w.throttle = 0.0
		w.destination = null
		w.dock_state = null
	w.update(dt, keys, helm_ok, engine_run_ok, engine_power * watch_skill if engine_run_ok else 0.0)
	_update_tow_transit(dt)
	_update_tow_arrival(dt)
	# Arrow keys with an empty wheelhouse: say why nothing happens.
	arrow_helm_warn_t = maxf(0.0, arrow_helm_warn_t - dt)
	var manual_keys: bool = steering
	if manual_keys and not helm_ok and arrow_helm_warn_t <= 0.0:
		crew.say("Helm: Wheelhouse is unmanned - the captain or relief helmsman must take the wheel.")
		arrow_helm_warn_t = 6.0
	ship.slope = ship.slope.lerp(w.deck_slope(), 1.0 - exp(-5.0 * dt))
	_apply_hull_strikes(dt)
	ship.update_water(dt, self)
	_update_flood_alerts(dt)
	# Bucket work is assigned to real crew tasks; water is only thrown once hands reach the stern.
	_dog_loose_hatches(dt)
	_update_bucket_chain(dt)
	var wet_goal: float = 0.85 * pow(weather.rain, 0.7)
	if ship.wet < wet_goal:
		ship.wet = minf(wet_goal, ship.wet + (0.02 + 0.04 * weather.rain) * dt)
	var sl: Vector2 = ship.slope
	var tgt_roll: float = sl.y * (1.0 + 0.8 * ship.flood) + ship.list_trim
	var stiffness: float = 9.0 * stability(ship)
	roll_v += (stiffness * (tgt_roll - roll) - 1.6 * roll_v) * dt
	roll += roll_v * dt
	if dt > 1e-6:
		var deg: float = roll_degrees()
		roll_rate_deg_s = 0.85 * roll_rate_deg_s + 0.15 * (deg - _roll_deg_prev) / dt
		_roll_deg_prev = deg
	rock_ang = 0.045 * roll + 0.012 * sl.x
	rock_shift = sl * 5.0
	line.update(dt, keys)
	_logistics(dt)
	_sea_hazards(dt)
	for sp in splats:
		sp[0] = sp[0] + sp[1] * dt
		sp[1] = sp[1] * exp(-6.0 * dt)
		sp[2] += dt
		if ship.wash_push(sp[0]).length() > 0.05:
			sp[2] += 6.0 * dt
	splats = splats.filter(func(sp): return sp[2] < sp[3] and ship.on_deck(sp[0]))
	table_blood = maxf(0.0, table_blood - 0.012 * dt)
	# The catch warms on deck, cools in the hold, and loses quality as it goes.
	_update_deck_fish(dt)
	var air: float = weather.air_temp()
	for it in items:
		it.fish.tick(dt, air, false, false, true)
	for c in table.raw:
		c.tick(dt, air, false)
	for sl_owner in sailors:
		for c2 in sl_owner.carry:
			c2.tick(dt, air, false)
	var iced: bool = ice > 0.0
	for c3 in hold:
		c3.tick(dt, hold_temp, iced, true)
	_ice(dt)
	# Wages accrue while a hand is alive. The harbour heals and pays.
	for s in sailors:
		if s.mode in [Data.ABOARD, Data.SWIMMING, Data.CLIMBING, Data.RESCUE_BOAT]:
			# s.wage is yen per trip (game.py:5490). Python spread it over 1200 s; a trip is TRIP_DAYS long now.
			s.owed += s.wage / (Data.TRIP_DAYS * Data.DAY_LEN) * dt
	var at_quay: bool = docked()
	if w.dist() > 1100.0:
		arrival_done = false
	dock_t = dock_t + dt if at_quay else 0.0
	if at_quay:
		for s in sailors:
			if s.mode == Data.ABOARD:
				s.health = minf(1.0, s.health + 0.03 * dt)
				s.fatigue = maxf(s.fatigue - 0.004 * dt, 0.0)
		if not arrival_done and dock_t > 3.0:
			settle(false)
	for p in patches:
		p.update(dt)
		var push: Vector2 = ship.wash_push(p.pos)
		if push.length() > 0.05:
			p.cleaning += 0.6 * push.length() * dt
	patches = patches.filter(func(p): return p.age < p.life and p.cleaning < 1.0)
	# Loose fish can be carried by the wash.
	for it2 in items:
		var push2: Vector2 = ship.wash_push(it2.pos)
		if push2.length() > 0.05:
			it2.pos += push2 * 160.0 * dt
	var lost: Array = []
	for it3 in items:
		if not ship.on_deck(it3.pos):
			lost.append(it3)
	for it4 in lost:
		crew.say("A %s slid over the side!" % it4.fish.name)
	items = items.filter(func(it5): return not lost.has(it5))
	for s in sailors:
		s.update(dt)
	crew.update_sightings(dt)
	separate_crew()
	_update_muster(dt)
	sailors = sailors.filter(func(s2): return not (s2.mode == Data.DEAD and s2.dead_t > 30.0))
	# Exhaust from the funnel while the engine turns over.
	smoke_t -= dt
	if _engine_on and smoke_t <= 0.0:
		smoke_t = 0.12
		var wr: Rect2 = ship.wheelhouse
		smoke.append([Vector2(wr.position.x + wr.size.x * 0.28, 0.0),
				Vector2(-40.0 - 0.25 * w.speed, randf_range(-15.0, 15.0)), 0.0])
	for smk in smoke:
		smk[0] = smk[0] + smk[1] * dt
		smk[2] += dt
	smoke = smoke.filter(func(smk2): return smk2[2] < 2.5)
