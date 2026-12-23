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
