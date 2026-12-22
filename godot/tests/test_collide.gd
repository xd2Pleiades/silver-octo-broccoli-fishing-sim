extends "res://tests/test_base.gd"
## Line gear against the coast, breakwater and the real hull, compared with Python.

class G extends RefCounted:
	var ship
	var no_hull_waves := true
	var mob_rescue_mode := "idle"

func test_collisions() -> void:
	var g := G.new()
	g.ship = load("res://sim/ship.gd").new()
	var w = World.new(g)
	w.ship_pos = Vector2(9000, 9000)
	w.heading = 0.6
	var c: Dictionary = golden()["collide"]
	for r in c["points"]:
		var o: Array = w.collide_longline_point(Vector2(r[0][0], r[0][1]), 27.0)
		check(o[1] == r[2] and o[0].distance_to(Vector2(r[1][0], r[1][1])) < 0.1, "point %s: %s" % [r, o])
	for r in c["segments"]:
		var o: Array = w.collide_longline_segment(Vector2(r[0][0], r[0][1]), Vector2(r[1][0], r[1][1]), 6.0)
		check(o[2] == r[4] and o[0].distance_to(Vector2(r[2][0], r[2][1])) < 0.1 and o[1].distance_to(Vector2(r[3][0], r[3][1])) < 0.1, "segment %s: %s" % [r, o])
