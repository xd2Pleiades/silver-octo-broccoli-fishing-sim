extends SceneTree
## Trip soak on the real Game, no stubs: one captain's fishing trip per seed, played to the quay and the sale.
## Usage: godot --headless --path godot -s tests/soak.gd -- <seed> [max game seconds, default 3000] [v]
## The optional v prints every captain's log line and a status line every two game minutes.
## Starts the trip the way key L does (Game.start_fishing_trip), prints one "soak" row:
## days, sets, fish landed, men lost, fuel left and ice left at arrival, income (auction),
## costs (income minus profit) and profit (cash change over the trip, after settling at the quay).
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	seed(int(a[0]))
	var limit := float(a[1]) if a.size() > 1 else 3000.0
	var verbose := a.size() > 2 and a[2] == "v"
	var last_entry = null
	var next_status := 0.0
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	var t0: float = g.world.time
	var cash0: int = g.cash
	var earned0: int = g.earned
	var landed_total := 0
	var landed_prev := 0
	g.start_fishing_trip(3)
	var sets := 0
	var last_stage: String = g.line.stage
	var seen_dead := {}
	var lost := 0
	var swims := 0
	var seen_swim := {}
	var peak_water := 0.0
	var accepted := false
	var income := 0
	var t_arr := -1.0
	var t_end := -1.0
	var fuel_at := 0.0
	var ice_at := 0.0
	var reason := "ok"
	var left := false
	while g.world.time - t0 < limit:
		g.update(0.05, {})
		o.update(0.05)
		if verbose and not g.log_entries.is_empty() and g.log_entries.back() != last_entry:
			last_entry = g.log_entries.back()
			print("   [%s] %s" % [last_entry["stamp"], last_entry["text"]])
		if verbose and g.world.time >= next_status:
			next_status = g.world.time + 120.0
			print("   t=%d stage %s phase %d dist %.0f fuel %d ice %d bait %d hold %d alive %d timescale %d flood %.2f eng %.2f hold_w %.2f engine_hatch %s sea %.2f overtops %d hdg_vs_swell %.2f" % [
				roundi(g.world.time - t0), g.line.stage, g.line.phase, g.world.dist(), roundi(g.fuel),
				roundi(g.ice), roundi(g.bait_total()), g.hold.size(), g.sailors.filter(func(x): return x.mode != Data.DEAD).size(), g.timescale,
				g.ship.flood, g.ship.engine_flood, g.ship.hold_flood, g.ship.hatch_is_open("engine"), g.world.waves.strength,
				g.world.hull_waves.overtops_total if g.world.hull_waves != null else -1,
				fposmod(g.world.heading - g.world.waves.base_angle, TAU) / PI])
			for x in g.sailors:
				print("      %s %s task %s duty %s level %d fat %.2f health %.2f mode %d" % [x.name, x.role, x.task, x.duty, x.level, x.fatigue, x.health, x.mode])
		var lc: int = g.line.landed
		if lc < landed_prev:                       # a new set starts the count again at zero
			landed_prev = lc
		if lc > landed_prev:
			landed_total += lc - landed_prev
			landed_prev = lc
		var st: String = g.line.stage
		if st != last_stage:
			if st == "set":
				sets += 1
			last_stage = st
		peak_water = maxf(peak_water, g.ship.flood)
		for s in g.sailors:
			if s.mode == Data.SWIMMING and not seen_swim.has(s):
				seen_swim[s] = true
				swims += 1
			if s.mode == Data.DEAD and not seen_dead.has(s):
				seen_dead[s] = true
				lost += 1
		if g.auction_active and not accepted:
			g._auction_accept_all()
			accepted = true
			income = g.earned - earned0
		if g.world.dist() > 1100.0:
			left = true
		if t_arr < 0.0 and left and g.docked():
			t_arr = g.world.time
			fuel_at = g.fuel
			ice_at = g.ice
		if t_arr >= 0.0 and t_end < 0.0 and g.world.time - t_arr > 60.0:
			t_end = g.world.time
			break
		if g.game_over:
			reason = "game over: " + g.game_over_reason
			break
		if not g.line.auto and t_arr < 0.0 and not g.docked() and g.world.dock_state == null and g.line.stage == "off":
			reason = "stood down away from the quay"
			break
	if t_arr < 0.0:
		reason = "never arrived: " + reason
		t_arr = g.world.time
		fuel_at = g.fuel
		ice_at = g.ice
	var profit: int = g.cash - cash0
	var costs: int = income - profit
	print("  last captain: ", g.crew.log.slice(-2))
	print("soak seed %d days %.2f sets %d landed %d lost %d overboard %d peak_water %.2f fuel %d ice %d income %d costs %d profit %d %s" % [
		int(a[0]), (t_arr - t0) / Data.DAY_LEN, sets, landed_total, lost, swims, peak_water,
		roundi(fuel_at), roundi(ice_at), income, costs, profit, reason])
	quit()
