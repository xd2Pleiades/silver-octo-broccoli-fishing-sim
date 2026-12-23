extends "res://tests/test_base.gd"
## Orders on the real Game: keys, right-click menus, steering, routes and crew lookouts.

const GAME := "res://sim/game.gd"
const ORDERS := "res://sim/orders.gd"
const HOTSPOT := "res://sim/hotspot.gd"
const STEP := 0.05


func _start() -> Array:
	var game = load(GAME).new()
	var orders = load(ORDERS).new(game)
	return [game, orders]


func _run(game, orders, seconds: float) -> void:
	for i in range(int(round(seconds / STEP))):
		game.update(STEP, {})
		orders.update(STEP)


func _run_until(game, orders, limit: float, done: Callable) -> bool:
	for i in range(int(round(limit / STEP))):
		if done.call():
			return true
		game.update(STEP, {})
		orders.update(STEP)
	return done.call()


func _find(menu: Dictionary, label_start: String) -> Variant:
	for o in menu.get("options", []):
		if str(o["label"]).begins_with(label_start):
			return o
	return null


func test_captain_helm_key_and_sea_order() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var captain = game.sailors[0]
	check(orders.selected == captain, "captain is selected at the start")
	check(orders.key("7"), "key 7 is a command")
	check(game.helm_operator == captain, "key 7 with the captain selected makes him helm operator")
	var w = game.world
	var target: Vector2 = w.ship_pos + Vector2(900, 0)     # beyond the 450-unit arrival radius
	var before: float = w.ship_pos.distance_to(target)
	check(orders.sea_order(target), "sea_order is accepted")
	_run(game, orders, 40.0)
	check(w.ship_pos.distance_to(target) < before,
			"after 40 s the ship is nearer the steer-to point (%.1f -> %.1f)" % [before, w.ship_pos.distance_to(target)])


func test_move_order_brings_deckhand_to_point() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var hand = game.sailors[2]
	orders.select(hand)
	check(orders.selected == hand, "select makes the deckhand the selected sailor")
	var point := Vector2(300, 60)
	check(orders.move_order(point, Data.MAIN), "move_order is accepted for the deckhand")
	_run(game, orders, 30.0)
	check(hand.pos.distance_to(point) <= 40.0, "deckhand within 40 units of (300, 60) after 30 s (%.1f)" % hand.pos.distance_to(point))


func test_auto_fishing_manual_set_and_haul_keys() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var ln = game.line
	check(orders.key("l"), "key l is a command")
	check(ln.auto, "key l turns auto fishing on")
	orders.key("l")
	check(not ln.auto, "key l again turns auto fishing off")
	game.world.ship_pos = game.world.fishing_ground()
	check(orders.key("p"), "key p is a command")
	check(ln.stage == "set", "key p away from harbour starts a set (stage %s)" % ln.stage)
	var soaking: bool = _run_until(game, orders, 900.0, func(): return ln.stage == "soak")
	check(soaking, "the line reaches soaking")
	check(orders.key("j"), "key j is a command")
	# The natural soak lasts 60 s; a haul inside 10 s can only come from key j.
	var hauling: bool = _run_until(game, orders, 10.0, func(): return ln.phase == Data.HAULING)
	check(hauling, "key j starts a haul once soaking")


func test_hatch_menu_opens_hold_hatch() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var ship = game.ship
	var was_open: bool = ship.hatch_is_open("hold_1")
	var menu: Dictionary = orders.deck_menu(ship.hatches[0].get_center(), Data.MAIN)
	var label: String = "Dog hatch shut" if was_open else "Open hatch"
	var opt: Variant = _find(menu, label)
	check(opt != null, "hold hatch menu offers '%s'" % label)
	if opt == null:
		return
	check(bool(opt["call"].call()), "the hatch order is accepted")
	var changed: bool = _run_until(game, orders, 30.0, func(): return ship.hatch_is_open("hold_1") != was_open)
	check(changed, "the hold hatch changes within 30 s of simulation")


func test_captain_menu_starts_three_day_trip() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var captain = game.sailors[0]
	var menu: Dictionary = orders.deck_menu(captain.pos, Data.MAIN, captain)
	var opt: Variant = _find(menu, "Fish: 3-day trip")
	check(opt != null, "captain menu offers the 3-day trip")
	if opt == null:
		return
	check(bool(opt["call"].call()), "the trip order is accepted")
	check(game.line.auto and game.line.trip_days == 3 and game.line.trip_end != null,
			"calling the option starts a 3-day trip")


func test_anchor_timescale_docking_duty_and_bait_keys() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	orders.key("a")
	check(game.anchor_deployed, "key a drops the anchor")
	orders.key("a")
	check(not game.anchor_deployed, "key a again weighs the anchor")
	check(orders.timescale == 1, "timescale starts at 1")
	orders.key("t")
	check(orders.timescale == 3, "key t: 1 -> 3")
	orders.key("t")
	check(orders.timescale == 6, "key t: 3 -> 6")
	orders.key("t")
	check(orders.timescale == 1, "key t: 6 -> 1")
	orders.key("d")
	check(game.world.dock_state != null, "key d starts docking")
	orders.key("d")
	check(game.world.dock_state == null, "key d again cancels docking")
	var hand = game.sailors[2]
	orders.select(hand)
	hand.set_duty("clean")
	orders.key("0")
	check(hand.duty == "", "key 0 clears the selected sailor's duty")
	var bait_before: String = game.bait_sel
	orders.key("k")
	check(game.bait_sel != bait_before, "key k changes the bait (%s -> %s)" % [bait_before, game.bait_sel])


func test_skilled_lookout_confirms_beam_school() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var w = game.world
	w.time = 137.5          # about noon on the first day
	game.weather.set_kind("clear", false)
	var lookout = game.sailors[1]          # Takeda, the veteran relief
	var facing: float = lookout.facing
	var deck_spot: Vector2 = lookout.pos + Vector2(cos(facing + 1.4), sin(facing + 1.4)) * 400.0
	var world_spot: Vector2 = w.world_of(deck_spot)
	var spot = load(HOTSPOT).new(world_spot.x, world_spot.y, "albacore", 1.0)
	w.hotspots.append(spot)
	# The veteran walks and turns in the simulation, so the school is kept 80 degrees off his
	# current heading (inside the 90-degree cone) each step. This tests the confidence rule, not his walk.
	var found: bool = false
	for i in range(int(round(60.0 / STEP))):
		var on_beam: Vector2 = lookout.pos + Vector2(cos(lookout.facing + 1.4), sin(lookout.facing + 1.4)) * 400.0
		var beam_world: Vector2 = w.world_of(on_beam)
		spot.x = beam_world.x
		spot.y = beam_world.y
		game.update(STEP, {})
		orders.update(STEP)
		if spot.detected_by != null:
			found = true
			break
	check(found, "a beam school at strength 1 is confirmed within 60 s")
	check(spot.detected_by == lookout, "the school is detected_by the skilled sailor who faces it")
	check(spot.detected_at != null, "detected_at is stamped")


func test_set_route_puts_waypoints_and_heads_for_first() -> void:
	var st = _start()
	var game = st[0]
	var orders = st[1]
	var w = game.world
	var p1: Vector2 = w.ship_pos + Vector2(900, 0)
	var p2: Vector2 = w.ship_pos + Vector2(900, 600)
	check(orders.set_route([p1, p2]), "set_route is accepted")
	check(w.route_waypoints.size() == 2, "world.route_waypoints holds both points")
	check(w.route_waypoints.size() == 2 and w.route_waypoints[0] == p1 and w.route_waypoints[1] == p2,
			"route_waypoints are the two points in order")
	_run(game, orders, 1.0)
	check(w.destination != null and w.destination == p1, "the ship heads for the first waypoint")
	var start_dist: float = w.ship_pos.distance_to(p1)
	_run(game, orders, 4.0)
	check(w.ship_pos.distance_to(p1) < start_dist, "after 4 s the ship is nearer the first waypoint")
	var reached: bool = _run_until(game, orders, 40.0, func(): return w.route_waypoints.size() < 2)
	check(reached, "the first waypoint is reached and popped from the route within 40 s")


func test_key_list_is_exact() -> void:
	var st = _start()
	var orders = st[1]
	var covered: Array = ["a", "d", "n", "t", "comma", "period", "l", "p", "j", "m", "bracketleft",
			"bracketright", "k", "y", "u", "v", "0", "1", "2", "3", "4", "5", "6", "7", "h", "r", "i", "o",
			"w", "b", "q", "e", "tab", "f4"]
	check(covered.size() == 34, "34 covered keys")
	for k in covered:
		check(orders.key(k), "key %s is a command" % k)
	var not_covered: Array = ["c", "f", "f1", "f2", "f3", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12",
			"g", "x", "z", "space", "left", "right", "up", "down", "escape"]
	for k in not_covered:
		check(not orders.key(k), "key %s is not an order" % k)
