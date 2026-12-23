extends "res://tests/test_base.gd"
## Autodock from open sea on the real game. The Python game fails all three of these.

func test_autodock_from_sea() -> void:
	for c in [[Vector2(9000, 6000), 0.3], [Vector2(14000, 9000), 2.0], [Vector2(3000, 1500), 0.0], [Vector2(-4000, 3000), 1.0]]:
		seed(1)
		var g = load("res://sim/game.gd").new()
		var w = g.world
		w.ship_pos = c[0]
		w.heading = c[1]
		w.auto_weather = false
		w.sea_state = 0.1
		w.start_dock()
		var fouled := false
		for i in 3000:
			g.update(0.05, {})
			fouled = fouled or w.blocked(w.ship_pos)
			if g.auction_active or w.dock_state == null:
				break
		check(w.dock_result == "arrived", "from %s: %s at %s after %d s" % [c[0], w.dock_result, w.ship_pos, w.time])
		check(not fouled, "never touched the coast from %s" % c[0])


func test_autodock_in_bad_weather() -> void:
	for c in [[Vector2(9000, 6000), 0.5, 0.8], [Vector2(9000, 6000), 0.8, -2.3], [Vector2(14000, 9000), 0.5, 2.0], [Vector2(12000, 9000), 0.8, 1.6]]:
		seed(1)
		var g = load("res://sim/game.gd").new()
		var w = g.world
		w.ship_pos = c[0]
		w.auto_weather = false
		w.sea_state = c[1]
		g.weather.set_kind("storm" if c[1] > 0.6 else "rain")
		g.weather.wind_dir = c[2]
		w.start_dock()
		for i in 4000:
			g.update(0.05, {})
			if w.dock_result == "arrived":
				break
			# A man overboard rightly breaks off the docking; carry on once he is out of the water.
			if w.dock_state == null and g.crew.alarm_target == null:
				w.start_dock()
		check(w.dock_result == "arrived", "sea %s wind %s: %s at %s after %d s" % [c[1], c[2], w.dock_result, w.ship_pos, w.time])
