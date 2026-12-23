extends Node3D
## Renders one still of the playable game. Args after "--": output png path, then shot name:
## harbour, sea, fishing, storm, below, night. The sim is run quickly to the state, the view is
## synced, the image is saved and the program quits.

const MAIN_SCENE := "res://main.tscn"
const FRAME_DT := 0.05

var _main = null


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "/tmp/main.png"
	var shot: String = args[1] if args.size() > 1 else "harbour"

	_main = load(MAIN_SCENE).instantiate()
	add_child(_main)
	_main.set_process(false)          # the demo steps the sim itself, so the state is deterministic
	if _main.ui != null:
		_main.ui.visible = false      # no interface in the renders
		_main.ui = null
	_setup(shot)

	for i in 12:
		await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	print("SAVED ", out_path, " err=", err, " shot=", shot)
	print("TIMING demo last _process %.2f ms" % (float(_main.frame_usec) / 1000.0))
	get_tree().quit()


func _steps(n: int) -> void:
	var total := 0
	for i in n:
		_main._process(FRAME_DT)
		total += _main.frame_usec
	if n > 0:
		print("TIMING %d _process calls, mean %.2f ms" % [n, float(total) / n / 1000.0])


func _set_hour(h: float) -> void:
	_main.game.world.time = (h - Data.START_HOUR) / 24.0 * Data.DAY_LEN


## Camera at a point in ship space (metres), looking at another, after the ship has moved.
func _ship_pose(cam_local: Vector3, target_local: Vector3) -> void:
	var xf: Transform3D = _main.ship_root.transform
	_main.rig.set_free_pose(xf * cam_local, xf * target_local)


func _setup(shot: String) -> void:
	var g = _main.game
	var w = g.world
	match shot:
		"harbour":
			_set_hour(10.0)
			w.ship_pos = w.berth
			w.heading = 0.0
			w.speed = 0.0
			w.throttle = 0.0
			_steps(60)
			_main.refresh(0.5)
			# About 30 m off the berth on the sea side, with the town behind the ship.
			var b: Vector3 = _main.ship_root.transform.origin
			_main.rig.set_free_pose(b + Vector3(0.0, 7.0, 30.0), b + Vector3(0.0, 1.5, -22.0))
		"sea":
			_set_hour(11.0)
			w.ship_pos = w.fishing_ground() + Vector2(-400.0, 0.0)
			w.heading = 0.6
			w.throttle = 0.9
			w.speed = 150.0
			_steps(120)
			_main.rig.set_preset("starboard")
		"fishing":
			_set_hour(10.0)
			w.ship_pos = w.fishing_ground()
			w.heading = 0.0
			if not g.line.auto:
				g.line.toggle_auto()
			var n := 0
			while n < 40000 and g.line.phase != Data.HAULING:
				_main._process(FRAME_DT)
				n += 1
			_steps(1)
			print("fishing: %d steps to the haul, phase %d" % [n, g.line.phase])
			_main.refresh(0.5)
			# Starboard quarter, looking at the hauler (x = -0.32 L, on the starboard side).
			_ship_pose(Vector3(-6.0, 4.0, 14.0), Vector3(-9.0, 0.5, 2.0))
		"storm":
			_set_hour(14.0)
			w.ship_pos = w.fishing_ground()
			w.heading = 0.4
			g.weather.set_kind("storm", false)
			g.weather.cloud = 1.0
			g.weather.rain = 1.0
			g.weather.storm = 1.0
			g.weather.wind = 1.0
			w.waves.strength = 1.0
			_steps(200)
			_main.refresh(0.5)
			# Bow quarter on the port side, low, with the sea coming over the rail.
			_ship_pose(Vector3(12.0, 7.0, -26.0), Vector3(2.0, 0.5, 0.0))
		"below":
			_set_hour(12.0)
			w.ship_pos = w.fishing_ground()
			w.heading = 0.0
			_steps(30)
			_main.rig.view_level = Data.BELOW
			_main.refresh(0.5)
			_ship_pose(Vector3(-3.0, 6.0, 11.0), Vector3(-3.0, -2.0, 0.0))
		"night":
			_set_hour(23.0)
			w.ship_pos = w.berth
			w.heading = 0.0
			w.speed = 0.0
			w.throttle = 0.0
			_steps(60)
			_main.refresh(0.5)
			var b: Vector3 = _main.ship_root.transform.origin
			_main.rig.set_free_pose(b + Vector3(0.0, 7.0, 30.0), b + Vector3(0.0, 1.5, -22.0))
		_:
			push_error("demo_main: unknown shot " + shot)
	_main.refresh(0.05)
