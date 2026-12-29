extends "res://tests/test_base.gd"
## Shared by the voyage tests (test_voyage.gd, test_voyage_b.gd, test_voyage_c.gd): one captain's three-day trip
## (key L, which is Game.start_fishing_trip(Data.TRIP_DAYS)) played by the crew on the real Game, no stubs.
## Per seed: the grounds are over 150 nm out; the trip is 2.3 to 3.7 game days; at least three sets (two if
## a man was lost or the weather stopped the work); alongside with the auction open; fuel over 10% left at
## arrival; key T gives twelve times on passage and never off it; the clock drops to one when she reaches the grounds.
## Split over three files (seeds 1, 2 and 3) so they can run side by side.

func _voyage(sd: int) -> Dictionary:
	seed(sd)
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	var t0: float = g.world.time
	g.start_fishing_trip(Data.TRIP_DAYS)
	var out := {"max_dist": 0.0, "sets": 0, "lost": 0, "days": -1.0, "arrived": false, "fuel": 0.0,
		"ts_bad": false, "grounds_drop": false, "pressed": false, "grounds_seen": false, "storm": false}
	var last_stage: String = g.line.stage
	var seen_dead := {}
	for i in 60000:
		g.update(0.05, {})
		o.update(0.05)
		if not out.pressed and g.line.stage == "travel":
			o.key("t")
			o.key("t")
			o.key("t")
			out.pressed = true
		var st: String = g.line.stage
		out.storm = out.storm or g.line.storm_wait
		if st != last_stage:
			if st == "set":
				out.sets += 1
				if not out.grounds_seen:
					out.grounds_seen = true
					out.grounds_drop = o.timescale == 1
			last_stage = st
		if o.timescale == 12 and st != "travel" and st != "return":
			out.ts_bad = true
		out.max_dist = maxf(out.max_dist, g.world.dist())
		for s in g.sailors:
			if s.mode == Data.DEAD and not seen_dead.has(s):
				seen_dead[s] = true
				out.lost += 1
		if g.auction_active:
			out.arrived = g.world.ship_pos.distance_to(g.world.berth) < 100.0
			out.days = (g.world.time - t0) / Data.DAY_LEN
			out.fuel = g.fuel
			break
	print("  voyage seed %d: days %.2f sets %d lost %d max %.0f nm fuel %d timescale %d" % [sd, out.days, out.sets,
			out.lost, out.max_dist / Data.NM_DESIGN, roundi(out.fuel), o.timescale])
	return out


func check_voyage(sd: int) -> void:
	var r := _voyage(sd)
	check(r.max_dist > 150.0 * Data.NM_DESIGN, "seed %d: the grounds are over 150 nm out (%.0f nm)" % [sd, r.max_dist / Data.NM_DESIGN])
	check(r.days >= 2.3 and r.days <= 3.7, "seed %d: trip length 2.3 to 3.7 game days (%.2f)" % [sd, r.days])
	check(r.sets >= 3 or (r.sets >= 2 and (r.lost > 0 or r.storm)), "seed %d: at least three sets, or two after a storm or a loss (%d, lost %d, storm %s)" % [sd, r.sets, r.lost, r.storm])
	check(r.arrived, "seed %d: alongside with the auction open" % sd)
	check(r.fuel > 0.1 * Data.FUEL_CAP, "seed %d: fuel over 10%% left at arrival (%d)" % [sd, roundi(r.fuel)])
	check(not r.ts_bad, "seed %d: twelve times only while on passage" % sd)
	check(r.grounds_drop, "seed %d: the clock drops to one when she reaches the grounds" % sd)
