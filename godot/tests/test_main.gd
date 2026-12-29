extends "res://tests/test_base.gd"
## The playable main scene, headless, with the interface: 600 steps with auto fishing on the ground,
## then on until the line is hauling. Checks the ship transform against the sim, the crew models
## against their sailors, and that no rope point above the waterline lies inside the hull outline
## while the line is being set and hauled. Reports the frame time.

const STEPS := 600
const MAX_STEPS := 8000
const TOL_M := 0.3
const REACH_M := 1.2                 # from a man's middle to his outstretched hands


func test_main_on_the_ground() -> void:
	var main = load("res://main.tscn").instantiate()
	var root: Node = Engine.get_main_loop().root
	root.add_child(main)
	var g = main.game
	check(g != null, "main creates the game (ready has run in the live tree)")
	check(main.ui != null, "the interface is in the scene")
	g.world.ship_pos = g.world.fishing_ground()
	if not g.line.auto:
		g.line.toggle_auto()
	check(g.line.auto, "auto fishing is on")

	var u: float = Data.U
	var hull: PackedVector2Array = g.ship.hull
	var usec_total := 0
	var usec_max := 0
	var steps := 0
	var phases := {}
	var rope_points := 0
	var rope_inside := 0
	var hauled := false
	var turns := 0
	var doubled := 0
	while steps < MAX_STEPS and (steps < STEPS or not hauled):
		main._process(0.05)
		steps += 1
		usec_total += main.frame_usec
		usec_max = maxi(usec_max, main.frame_usec)
		var ph: int = g.line.phase
		phases[ph] = true
		if ph == Data.HAULING:
			hauled = true
		if steps % 20 == 0 and ph != Data.IDLE and not g.line.pts.is_empty():
			var c: Array = main.line_view.last_chain
			for j in range(1, c.size() - 1):
				var a: Vector3 = (c[j] - c[j - 1]) * Vector3(1.0, 0.0, 1.0)
				var b: Vector3 = (c[j + 1] - c[j]) * Vector3(1.0, 0.0, 1.0)
				turns += 1
				if a.length() > 0.5 and b.length() > 0.5 and a.angle_to(b) > 2.4:
					doubled += 1
		if ph == Data.SETTING or ph == Data.HAULING:
			for v in main.line_view.last_samples_local:
				# Below the rail the rope must be outside the hull. The run from the hauler's drum to the
				# rail is above the rail, so it is left out of this check.
				if v.y > Data.WATERLINE_Y and v.y < LineView.RAIL_H - 0.02:
					rope_points += 1
					if _inside(Vector2(v.x / u, v.z / u), hull):
						rope_inside += 1

	check(_has_text(main.ui.hud), "the HUD shows text")
	check(_has_text(main.ui.crew_panel), "the crew bar shows the men")

	var sp: Vector2 = g.world.ship_pos
	var o: Vector3 = main.ship_root.transform.origin
	near(o.x, sp.x * u, 0.01, "ship x matches world.ship_pos")
	near(o.z, sp.y * u, 0.01, "ship z matches world.ship_pos")

	check(main.crew_view.model_count() == 6, "crew view has six models, got %d" % main.crew_view.model_count())
	var checked := 0
	for s in g.sailors:
		var m = main.crew_view.model_of(s)
		check(m != null, "sailor %s has a model" % s.name)
		if m == null:
			continue
		if s.mode == Data.ABOARD and s.ladder == null:
			var local := Vector3(s.pos.x * u, float(Data.LEVEL_Y[int(s.level)]), s.pos.y * u)
			var want: Vector3 = main.ship_root.transform * local
			var got: Vector3 = m.transform.origin
			check(got.distance_to(want) <= TOL_M,
					"%s is %.3f m from his deck place" % [s.name, got.distance_to(want)])
			checked += 1
	check(checked > 0, "at least one sailor is on deck to check")

	check(phases.has(Data.SETTING), "the line was set during the run")
	check(hauled, "the line was hauled during the run")
	check(rope_points > 0, "rope points were sampled while setting or hauling")
	check(turns > 0 and doubled * 100 <= turns, "the rope does not double back on itself (%d of %d turns)" % [doubled, turns])
	check(rope_inside == 0, "no rope point below the rail is inside the hull (%d of %d)" % [rope_inside, rope_points])

	# A swimmer on a lifeline: the rope must end at his hands, within reach of his middle.
	var thrower = g.sailors[0]
	var swimmer = g.sailors[2]
	thrower.mode = Data.ABOARD
	thrower.level = Data.MAIN
	thrower.pos = Vector2(60.0, float(g.ship.beam) * 0.5 - 40.0)
	thrower.task = "rescue"
	thrower.line_state = "throw"
	thrower.working = false
	swimmer.mode = Data.SWIMMING
	swimmer.wpos = g.world.world_of(Vector2(60.0, float(g.ship.beam) * 0.5 + 300.0))
	swimmer.wvel = Vector2.ZERO
	swimmer.lifeline = thrower
	main.refresh(0.05)
	var end = main.crew_view.lifeline_end(swimmer)
	check(end != null, "the swimmer has a lifeline end")
	if end != null:
		var sw: Vector2 = swimmer.wpos * u
		var horiz: float = Vector2(end.x, end.z).distance_to(sw)
		check(horiz <= REACH_M, "the lifeline ends %.3f m from the swimmer" % horiz)
		# Measured from the water where he swims: he rides the waves, so mean sea level says nothing.
		var above: float = end.y - float(main.sea.height_at(sw))
		check(above > -0.5 and above < 1.8, "the lifeline end is at a swimmer's height above the water (%.2f m)" % above)

	var mean_ms: float = float(usec_total) / steps / 1000.0
	print("TIMING _process mean %.2f ms, max %.2f ms over %d calls" % [mean_ms, float(usec_max) / 1000.0, steps])

	root.remove_child(main)
	main.free()


## True when most visible labels under n have text, so an interface that is never synced fails.
func _has_text(n: Node) -> bool:
	var full := 0
	var all := 0
	for l in n.find_children("*", "Label", true, false):
		if not l.visible:
			continue
		all += 1
		full += int(l.text != "")
	return all > 5 and full * 2 > all


## Even-odd test. Geometry2D.is_point_in_polygon answered "inside" for a rope point 2 m astern of the hull,
## and "outside" when it was moved by 0.001 units.
func _inside(p: Vector2, poly: PackedVector2Array) -> bool:
	var inside := false
	var j: int = poly.size() - 1
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside
