extends "res://tests/test_base.gd"
## The playable main scene, headless: 600 steps with auto fishing on the ground. Checks the ship
## transform against the sim, the crew models against their sailors, and reports the frame time.

const STEPS := 600
const TOL_M := 0.3


func test_main_600_steps_on_the_ground() -> void:
	var main = load("res://main.tscn").instantiate()
	var root: Node = Engine.get_main_loop().root
	root.add_child(main)
	# Inside _initialize the tree has not started its frames, so the queued _ready has not run yet.
	if main.game == null:
		main._ready()
	check(main.ui != null, "the interface is loaded")
	var g = main.game
	check(g != null, "main creates the game")
	g.world.ship_pos = g.world.fishing_ground()
	if not g.line.auto:
		g.line.toggle_auto()
	check(g.line.auto, "auto fishing is on")

	var usec_total := 0
	var usec_max := 0
	for i in STEPS:
		main._process(0.05)
		usec_total += main.frame_usec
		usec_max = maxi(usec_max, main.frame_usec)

	check(_has_text(main.ui.hud), "the HUD shows text")
	check(_has_text(main.ui.crew_panel), "the crew bar shows the men")

	var u: float = Data.U
	var sp: Vector2 = g.world.ship_pos
	var o: Vector3 = main.ship_root.transform.origin
	near(o.x, sp.x * u, 0.01, "ship x matches world.ship_pos")
	near(o.z, sp.y * u, 0.01, "ship z matches world.ship_pos")

	check(main.crew_view.model_count() == 6, "crew view has six models, got %d" % main.crew_view.model_count())
	# Nodes are not in the tree when a test runs in _initialize, so compare local transforms. The
	# crew view and the main node sit at the world origin, so local equals world.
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

	var mean_ms: float = float(usec_total) / STEPS / 1000.0
	print("TIMING _process mean %.2f ms, max %.2f ms over %d calls" % [mean_ms, float(usec_max) / 1000.0, STEPS])

	root.remove_child(main)
	main.free()


## True when most labels under n have text, so an interface that is never synced fails.
func _has_text(n: Node) -> bool:
	var full := 0
	var all := 0
	for l in n.find_children("*", "Label", true, false):
		all += 1
		full += int(l.text != "")
	return all > 5 and full * 2 > all
