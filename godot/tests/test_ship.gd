extends "res://tests/test_base.gd"
## Ship geometry, walking routes, the water model and washes, compared with the Python game
## through golden.json (made by tools/make_godot_golden.py).

const TOL := 0.01


class StubCrew:
	var said: Array = []

	func say(text) -> void:
		said.append(text)


class StubWaves:
	var strength: float = 0.0


class StubWorld:
	var waves := StubWaves.new()
	var hull_waves = null
	var hull_strikes: Array = []


class StubG:
	var world := StubWorld.new()
	var engine_ok: bool = true
	var fuel: float = 500.0
	var engine_power: float = 0.6
	var crew := StubCrew.new()
	var gaffs: int = 3
	var time_since_wave_msg: float = 0.0


func _pt_near(a: Vector2, b, msg: String) -> void:
	check(absf(a.x - float(b[0])) <= TOL and absf(a.y - float(b[1])) <= TOL,
			"%s: got (%s, %s), want (%s, %s)" % [msg, a.x, a.y, b[0], b[1]])


func test_ship_geometry() -> void:
	var gold: Dictionary = golden()["ship"]
	var s := Ship.new()

	var hull_g: Array = gold["hull"]
	check(s.hull.size() == hull_g.size(), "hull point count %d vs %d" % [s.hull.size(), hull_g.size()])
	for i in range(mini(hull_g.size(), s.hull.size())):
		_pt_near(s.hull[i], hull_g[i], "hull %d" % i)

	var mk: Dictionary = gold["markers"]
	for k in mk.keys():
		check(s.markers.has(k), "marker %s exists" % k)
		if s.markers.has(k):
			_pt_near(s.markers[k], mk[k], "marker " + k)

	var st: Dictionary = gold["stations"]
	for k in st.keys():
		check(s.wheelhouse_stations.has(k), "station %s exists" % k)
		if s.wheelhouse_stations.has(k):
			_pt_near(s.wheelhouse_stations[k], st[k], "station " + k)

	var lg: Array = gold["links"]
	check(s.links.size() == lg.size(), "link count %d vs %d" % [s.links.size(), lg.size()])
	for i in range(mini(lg.size(), s.links.size())):
		var lk = s.links[i]
		var entry: Array = lg[i]
		check(lk.name == entry[0] and lk.kind == entry[1], "link %d name and kind" % i)
		for pair in entry[2]:
			_pt_near(lk.pos(int(pair[0])), pair[1], "link %s end %d" % [entry[0], int(pair[0])])

	check(s.walls.size() == int(gold["n_walls"]), "n_walls %d vs %s" % [s.walls.size(), gold["n_walls"]])
	check(s.open_edges.size() == int(gold["n_open_edges"]), "n_open_edges %d vs %s" % [s.open_edges.size(), gold["n_open_edges"]])
	check(s.solids.size() == int(gold["n_solids"]), "n_solids %d vs %s" % [s.solids.size(), gold["n_solids"]])

	var bs: Array = gold["bunk_stands"]
	check(s.bunk_stands.size() == bs.size(), "bunk stand count")
	for i in range(mini(bs.size(), s.bunk_stands.size())):
		_pt_near(s.bunk_stands[i], bs[i], "bunk stand %d" % i)

	var bsol: Array = gold["below_solids"]
	check(s.below_solids.size() == bsol.size(), "below solid count %d vs %d" % [s.below_solids.size(), bsol.size()])
	for i in range(mini(bsol.size(), s.below_solids.size())):
		var r: Rect2 = s.below_solids[i]
		var g: Array = bsol[i]
		near(r.position.x, float(g[0]), TOL, "below solid %d x" % i)
		near(r.position.y, float(g[1]), TOL, "below solid %d y" % i)
		near(r.size.x, float(g[2]), TOL, "below solid %d w" % i)
		near(r.size.y, float(g[3]), TOL, "below solid %d h" % i)

	for e in gold["nearest_hull"]:
		var q := Vector2(float(e[0][0]), float(e[0][1]))
		_pt_near(s.nearest_hull_point(q), e[1], "nearest hull to (%s, %s)" % [q.x, q.y])


func test_paths() -> void:
	var s := Ship.new()
	var paths: Array = golden()["paths"]
	check(paths.size() > 0, "golden paths present")
	for e in paths:
		var lv: int = int(e[0])
		var a := Vector2(float(e[1][0]), float(e[1][1]))
		var b := Vector2(float(e[2][0]), float(e[2][1]))
		var tag := "path L%d %s -> %s" % [lv, e[1], e[2]]
		check(s.maps[lv].connected(a, b) == bool(e[3]), tag + " connected")
		var route: Array = s.find_path(a, b, lv)
		check(route.size() == int(e[4]), "%s n_points %d vs %d" % [tag, route.size(), int(e[4])])
		var n := 0.0
		var q := a
		for r in route:
			n += q.distance_to(r)
			q = r
		near(n, float(e[5]), 1.0, tag + " length")


func test_flooding_engine_hatch() -> void:
	# 120 s at a steady 1.0 sea: an open engine hatch must take on more bilge water than a shut one.
	var s_open := Ship.new()
	var s_closed := Ship.new()
	s_open.hatch_states["engine"] = true
	var g_open := StubG.new()
	var g_closed := StubG.new()
	g_open.world.waves.strength = 1.0
	g_closed.world.waves.strength = 1.0
	for _i in range(1200):
		s_open.update_water(0.1, g_open)
		s_closed.update_water(0.1, g_closed)
	check(s_open.engine_flood > s_closed.engine_flood,
			"open engine hatch floods more: open %s, closed %s" % [s_open.engine_flood, s_closed.engine_flood])


func test_stbd_wash() -> void:
	var s := Ship.new()
	var g := StubG.new()
	g.gaffs = 0
	var wet0: float = s.wet
	var flood0: float = s.flood
	s.spawn_wash("stbd", 0.8, g, 0.0)
	check(s.wet > wet0, "wet rises after a starboard wash (%s -> %s)" % [wet0, s.wet])
	check(s.flood > flood0, "flood rises after a starboard wash (%s -> %s)" % [flood0, s.flood])
	check(s.washes.size() == 1, "one wash spawned")
	# A sheet has no area until it has aged, so age it half a second before probing.
	s.update_water(0.5, g)
	var w = s.washes[0]
	var p := Vector2(w.cx, s.beam * 0.5 - 20.0)
	var push: Vector2 = s.wash_push(p)
	check(push.length() > 0.0, "wash_push is non-zero inside the starboard sheet (%s)" % push)
