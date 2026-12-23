extends "res://tests/test_base.gd"
## Acceptance: a whole automatic fishing trip on the real Game, no stubs.
## Python game, same orders, three seeds: set at 52 s, soak 82-120, haul 148-185,
## return 229-617, auction 371-818, 2-3 fish landed of up to 14 hooked. Some trips lose men.

func _trip(sd: int) -> Dictionary:
	seed(sd)
	var g = load("res://sim/game.gd").new()
	g.line.toggle_auto()
	var ev := {}
	var last := ""
	var tasks := {}
	var landed := 0
	for i in 20000:
		g.update(0.05, {})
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
	near(ev.get("set", -1), 52, 8, "reaches the grounds and sets")
	check(ev.get("soak", 0) > 75 and ev.get("soak", 0) < 150, "line is out: %s" % ev.get("soak", 0))
	check(ev.get("haul", 0) > 135 and ev.get("haul", 0) < 220, "haul starts: %s" % ev.get("haul", 0))
	check(ev.has("return"), "haul ends and she turns for home")
	check(ev.has("auction") and ev.get("auction", 0) < 850, "alongside with the auction open: %s" % ev.get("auction", 0))
	var g = r.g
	check(g.world.ship_pos.distance_to(g.world.berth) < 100.0, "really at the berth: %s" % g.world.ship_pos)
	if g.auction_active:
		var cash: float = g.cash
		var n: int = g.hold.size()
		g._auction_accept_all()
		check(n > 0 and g.hold.is_empty() and g.earned > 0, "catch sold")
		check(g.fuel > 650 and g.cash != cash, "restocked and paid")
	for t in ["set", "haul", "engine", "post", "gaff", "dress"]:
		check(r.tasks.has(t), "someone did: " + t)
