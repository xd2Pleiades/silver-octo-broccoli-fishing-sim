extends "res://tests/test_base.gd"
## Sailor and Crew on a stub Game. The stub holds the attributes Sailor reads. Its ship is open
## floor: a deck of x -400..400 and y -100..100, find_path returns the straight line, connected is
## true, collide returns its input, and next_link is one ladder between MAIN and BELOW.

const DT := 0.05


class StubCatch:
	var name := "albacore"
	var value := 100
	var quality := 1.0
	var bled := false
	var gutted := false
	var sliced := false
	var alive := true
	var claimed_by = null

	func grade() -> String:
		return "A"


class StubItem:
	## A fish on the deck (stands in for FishItem: pos, fish, claimed_by).
	var pos := Vector2.ZERO
	var fish = null
	var claimed_by = null

	func _init(p: Vector2, f) -> void:
		pos = p
		fish = f


class StubTable:
	var raw: Array = []
	var cap := 4

	func has_work(_s) -> bool:
		for f in raw:
			if f.claimed_by == null:
				return true
		return false

	func room() -> bool:
		return raw.size() < cap

	func take(s):
		for f in raw:
			if f.claimed_by == null:
				f.claimed_by = s
				return f
		return null


class StubLine:
	var wanted := {}
	var roller_snag_timer := 0.0
	var roller_jammed := false

	func wants(what: String) -> bool:
		return wanted.get(what, false)

	func room(_what: String, _s) -> bool:
		return true

	func claim(_what: String, _s) -> bool:
		return true

	func release(_s) -> void:
		pass

	func operate_roller(_s) -> void:
		pass


class StubWaves:
	var strength := 0.0


class StubWeather:
	func visibility_km() -> float:
		return 10.0


class StubLink:
	func other(lvl: int) -> int:
		return Data.BELOW if lvl == Data.MAIN else Data.MAIN

	func pos(_lvl: int) -> Vector2:
		return Vector2(20, 0)


class StubShip:
	var maps := {}
	var deck := Rect2(-400, -100, 800, 200)
	var slope := Vector2.ZERO
	var wet := 0.0
	var flood := 0.0
	var length := 900.0
	var open_edges: Array = []
	var crew_quarters := Rect2(-60, -60, 120, 120)
	var bunk_stands: Array = [Vector2(60, -20)]
	var markers := {
		"stern_set": Vector2(-300, 0),
		"haul_station": Vector2(-200, 60),
		"captain_post": Vector2(100, 0),
		"bow_lookout": Vector2(250, 0),
		"rest_spot": Vector2(-50, -25),
		"table_stand": Vector2(-120, -40),
		"hatch_1": Vector2(-92, -8),
		"hatch_2": Vector2(-27, -8),
		"engine": Vector2(-215, -17),
	}
	var marker_level := {"engine": Data.BELOW, "captain_post": Data.MAIN}
	var wheelhouse_stations := {"helm": Vector2(200, -150), "radio": Vector2(180, -150)}

	func _init() -> void:
		maps = {Data.MAIN: self, Data.BELOW: self, Data.WHEELHOUSE: self}

	func connected(_a: Vector2, _b: Vector2) -> bool:
		return true

	func find_path(_a: Vector2, b: Vector2, _lvl: int, _obstacles: Array) -> Array:
		return [b]

	func collide(p: Vector2, v: Vector2, _r: float, _lvl: int) -> Array:
		return [p, v]

	func next_link(_from_lvl: int, _to_lvl: int, _p: Vector2, _q: Vector2):
		return StubLink.new()

	func hatch_key_for_link(_lk) -> String:
		return ""

	func hatch_is_open(_key) -> bool:
		return true

	func wash_push(_p: Vector2) -> Vector2:
		return Vector2.ZERO

	func steel_grip(_p: Vector2) -> float:
		return 1.0

	func on_deck(p: Vector2) -> bool:
		return Data.rect_has(deck, p)

	func nearest_hull_point(p: Vector2) -> Vector2:
		if not Data.rect_has(deck, p):
			return Vector2(clampf(p.x, deck.position.x, deck.end.x), clampf(p.y, deck.position.y, deck.end.y))
		var best := Vector2(deck.position.x, p.y)
		var best_gap: float = p.x - deck.position.x
		if deck.end.x - p.x < best_gap:
			best = Vector2(deck.end.x, p.y)
			best_gap = deck.end.x - p.x
		if p.y - deck.position.y < best_gap:
			best = Vector2(p.x, deck.position.y)
			best_gap = p.y - deck.position.y
		if deck.end.y - p.y < best_gap:
			best = Vector2(p.x, deck.end.y)
		return best

	func hull_frame(p: Vector2) -> Array:
		var pt := nearest_hull_point(p)
		return [pt, Vector2(0, 1), (Vector2.ZERO - pt).normalized()]

	func station_at(_p: Vector2, _radius: float = 0.0):
		return null

	func wheelhouse_entry_space(_p: Vector2, _s) -> bool:
		return true


class StubWorld:
	var waves := StubWaves.new()
	var ship_pos := Vector2(-5000, 0)      # far away: a swimmer never sights it unless a test says so
	var heading := 0.0
	var speed := 0.0
	var max_speed := 8.0
	var wave_direction := 0.0
	var scale := 1.0

	func world_of(p: Vector2) -> Vector2:
		return p

	func deck_of(p: Vector2) -> Vector2:
		return p


class StubGame:
	var sailors: Array = []
	var items: Array = []
	var patches: Array = []
	var splats: Array = []
	var table := StubTable.new()
	var line := StubLine.new()
	var weather := StubWeather.new()
	var world := StubWorld.new()
	var ship := StubShip.new()
	var crew = null
	var helm_operator = null
	var radio_operator = null               # always null: radio duty is left out of the port
	var captain_resting := false
	var captain_rest_elapsed := 0.0
	var rescue_engineer = null
	var muster_active := false
	var engine_oil := 100.0
	var cooling_intake := 100.0
	var shaft_seal := 100.0
	var engine_ok := true
	var engine_hold := 0.0
	var engine_wait := 0.0
	var roll_rate_deg_s := 0.0
	var bunk := Vector2(60, -20)
	var approach := Vector2(50, -20)
	var log_lines: Array = []
	var stowed: Array = []
	var cuts := 0
	var hatch_starts: Array = []
	var mob_begun: Array = []
	var mob_ended: Array = []

	func _init() -> void:
		crew = Crew.new(self)

	func record_log_entry(text: String) -> void:
		log_lines.append(text)

	func roll_degrees() -> float:
		return 0.0

	func assign_radio_operator(_s, _announce = false) -> void:
		pass

	func _set_helm_operator(s) -> bool:
		helm_operator = s
		return true

	func wheelhouse_goal_allowed(_s, _p) -> bool:
		return false

	func can_enter_wheelhouse(_s) -> bool:
		return false

	func request_wheelhouse_exit(_s, _p) -> void:
		pass

	func _recover_wheelhouse_exit(_s) -> void:
		pass

	func _update_station_roles(_t) -> void:
		pass

	func _start_hatch_action(_s, key, _automatic) -> bool:
		hatch_starts.append(key)
		return true

	func _finish_deck_action(_s) -> void:
		pass

	func _close_hatch_after_crossing(_s, _key) -> void:
		pass

	func _hatch_in_use(_key, _s) -> bool:
		return true

	func find_loose_fish(_s):
		for it in items:
			if it.claimed_by == null:
				return it
		return null

	func pick_hatch() -> int:
		return 0

	func stow(c, _hatch_idx = 0) -> void:
		stowed.append(c)

	func cut_blood(_p, _amount) -> void:
		cuts += 1

	func _bucket_water_needed() -> bool:
		return false

	func rest_bunk_for(_s) -> Vector2:
		return bunk

	func rest_bunk_approach_for(_s) -> Vector2:
		return approach

	func begin_mob_rescue(s) -> void:
		mob_begun.append(s)

	func finish_mob_rescue(s, survivor) -> void:
		mob_ended.append([s, survivor])

	func _muster_arrive(_s) -> void:
		pass


func _make() -> StubGame:
	return StubGame.new()


func _add(gm: StubGame, who: String, role: int, p: Vector2) -> Sailor:
	var s := Sailor.new(gm, who, role, p)
	gm.sailors.append(s)
	return s


func test_order_walks_to_point() -> void:
	var gm := _make()
	var s := _add(gm, "Sato", Data.DECKHAND, Vector2(0, 0))
	var goal := Vector2(300, 50)
	s.order_to(goal)
	var arrived := false
	var t := 0.0
	while t < 15.0:
		s.update(DT)
		t += DT
		if s.pos.distance_to(goal) <= 20.0:
			arrived = true
			break
	check(arrived, "ordered deckhand reaches (300, 50) within 20 units in 15 s (at %s)" % [s.pos])


func test_order_below_climbs_to_lower_deck() -> void:
	var gm := _make()
	var s := _add(gm, "Sato", Data.DECKHAND, Vector2(0, 0))
	var goal := Vector2(-50, 0)
	s.order_to(goal, Data.BELOW)
	var arrived := false
	var t := 0.0
	while t < 30.0:
		s.update(DT)
		t += DT
		if s.level == Data.BELOW and s.ladder == null and s.pos.distance_to(goal) <= 20.0:
			arrived = true
			break
	check(arrived, "ordered to the lower deck, he climbs and ends on BELOW (level %d at %s)" % [s.level, s.pos])


func test_set_and_gaff_tasks() -> void:
	# Stern wanted: an idle deckhand takes the set.
	var gm := _make()
	var s := _add(gm, "Sato", Data.DECKHAND, Vector2(0, 0))
	gm.line.wanted["stern"] = true
	var t := 0.0
	while t < 3.0 and s.task != "set":
		s.update(DT)
		t += DT
	check(s.task == "set", "idle deckhand with the stern wanted takes the set (task %s)" % s.task)

	# Loose fish on deck: a deckhand gaffs it and lays it on the table.
	var gm2 := _make()
	var s2 := _add(gm2, "Ueda", Data.DECKHAND, Vector2(0, 0))
	var fish := StubCatch.new()
	gm2.items.append(StubItem.new(Vector2(100, 50), fish))
	var saw_gaff := false
	t = 0.0
	while t < 30.0 and gm2.table.raw.is_empty():
		s2.update(DT)
		t += DT
		if s2.task == "gaff":
			saw_gaff = true
	check(saw_gaff, "a loose fish on deck makes the deckhand gaff it")
	check(gm2.table.raw.size() == 1 and gm2.table.raw[0] == fish, "the gaffed fish ends up in table.raw")


func test_fish_on_table_is_dressed_and_stowed() -> void:
	var gm := _make()
	var s := _add(gm, "Ueda", Data.DECKHAND, Vector2(0, 0))
	var fish := StubCatch.new()
	gm.table.raw.append(fish)
	var t := 0.0
	while t < 60.0 and gm.stowed.is_empty():
		s.update(DT)
		t += DT
	check(gm.stowed.size() == 1, "a fish on the table is bled, gutted, sliced and stowed once within 60 s (t=%.1f)" % t)
	if gm.stowed.size() == 1:
		check(gm.stowed[0] == fish and fish.bled and fish.gutted and fish.sliced, "the stowed fish is the dressed one")
	check(gm.cuts >= 3, "cut_blood called for the bleed, the gut and the slice (%d)" % gm.cuts)


func test_tired_sailor_rests_in_bunk() -> void:
	var gm := _make()
	var s := _add(gm, "Ueda", Data.DECKHAND, Vector2(0, 0))
	s.fatigue = 0.9
	var t := 0.0
	while t < 90.0 and not s.sleeping_in_bunk:
		s.update(DT)
		t += DT
	check(s.task == "rest", "fatigue 0.9 gives task rest (task %s)" % s.task)
	check(s.sleeping_in_bunk, "he reaches a bunk within 90 s")
	if s.sleeping_in_bunk:
		var before: float = s.fatigue
		for i in 100:
			s.update(DT)
		check(s.fatigue < before, "fatigue falls while he sleeps in the bunk (%.3f -> %.3f)" % [before, s.fatigue])


func test_fall_sighting_and_lifeline_rescue() -> void:
	var gm := _make()
	var observer := _add(gm, "Takeda", Data.DECKHAND, Vector2(-100, 0))
	observer.facing = 0.0                           # looking forward, toward the swimmer
	var swimmer := _add(gm, "Sato", Data.DECKHAND, Vector2(520, 0))
	swimmer.facing = 0.0
	swimmer._fall()
	check(swimmer.mode == Data.SWIMMING, "_fall puts him in SWIMMING (mode %d)" % swimmer.mode)

	# Half a second of continuous sighting raises the alarm.
	for i in 10:
		gm.crew.update_sightings(DT)
	check(gm.crew.alarm_target == swimmer, "a crewmate facing him raises the man-overboard alarm")
	check(observer.task == "rescue", "the observer is sent to the rail to rescue (task %s)" % observer.task)

	# The rescuer walks to the rail, throws a line and reels him in.
	var thrown := false
	var t := 0.0
	while t < 120.0 and swimmer.mode != Data.ABOARD:
		observer.update(DT)
		swimmer.update(DT)
		gm.crew.update_sightings(DT)
		if is_same(swimmer.lifeline, observer):
			thrown = true
		t += DT
	check(thrown, "a rescuer in range throws a line (lifeline held by the rescuer)")
	check(swimmer.mode == Data.ABOARD, "the lifeline brings him aboard (mode %d after %.1f s)" % [swimmer.mode, t])


func test_unrescued_swimmer_drowns() -> void:
	var gm := _make()
	var swimmer := _add(gm, "Sato", Data.DECKHAND, Vector2(520, 0))
	swimmer.facing = PI                             # facing away from the ship: no sighting
	swimmer.fatigue = 0.5
	swimmer._fall()
	var t := 0.0
	while t < 300.0 and swimmer.mode != Data.DEAD:
		swimmer.update(DT)
		t += DT
	check(swimmer.mode == Data.DEAD, "a swimmer with no rescue ends DEAD (t=%.0f s, fatigue %.2f)" % [t, swimmer.fatigue])


func _social_run(with_partner: bool) -> Array:
	## Runs 60 s with a low-morale deckhand. Returns [entered social, final morale].
	var gm := _make()
	var a := _add(gm, "Sato", Data.DECKHAND, Vector2(0, 0))
	a.morale = 0.3
	a.social_cd = 0.0
	if with_partner:
		_add(gm, "Ueda", Data.DECKHAND, Vector2(200, 0))
	var entered := false
	var t := 0.0
	while t < 60.0:
		for s in gm.sailors:
			s.update(DT)
		if a.task == "social":
			entered = true
		t += DT
	return [entered, a.morale]


func test_social_partner_lifts_morale() -> void:
	var with_p := _social_run(true)
	var alone := _social_run(false)
	check(with_p[0], "a low-morale deckhand with a crewmate 200 units off enters social within 60 s")
	check(with_p[1] > alone[1], "social chat leaves him with higher morale than alone (%.3f vs %.3f)" % [with_p[1], alone[1]])
