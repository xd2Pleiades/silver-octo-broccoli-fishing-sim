extends SceneTree
## Longer look for softlocks: godot --headless --path godot -s tests/soak.gd -- <seed> <game seconds>
## Plays automatic trips back to back and prints one line per trip.
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	seed(int(a[0]))
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	var limit := float(a[1])
	var trips := 0
	var last_change := 0.0
	var state := ""
	g.line.toggle_auto()
	while g.world.time < limit and not g.game_over:
		g.update(0.05, {})
		o.update(0.05)
		var now := "%s %d %s %s" % [g.line.stage, g.line.phase, g.world.dock_state, g.auction_active]
		if now != state:
			state = now
			last_change = g.world.time
		if g.world.time - last_change > 900.0:
			print("seed ", a[0], " STUCK at t=", roundi(g.world.time), " ", state, " pos ", g.world.ship_pos, " fuel ", roundi(g.fuel), " tasks ", g.sailors.map(func(s): return [s.task, s.mode]), " log ", g.crew.log.slice(-4))
			break
		if g.auction_active:
			var n: int = g.hold.size()
			g._auction_accept_all()
			for i in 1200:
				g.update(0.05, {})
			trips += 1
			print("seed ", a[0], " trip ", trips, " t=", roundi(g.world.time), " fish ", n, " cash ", roundi(g.cash), " crew ", g.sailors.size(), " aboard ", g.sailors.filter(func(s): return s.mode == Data.ABOARD).size())
			if not g.line.auto:
				g.line.toggle_auto()
	print("seed ", a[0], " END t=", roundi(g.world.time), " trips ", trips, " game_over ", g.game_over, " ", g.game_over_reason, " dead ", g.sailors.filter(func(s): return s.mode == Data.DEAD).size(), " state ", state)
	quit()
