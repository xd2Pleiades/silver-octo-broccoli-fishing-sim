extends Node3D
## Demo for GameUI. Args after "--": output png path, then view: hud, start (no order yet: hint and
## strip show), menu, chart, auction, crew, help (the F1 sheet on its Controls tab) or fight, then
## optionally "bright" for a light sea behind the HUD. Shows the view over a
## plain sea-coloured background with no crew view, so no bubbles. Prints the share of the screen
## the HUD covers with no panel open, and any HUD plates that overlap.

class StubRig extends RefCounted:
	var view_level: int = 0


class StubMain extends Node3D:
	var game = null
	var orders = null
	var rig = null
	var crew_view = null
	var cutaway: bool = false

	func new_game() -> void:
		pass

	func set_view_level(level: int) -> void:
		rig.view_level = level

	func toggle_cutaway() -> void:
		cutaway = not cutaway

	func focus_ship() -> void:
		pass


var ui: GameUI
var _view: String = "hud"
var _out: String = "/tmp/ui_demo.png"
var _frames: int = 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else _out
	_view = args[1] if args.size() > 1 else _view
	var bright: bool = args.size() > 2 and args[2] == "bright"
	var bg := CanvasLayer.new()
	bg.layer = -1
	add_child(bg)
	var sea := ColorRect.new()
	sea.color = Color(0.74, 0.82, 0.84) if bright else Color(0.20, 0.33, 0.39)
	sea.set_anchors_preset(Control.PRESET_FULL_RECT)
	sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(sea)

	var main := StubMain.new()
	add_child(main)
	main.game = _make_game()
	main.rig = StubRig.new()
	ui = GameUI.new()
	add_child(ui)
	ui.setup(main)
	_prepare_view(main.game)


func _make_game():
	var g = load("res://sim/game.gd").new()
	var w = g.world
	w.auto_weather = false
	w.time = 1.6 * Data.DAY_LEN
	w.ship_pos = Vector2(4200.0, 2600.0)
	w.believed_pos = w.ship_pos
	w.heading = 0.6
	w.believed_heading = 0.6
	w.speed = 190.0
	w.believed_speed = 190.0
	w.sea_state = 0.52
	g.weather.set_kind("rain", false)
	g.weather.wind = 0.62
	g.weather.wind_dir = 2.2
	g.fuel = 430.0
	g.ice = 58.0
	g.cash = 25000
	g.line.auto = true
	g.line.phase = Data.SOAKING
	g.line.soak_time = 1800.0
	g.line.trip_days = 3
	g.line.trip_start = w.time - 1.4 * Data.DAY_LEN
	g.line.trip_end = w.time + 1.6 * Data.DAY_LEN
	for i in range(14):
		g.line.pts.append({"pos": Vector2(4000.0 + 20.0 * i, 2500.0)})
	for spec in [["albacore", 2400.0, 0.82], ["yellowfin", 3800.0, 0.64], ["swordfish", 6500.0, 0.47]]:
		var c = load("res://sim/catch.gd").new(spec[0], spec[1], spec[2])
		c.bled = true
		c.gutted = true
		g.hold.append(c)
	g.sailors[0].selected = true
	g.crew.say("Captain: Right, we fish. Three days out, then we come home. Crew, get to it.")
	g.crew.say("Takeda: Line's going out. Hooks are on the stern roller.")
	g.crew.say("Sato: Saury in the boxes, forty of them. Bait's fine.")
	g.crew.say("Mori: Fish on the port side! Albacore, a good one.")
	var h = load("res://sim/hotspot.gd").new(2600.0, 700.0, "albacore", 0.9)
	h.detected_by = g.sailors[0]
	w.hotspots.append(h)
	return g


func _prepare_view(g) -> void:
	match _view:
		"menu":
			ui.show_menu(Vector2(520.0, 250.0), _sample_menu())
		"chart":
			g.world.ship_pos = Vector2(1050.0, -360.0)
			g.world.believed_pos = g.world.ship_pos
			ui.open_chart()
			ui.chart.click(ui.chart.local_of(Vector2(1300.0, -200.0)), MOUSE_BUTTON_LEFT)
			ui.chart.click(ui.chart.local_of(Vector2(2300.0, 600.0)), MOUSE_BUTTON_LEFT)
			ui.chart.click(ui.chart.local_of(Vector2(3600.0, 200.0)), MOUSE_BUTTON_LEFT)
		"auction":
			var w = g.world
			w.ship_pos = w.berth
			w.speed = 0.0
			w.believed_speed = 0.0
			w.believed_pos = w.ship_pos
			var ok: bool = g._open_auction()
			if not ok:
				push_error("demo: auction did not open")
		"start":
			# Before any order: no line out, no trip, no course, no anchor. The hint and strip show.
			g.line.auto = false
			g.line.phase = Data.IDLE
			g.line.pts.clear()
			g.line.trip_end = null
		"crew":
			ui.open_sheet(1)
		"help":
			ui.open_sheet(2)
		"fight":
			var Fight = load("res://sim/fight.gd")
			g.line.fight = Fight.new({"name": "albacore", "pos": Vector2.ZERO})
			ui.sync(0.016)
		_:
			pass


func _sample_menu() -> Dictionary:
	return {
		"title": "Takeda, deckhand",
		"options": [
			{"label": "Haul the line", "enabled": true, "reason": "", "call": Callable(self, "_noop")},
			{"label": "Dress fish", "enabled": true, "reason": "", "call": Callable(self, "_noop")},
			{"label": "Helm watch", "enabled": false,
				"reason": "Only the captain or the veteran can take the helm.", "call": Callable()},
			{"label": "Rest", "enabled": true, "reason": "", "call": Callable(self, "_noop")},
		],
	}


func _noop() -> void:
	pass


func _process(delta: float) -> void:
	_frames += 1
	ui.sync(delta)
	if _frames == 8:
		var screen: Vector2 = get_viewport().get_visible_rect().size
		print("HUD coverage %.1f%% of %dx%d with no panel open" % [100.0 * ui.coverage_share(screen), screen.x, screen.y])
		print("overlapping HUD plates: ", ui.overlapping_plates())
		print("plates closer than 12 px: ", ui.gap_violations(12.0))
		for pl in ui.plates():
			print("  plate %s at %s size %s" % [pl.name, (pl as Control).get_global_rect().position, (pl as Control).size])
		DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out)
		get_tree().quit()
