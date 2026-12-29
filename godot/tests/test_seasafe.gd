extends "res://tests/test_base.gd"
## Long-trip safety and pay rules, driven through the real Game (seeded, no stubs):
## rule A: on deck a man who is not being swept keeps his feet at an open edge (Sailor._move);
## the bucket line stands down in a storm, with hysteresis (Game._bucket_water_needed);
## the captain lies head to sea and does not set in a storm (Longline._auto, storm_wait);
## a set runs with the waves and a haul starts from the down-sea end (Longline._begin_set, _begin_haul);
## a soaking captain heads to sea (Longline._auto seaman_heading, World._autopilot);
## a hand is owed his wage over a full trip (Game.update, owed);
## and Data.in_poly is exact at a hull corner and along a square.

const ShipScript := preload("res://sim/ship.gd")


func _game():
	seed(1962)
	return load("res://sim/game.gd").new()


func _hands(g, n: int) -> Array:
	## Ordinary hands: not the captain, helmsman or radio operator (those hold stations, not the line).
	var out: Array = []
	for s in g.sailors:
		if out.size() >= n:
			break
		if s.role != Data.CAPTAIN and not is_same(s, g.helm_operator) and not is_same(s, g.radio_operator):
			out.append(s)
	return out


func _pt(p: Vector2) -> Dictionary:
	## A line point as Longline keeps them: world position, "link" = the segment's rest length (a number), not a float or a fish.
	return {"pos": p, "link": 60.0, "float": false, "bait": false, "fresh": 1.0, "fish": false,
			"bottom": false, "z": 0.0, "vel": Vector2.ZERO, "vz": 0.0}


func test_stern_open_edge_holds_six_men_on_deck() -> void:
	## Rule A: six men walk to the open stern with a 0.5 slope toward it and no sea on deck. None goes over.
	var g = _game()
	g.helm_operator = null                         # order_to refuses the helm holder a deck place; the wheel is left unmanned here
	var men: Array = g.sailors.duplicate()         # all six crew, the captain included
	check(men.size() == 6, "six men aboard for the stern test (got %d)" % men.size())
	var goals: Array = []
	for i in men.size():
		var s = men[i]
		var y: float = -100.0 + 40.0 * i
		goals.append(Vector2(-800.0, y))
		s.level = Data.MAIN
		s.pos = Vector2(-300.0, y)
	var over := ""
	var t := 0.0
	var step := 0
	while t < 60.0:
		if step % 20 == 0:                         # an order ends on arrival; the men are held at their marks by re-issuing it each second
			for i in men.size():
				if men[i].mode == Data.ABOARD:
					men[i].order_to(goals[i], Data.MAIN)
		g.ship.slope = Vector2(-0.5, 0.0)
		g.ship.washes = []
		for s in men:
			s.update(0.05)
			if s.mode == Data.SWIMMING and over == "":
				over = "%s at t=%.1f" % [s.name, t]
		t += 0.05
		step += 1
	check(over == "", "nobody goes over the open stern in 60 s (first over: %s)" % over)
	var at_stern := 0
	for s in men:
		if s.pos.x < -700.0:
			at_stern += 1
	check(at_stern >= 4, "the men reached the open stern (%d of 6 past x -700)" % at_stern)


func test_stern_sea_sweep_can_carry_a_man_over() -> void:
	## With a strong sea sweeping the deck (wash_push) rule A does not apply, so a man at the edge can still go over.
	var went := 0
	for k in 8:
		var g = _game()
		seed(500 + k)
		var s = _hands(g, 1)[0]
		s.level = Data.MAIN
		s.pos = Vector2(-805.0, 160.0 - 4.0 * k)
		s.order_to(Vector2(-800.0, 150.0), Data.MAIN)
		var wash = ShipScript.Wash.new("stbd", -760.0, 400.0, g.ship.beam * 0.8)
		wash.age = 0.3                                   # strength 1.0 while held (ship.update is not run)
		var over := false
		var t := 0.0
		while t < 60.0 and not over:
			g.ship.slope = Vector2(-0.5, 0.0)
			g.ship.washes = [wash]
			s.update(0.05)
			if s.mode == Data.SWIMMING:
				over = true
			t += 0.05
		if over:
			went += 1
	check(went >= 1, "a strong sea sweep takes a man over the stern in at least one of 8 tries (%d)" % went)


func test_bucket_line_stands_down_in_a_storm() -> void:
	var g = _game()
	var sh = g.ship
	var wv = g.world.waves
	sh.flood = 0.8
	wv.strength = 0.1
	check(g._bucket_water_needed(), "calm sea with 0.8 flood: the bucket line runs")
	wv.strength = Data.STORM_SEA + 0.01
	check(not g._bucket_water_needed(), "waves just above STORM_SEA: no bucket line")
	wv.strength = (Data.STORM_SEA + Data.STORM_OVER) * 0.5
	check(not g._bucket_water_needed(), "between STORM_OVER and STORM_SEA after a storm: still no bucket line")
	wv.strength = Data.STORM_OVER - 0.01
	check(g._bucket_water_needed(), "below STORM_OVER the bucket line runs again")


func test_storm_wait_no_set_until_the_sea_eases() -> void:
	var g = _game()
	var w = g.world
	var ln = g.line
	w.ship_pos = w.fishing_ground()
	check(g.start_fishing_trip(), "the captain's trip starts")
	check(ln.auto and ln.stage == "off" and ln.phase == Data.IDLE, "on the grounds, stage off, line idle")
	w.waves.strength = Data.STORM_SEA + 0.3
	var t := 0.0
	while t < 20.0:
		ln.update(0.05, {})
		t += 0.05
	check(ln.stage == "off" and ln.phase == Data.IDLE, "no set begins in 20 s of heavy sea (stage %s)" % ln.stage)
	check(ln.storm_wait, "the captain lies head to sea in the storm")
	w.waves.strength = Data.STORM_OVER - 0.1
	t = 0.0
	while t < 10.0 and ln.stage != "set":
		ln.update(0.05, {})
		t += 0.05
	check(ln.stage == "set", "a set begins once the sea is below STORM_OVER (stage %s after %.1f s)" % [ln.stage, t])


func test_set_runs_with_the_waves() -> void:
	var g = _game()
	var w = g.world
	var ln = g.line
	w.ship_pos = w.fishing_ground()
	w.waves.base_angle = 0.7
	var base: float = w.waves.base_angle
	w.heading = base + 1.2
	ln.auto = true
	ln.stage = "off"
	ln._begin_set()
	check(ln.stage == "set" and w.destination != null, "a set starts with a destination (stage %s)" % ln.stage)
	var dir_auto: float = (w.destination - w.ship_pos).angle()
	check(absf(Data.shortest_angle(dir_auto, base)) <= 0.1,
			"with auto on the set runs with the waves (%.3f, base %.3f)" % [dir_auto, base])
	ln.auto = false
	ln.stage = "off"
	ln.phase = Data.IDLE
	w.destination = null
	ln._begin_set()
	var dir_manual: float = (w.destination - w.ship_pos).angle()
	check(absf(Data.shortest_angle(dir_manual, w.heading)) <= 0.001,
			"with auto off the set keeps the current heading (%.3f, heading %.3f)" % [dir_manual, w.heading])
	check(absf(Data.shortest_angle(dir_manual, base)) > 0.5, "with auto off the set does not go with the waves")


func test_haul_starts_from_the_down_sea_end() -> void:
	## Line laid either way round. Auto: the haul starts at the end further along the waves (down-sea).
	## Auto off: the haul starts at the end nearer the haul point (old behaviour).
	var g = _game()
	var w = g.world
	var ln = g.line
	w.ship_pos = w.fishing_ground()
	w.waves.base_angle = 0.7
	var d: Vector2 = Vector2.RIGHT.rotated(w.waves.base_angle)
	var hp: Vector2 = ln._haul_world()
	var near_end: Vector2 = hp - d * 40.0          # upwind, but nearer to the haul point
	var down_end: Vector2 = hp + d * 500.0         # down-sea, further from the haul point
	for auto in [true, false]:
		for laid in ["near_first", "down_first"]:
			ln.auto = auto
			ln.pts = [_pt(near_end), _pt(down_end)] if laid == "near_first" else [_pt(down_end), _pt(near_end)]
			ln._begin_haul()
			var head: Vector2 = ln.pts[0]["pos"]
			var want: Vector2 = down_end if auto else near_end
			var which: String = "down-sea" if auto else "nearer"
			check(head.distance_to(want) < 1.0,
					"auto %s, line laid %s: the haul starts from the %s end" % [auto, laid, which])


func test_head_to_sea_while_soaking() -> void:
	## Soaking with no destination, she turns to head into the sea (waves base angle + PI).
	var g = _game()
	var w = g.world
	var ln = g.line
	w.ship_pos = w.fishing_ground()
	w.waves.base_angle = 2.2
	w.heading = w.waves.base_angle                 # 180 degrees from the wanted heading
	w.destination = null
	w.hold = false
	ln.auto = true
	ln.stage = "soak"
	ln.phase = Data.SOAKING
	ln.stage_t = 0.0
	var t := 0.0
	while t < 40.0:
		ln.update(0.05, {})
		w._autopilot(0.05, true, true)
		t += 0.05
	var want: float = w.waves.base_angle + PI
	var diff: float = absf(Data.shortest_angle(want, w.heading))
	check(ln.stage == "soak", "still soaking after 40 s (stage %s)" % ln.stage)
	check(diff <= 0.5, "heading into the sea after 40 s: %.3f rad off (heading %.3f, want %.3f)" % [diff, w.heading, want])


func test_wages_owed_over_a_full_trip() -> void:
	## A hand aboard for TRIP_DAYS * DAY_LEN seconds is owed his wage.
	var g = _game()
	var w = g.world
	w.ship_pos = w.fishing_ground()
	var s = _hands(g, 1)[0]
	check(s.wage > 0, "the hand has a wage (%d)" % s.wage)
	var trip_s: float = float(Data.TRIP_DAYS) * Data.DAY_LEN
	var dt := 0.5
	var t := 0.0
	while t < trip_s - 1e-6:
		g.update(dt, {})
		t += dt
	check(s.mode == Data.ABOARD, "the hand is still aboard after the trip (mode %s)" % s.mode)
	near(s.owed, float(s.wage), 0.01 * float(s.wage), "owed after %d s aboard (%.1f)" % [int(trip_s), s.owed])


func test_in_poly_hull_corners_and_square() -> void:
	var g = _game()
	var hull: PackedVector2Array = g.ship.hull
	var astern: float = 2.0 / Data.U               # 2 m in units
	for c in [hull[0], hull[hull.size() - 1]]:     # the two stern corners
		check(not Data.in_poly(Vector2(c.x - astern, c.y), hull),
				"2 m astern of the hull, level with the corner %s, is outside" % c)
		check(Data.in_poly(Vector2(c.x + astern, c.y), hull),
				"2 m inside the hull, level with the corner %s, is inside" % c)
	check(Data.in_poly(Vector2.ZERO, hull), "the centre of the hull is inside")
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)])
	check(Data.in_poly(Vector2(1, 50), sq), "just inside the left side of the square")
	check(not Data.in_poly(Vector2(-1, 50), sq), "just outside the left side of the square")
	check(Data.in_poly(Vector2(99, 50), sq), "just inside the right side of the square")
	check(not Data.in_poly(Vector2(101, 50), sq), "just outside the right side of the square")
	check(Data.in_poly(Vector2(50, 1), sq), "just inside the bottom side of the square")
	check(not Data.in_poly(Vector2(50, -1), sq), "just outside the bottom side of the square")
	check(Data.in_poly(Vector2(50, 99), sq), "just inside the top side of the square")
	check(not Data.in_poly(Vector2(50, 101), sq), "just outside the top side of the square")


func _run_hatch(g, secs: float) -> void:
	## The hatch rule runs from Game.update; here it is run alone, in half-second steps.
	var t := 0.0
	while t < secs:
		g._dog_loose_hatches(0.5)
		t += 0.5


func test_loose_hatch_is_dogged_after_ten_seconds() -> void:
	## A hatch the crew left open, with nobody on its ladder, is shut after about HATCH_LOOSE_S.
	var g = _game()
	g.hatch_ordered.erase("engine")
	g.ship.flood = 0.0
	g.ship.hatch_states["engine"] = true
	_run_hatch(g, 9.0)
	check(g.ship.hatch_is_open("engine"), "a loose hatch is still open at 9 s")
	_run_hatch(g, 2.0)
	check(not g.ship.hatch_is_open("engine"), "a loose hatch is dogged shut after about 10 s")


func test_hatch_with_a_man_on_its_ladder_stays_open() -> void:
	## A man on the engine-room ladder keeps the hatch open; once he is off it, the hatch is dogged.
	var g = _game()
	g.hatch_ordered.erase("engine")
	g.ship.flood = 0.0
	g.ship.hatch_states["engine"] = true
	var link = null
	for l in g.ship.links:
		if l.name == "engine ladder":
			link = l
	check(link != null, "the engine ladder exists")
	var s = _hands(g, 1)[0]
	s.ladder = {"link": link, "to": Data.BELOW, "t": 0.0, "from": s.pos, "dest": s.pos, "flipped": false}
	_run_hatch(g, 15.0)
	check(g.ship.hatch_is_open("engine"), "a hatch with a man on its ladder stays open for 15 s")
	s.ladder = null
	_run_hatch(g, 11.0)
	check(not g.ship.hatch_is_open("engine"), "once the ladder is clear the hatch is dogged after about 10 s")


func test_hatch_ordered_open_stays_open_on_a_dry_deck() -> void:
	## A hatch the player ordered open stays open on a dry deck, and is shut when the deck floods above 0.15.
	var g = _game()
	g.ship.hatch_states["hold_1"] = true
	g.hatch_ordered["hold_1"] = true
	g.ship.flood = 0.0
	_run_hatch(g, 30.0)
	check(g.ship.hatch_is_open("hold_1"), "an ordered hatch stays open on a dry deck for 30 s")
	g.ship.flood = 0.2
	_run_hatch(g, 11.0)
	check(not g.ship.hatch_is_open("hold_1"), "an ordered hatch is shut when the deck floods above 0.15")


func test_overdue_haul_is_cut_only_past_the_grace() -> void:
	## On a trip, a haul still out HAUL_GRACE_S past the time to turn for home is cut away, and she goes home.
	var g = _game()
	var w = g.world
	var ln = g.line
	w.ship_pos = w.fishing_ground()
	var pass_s: float = w.dist() * Data.PASSAGE_S_PER_UNIT
	ln.auto = true
	ln.phase = Data.HAULING
	ln.stage = "haul"
	ln.engaged = false
	ln.fight = null
	ln.gaff = null
	ln.pts = [_pt(w.ship_pos + Vector2(200.0, 0.0)), _pt(w.ship_pos + Vector2(260.0, 0.0))]
	ln.trip_end = w.time + pass_s + 60.0           # still well inside the grace
	var t := 0.0
	while t < 5.0:
		ln.update(0.05, {})
		t += 0.05
	check(ln.pts.size() > 0 and ln.stage == "haul", "a haul within the grace is not cut (stage %s, %d points)" % [ln.stage, ln.pts.size()])
	ln.trip_end = w.time + pass_s - Data.HAUL_GRACE_S - 10.0   # now past the grace
	ln.update(0.05, {})
	check(ln.pts.is_empty(), "a haul past the grace is cut away")
	check(ln.stage == "return", "after the cut she goes home (stage %s)" % ln.stage)
