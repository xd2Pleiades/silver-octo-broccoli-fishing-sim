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
		"line_set", "line_haul", "hooked", "wash", "fish", "carry", "rescue", "bunk":
			_close_up(shot)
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


## Close-ups: the line, the wash, the hooked fish, the fish on deck, the carried fish, the rescue and
## a sleeper in a bunk. Each frames its own subject.
func _close_up(shot: String) -> void:
	var g = _main.game
	var w = g.world
	var ship = g.ship
	var u: float = Data.U
	match shot:
		"line_set":
			_fishing_ground()
			_run_until_phase(Data.SETTING)
			_steps(400)
			_main.refresh(0.5)
			_ship_pose(Vector3(-16.0, 6.0, -16.0), Vector3(-12.0, -0.5, -3.0))
		"line_haul", "hooked":
			_fishing_ground()
			_run_until_phase(Data.HAULING)
			var head: Dictionary = _place_hooked_fish()
			_main.refresh(0.5)
			var hc: Vector2 = ship.hauler.get_center()
			var drum := Vector3(hc.x * u, 1.0, hc.y * u)
			var fl: Vector2 = w.deck_of(head["pos"])
			var float_l := Vector3(fl.x * u, -1.0, fl.y * u)
			if shot == "line_haul":
				var mid: Vector3 = (drum + float_l) * 0.5
				_ship_pose(mid + Vector3(-4.0, 4.5, 6.0), mid + Vector3(0.0, -0.5, 0.0))
			else:
				_ship_pose(float_l + Vector3(-1.6, 1.3, 3.2), float_l + Vector3(0.0, -0.4, 0.8))
		"wash":
			_storm_setup()
			var n := 0
			while n < 6000 and not _has_side(ship.washes, "stbd"):
				_main._process(FRAME_DT)
				n += 1
			for k in 16:
				_main._process(FRAME_DT)       # about 0.8 s after the sea comes aboard
			var wv = null
			for x in ship.washes:
				if x.side == "stbd":
					wv = x
			if wv == null:
				wv = ship.washes[0]
			var rc: Vector2 = wv.rect(ship).get_center()
			var tgt := Vector3(rc.x * u, 0.1, rc.y * u)
			var dir: Vector2 = wv.dir
			print("wash: %d steps to start, %d washes, age %.2f, strength %.2f, centre %s" % [n, ship.washes.size(), wv.age, wv.strength(), rc])
			_set_hour(12.0)          # the wait for a wave can run into the night
			_main.refresh(0.05)
			_ship_pose(tgt + Vector3(-dir.x, 0.0, -dir.y) * 5.0 + Vector3(0.0, 3.2, 0.0), tgt)
		"fish":
			_fishing_ground()
			var tc: Vector2 = ship.table.get_center()
			g.items.append(FishItem.new(tc + Vector2(-70.0, 55.0), Catch.new("albacore", 3000.0, 0.8)))
			g.items.append(FishItem.new(tc + Vector2(-35.0, 85.0), Catch.new("yellowfin", 2500.0, 0.6)))
			var c2: Catch = Catch.new("blue shark", 2000.0, 0.5)
			c2.bled = true
			g.table.raw.append(c2)
			g.table.raw.append(Catch.new("bigeye", 4000.0, 0.9))
			g.patches.append(Patch.new(tc + Vector2(-40.0, 30.0), "blood", 28.0))
			g.patches.append(Patch.new(tc + Vector2(60.0, -30.0), "blood", 22.0))
			for k in 5:
				g.splats.append([tc + Vector2(-30.0 + 15.0 * k, -40.0 + 8.0 * k), Vector2.ZERO, 0.0, 20.0, 3.0])
			_main.refresh(0.5)
			var mid2: Vector2 = (tc + Vector2(-50.0, 60.0)) * 0.5 + tc * 0.5
			var m3 := Vector3(mid2.x * u, 0.1, mid2.y * u)
			_ship_pose(m3 + Vector3(1.2, 3.2, 3.6), m3 + Vector3(-0.2, 0.0, 0.0))
		"carry":
			_fishing_ground()
			var s1 = g.sailors[1]
			s1.carry = [Catch.new("swordfish", 5000.0, 0.7)]
			s1.mode = Data.ABOARD
			s1.level = Data.MAIN
			s1.pos = Vector2(-90.0, 40.0)
			s1.facing = 0.0
			s1.working = false
			s1.task = "idle"
			_main.refresh(0.5)
			var sl := Vector3(s1.pos.x * u, 0.0, s1.pos.y * u)
			_ship_pose(sl + Vector3(-0.6, 1.2, 3.6), sl + Vector3(0.0, 1.0, 0.0))
		"rescue":
			_fishing_ground()
			var thrower = g.sailors[0]
			var swimmer = g.sailors[2]
			thrower.mode = Data.ABOARD
			thrower.level = Data.MAIN
			thrower.pos = Vector2(60.0, float(ship.beam) * 0.5 - 40.0)
			thrower.task = "rescue"
			thrower.line_state = "throw"
			thrower.working = false
			swimmer.mode = Data.SWIMMING
			swimmer.wpos = w.world_of(Vector2(60.0, float(ship.beam) * 0.5 + 300.0))
			swimmer.wvel = Vector2.ZERO
			swimmer.lifeline = thrower
			_main.refresh(0.5)
			var tgt: Vector3 = _main.crew_view.model_of(swimmer).global_transform.origin + Vector3(0.0, 0.2, 0.0)
			_main.rig.set_free_pose(tgt + Vector3(-1.6, 1.6, 2.8), tgt)
		"bunk":
			_set_hour(12.0)
			w.ship_pos = w.fishing_ground()
			w.heading = 0.0
			var s4 = g.sailors[4]
			s4.mode = Data.ABOARD
			s4.level = Data.BELOW
			s4.sleeping_in_bunk = true
			s4.pos = ship.bunk_centres[0]
			_main.rig.view_level = Data.BELOW
			_main.refresh(0.5)
			var bp := Vector3(s4.pos.x * u, float(Data.LEVEL_Y[Data.BELOW]), s4.pos.y * u)
			_ship_pose(bp + Vector3(2.6, 3.2, 2.6), bp + Vector3(0.0, -0.2, 0.0))


## Puts a bigeye on the first line point, off the starboard side in the sea, and sets it fighting.
func _place_hooked_fish() -> Dictionary:
	var g = _main.game
	var ship = g.ship
	var head: Dictionary = g.line.pts[0]
	head["pos"] = g.world.world_of(Vector2(-0.32 * float(ship.length), float(ship.beam) * 0.5 + 150.0))
	head["z"] = 0.0
	head["fish"] = true
	head["name"] = "bigeye"
	g.line.fight = load("res://sim/fight.gd").new(head)
	return head


func _has_side(washes: Array, side: String) -> bool:
	for x in washes:
		if x.side == side:
			return true
	return false


func _fishing_ground() -> void:
	var g = _main.game
	_set_hour(10.0)
	g.world.ship_pos = g.world.fishing_ground()
	g.world.heading = 0.0
	if not g.line.auto:
		g.line.toggle_auto()


## Steps the sim until the line is in the given phase (capped).
func _run_until_phase(ph: int) -> void:
	var g = _main.game
	var n := 0
	while n < 40000 and g.line.phase != ph:
		_main._process(FRAME_DT)
		n += 1
	print("phase %d reached after %d steps: %s" % [ph, n, g.line.phase == ph])


func _storm_setup() -> void:
	var g = _main.game
	_set_hour(12.0)
	g.world.ship_pos = g.world.fishing_ground()
	g.world.heading = 0.4
	g.weather.set_kind("storm", false)
	g.weather.cloud = 1.0
	g.weather.rain = 1.0
	g.weather.storm = 1.0
	g.weather.wind = 1.0
	g.world.waves.strength = 1.0
	_steps(200)

