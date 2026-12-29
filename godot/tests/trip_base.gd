extends "res://tests/test_base.gd"
## Acceptance: a whole captain's fishing trip (key L: Game.start_fishing_trip(Data.TRIP_DAYS)) on the real Game,
## no stubs. The grounds are 180 nm out: the passage takes about 250 game seconds, so the first set is at about
## 250 s. Sets follow one after another until the time, fuel, bait or ice say go home; then the passage back and the sale.
## Was (old 35 nm grounds, one set by L): set at 52 s, return by 617 s, auction by 850 s.
## test_voyage.gd checks distance, length, sets, fuel and the timescale for three seeds.

func _trip(sd: int) -> Dictionary:
	seed(sd)
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	g.start_fishing_trip(Data.TRIP_DAYS)
	var ev := {}
	var last := ""
	var tasks := {}
	var landed := 0
	for i in 60000:
		g.update(0.05, {})
		o.update(0.05)
		if g.line.stage != last:
			last = g.line.stage
			if not ev.has(last):
				ev[last] = roundi(g.world.time)
		landed = maxi(landed, g.line.landed)
		for s in g.sailors:
			tasks[s.task] = tasks.get(s.task, 0) + 1
		if g.auction_active:
			ev["auction"] = roundi(g.world.time)
			break
	print("  seed ", sd, " ", ev, " landed ", landed, " hold ", g.hold.size(), " fuel ", roundi(g.fuel), " tasks ", tasks.keys(), " log ", g.crew.log.slice(-3))
	return {"g": g, "ev": ev, "landed": landed, "tasks": tasks}


func _check_trip(sd: int) -> void:
	var r := _trip(sd)
	var ev: Dictionary = r.ev
	check(ev.has("set"), "reaches the grounds and sets")
	check(ev.get("set", 0) > 200 and ev.get("set", 0) < 330, "the passage out takes about 9 game hours: set at %s" % ev.get("set", -1))
	check(ev.has("soak") and ev.get("soak", 0) > ev.get("set", 0), "line is out and soaking")
	check(ev.has("haul") and ev.get("haul", 0) > ev.get("soak", 0), "haul starts after the soak")
	check(ev.has("return"), "the trip ends with the passage home")
	check(ev.has("auction") and ev.get("auction", 0) < 3.7 * Data.DAY_LEN, "alongside with the auction open: %s" % ev.get("auction", 0))
	var g = r.g
	check(g.world.ship_pos.distance_to(g.world.berth) < 100.0, "really at the berth: %s" % g.world.ship_pos)
	if g.auction_active:
		var cash: int = g.cash
		var n: int = g.hold.size()
		var fuel_left: float = g.fuel
		g._auction_accept_all()
		check(n > 0 and g.hold.is_empty() and g.earned > 0, "catch sold")
		check(fuel_left > 0.1 * Data.FUEL_CAP, "fuel left over 10%% at arrival: %d" % roundi(fuel_left))
		check(g.cash != cash, "paid")
	for t in ["set", "haul", "engine", "post", "gaff", "dress"]:
		check(r.tasks.has(t), "someone did: " + t)
