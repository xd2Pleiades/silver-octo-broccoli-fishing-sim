extends "res://tests/voyage_base.gd"
## Timescale keys and drops on passage, and the seed 2 voyage (see voyage_base.gd).

func test_voyage_seed_2() -> void:
	check_voyage(2)


func test_timescale_keys_and_drops() -> void:
	seed(2)
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	o.key("t")
	o.key("t")
	o.key("t")
	check(o.timescale == 1, "key T off passage never gives twelve (got %d)" % o.timescale)
	g.start_fishing_trip(Data.TRIP_DAYS)
	g.update(0.05, {})
	o.update(0.05)
	check(g.line.stage == "travel", "the trip starts on passage (stage %s)" % g.line.stage)
	o.key("t")
	o.key("t")
	o.key("t")
	check(o.timescale == 12, "key T cycles 1 -> 3 -> 6 -> 12 on passage (got %d)" % o.timescale)
	for i in 20:
		g.update(0.05, {})
		o.update(0.05)
	check(o.timescale == 12, "twelve stays on while steaming (got %d)" % o.timescale)
	g.line.fight = RefCounted.new()
	o.update(0.05)
	check(o.timescale == 1, "a fight drops twelve to one (got %d)" % o.timescale)
	check(g.crew.log.size() > 0 and str(g.crew.log[-1]).contains("Fish on"), "the captain says why")
	g.line.fight = null
	o.key("t")
	o.key("t")
	o.key("t")
	o.update(0.05)
	check(o.timescale == 12, "twelve again on passage (got %d)" % o.timescale)
	g.crew.alarm_target = g.sailors[0]
	o.update(0.05)
	check(o.timescale == 1, "a man overboard drops twelve to one (got %d)" % o.timescale)
	g.crew.alarm_target = null
