extends "res://tests/test_base.gd"
## Lookouts and automatic fishing together: a school the crew has seen changes where she goes.

func test_auto_hunt_uses_lookouts() -> void:
	seed(2)
	var g = load("res://sim/game.gd").new()
	var o = load("res://sim/orders.gd").new(g)
	var w = g.world
	w.auto_weather = false
	w.sea_state = 0.1
	w.ship_pos = w.fishing_ground() + Vector2(-9000, -6000)
	g.line.toggle_auto()
	var man = g.sailors[3]          # green hands see almost nothing; he is a skilled one
	man.skill = 0.8
	var routed := false
	var spotted := false
	for i in 2400:
		if i == 200:
			w._spawn_hotspot()
			var far = w.hotspots[0] if not w.hotspots.is_empty() else null
			check(far != null, "schools exist at sea")
			if far == null:
				return
		g.update(0.05, {})
		if i >= 200:
			var h = w.hotspots[0]
			var p: Vector2 = w.world_of(man.pos + Vector2.RIGHT.rotated(man.facing) * 1100.0)
			h.x = p.x
			h.y = p.y
			h.strength_now = 1.0
			for s in g.sailors:
				spotted = spotted or (s.gut_spot != null and s.gut_confidence > 0.6)
		o.update(0.05)
		if spotted and g.line._best_detected_hotspot() != null:
			routed = true
			break
	check(spotted, "a lookout became confident")
	check(routed, "the longline crew knows about the school")
	g.line._route_to_hotspot(g.world.hotspots[0])
	check(g.world.destination != null, "she steers for it")
