extends Node
## Plays the real game scene with real input events and saves pictures on the way.
## Args: output folder, script name ("trip" or "sea").
var main
var out := ""

func _ready() -> void:
	seed(3)
	out = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await frames(6)
	await call("play_" + OS.get_cmdline_user_args()[1])
	get_tree().quit()

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await frames(2)

func click(pos: Vector2, button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)

func skip(seconds: float, draw := true) -> void:      ## simulate without drawing
	for i in int(seconds * 20.0):
		main.game.update(0.05, {})
		main.orders.update(0.05)
	if draw:
		await frames(3)

func shot(name: String) -> void:
	await frames(3)
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	var g = main.game
	print("SHOT ", name, " t=", roundi(g.world.time), " stage=", g.line.stage, " phase=", g.line.phase, " landed=", g.line.landed, " hold=", g.hold.size(), " tasks=", g.sailors.map(func(s): return s.task), " fps=", Engine.get_frames_per_second())

func play_trip() -> void:
	await shot("1_start")
	await key(KEY_L)
	await skip(25)
	await shot("2_under_way")
	for i in 160:
		await skip(5, false)
		if main.game.line.stage == "set" and main.game.line.pts.size() > 8:
			break
	await frames(3)
	main.rig.set_preset("overview")
	await shot("3_setting")
	for i in 40:
		await skip(5, false)
		if not main.game.items.is_empty() or not main.game.table.raw.is_empty():
			break
	await frames(3)
	main.rig.set_preset("starboard")
	await shot("4_hauling")
	for i in 500:
		await skip(5, false)
		if main.game.auction_active:
			break
	await shot("5_auction")
	await key(KEY_A)
	await shot("6_sold")

func play_sea() -> void:
	await click(Vector2(200, 700), MOUSE_BUTTON_LEFT)
	print("selected ", main.orders.selected.name if main.orders.selected else null)
	await click(Vector2(640, 420), MOUSE_BUTTON_RIGHT)
	await shot("a_menu")
	await key(KEY_ESCAPE)
	await key(KEY_C)
	await shot("b_chart")
	await key(KEY_C)
	await key(KEY_E)
	await frames(20)
	await shot("c_level_e")
	await key(KEY_Q)
	await key(KEY_Q)
	await frames(20)
	await shot("d_level_q")
	await key(KEY_E)
	main.rig.set_preset("starboard")
	main.game.world.ship_pos = main.game.world.fishing_ground()
	main.game.world.sea_state = 0.9
	main.game.world.auto_weather = false
	main.game.weather.set_kind("storm")
	await skip(30)
	await shot("e_storm")

## Holds or releases a key with real key events (the camera reads them through Input).
func press(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await frames(1)

func wheel(pos: Vector2, up: bool, n: int) -> void:
	for i in n:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = true
		Input.parse_input_event(e)
	await frames(1)

## A left double click: selects the sailor and centres the camera on him.
func double_click(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.double_click = down
		Input.parse_input_event(e)
		await frames(1)

## Camera 25 m on the harbour side of the ship and 6 m above the sea, looking back at the harbour.
## The ship is behind the camera, so only sea, sky and (when near) the coast are in the picture.
func look_back() -> void:
	var ship_m: Vector2 = main.game.world.ship_pos * Data.U
	var h: float = float(main.game.world.heading)
	var bow := Vector2(cos(h), sin(h))
	var cam_xz: Vector2 = ship_m - bow * 25.0
	var target := Vector3(HarbourView.BERTH.x, 4.0, HarbourView.BERTH.z)
	main.rig.set_free_pose(Vector3(cam_xz.x, 6.0, cam_xz.y), target)

## Waits until the camera has nearly stopped panning or moving (at most 15 frames).
func settle_camera() -> void:
	var rig = main.rig
	var last: Vector3 = rig.focus_point()
	for i in 15:
		await frames(1)
		var f: Vector3 = rig.focus_point()
		if rig.pan_offset().length() < 0.5 and f.distance_to(last) < 0.05:
			break
		last = f

func play_camera() -> void:
	var g = main.game
	var rig = main.rig
	# 1. Pan with the keys: D (camera right) for a moment. The focus leaves the ship.
	await frames(4)
	await hold_key(KEY_D, 0.8)
	await settle_camera()
	print("PAN offset ", rig.pan_offset(), " focus ", rig.focus_point(), " ship ", main.ship_root.transform.origin)
	await shot("cam_panned")
	# 2. F back to the ship, then zoom out at the screen centre: the ship small, wide sea.
	await key(KEY_F)
	await settle_camera()
	var centre: Vector2 = get_viewport().get_visible_rect().size * 0.5
	await wheel(centre, false, 22)
	await settle_camera()
	print("ZOOM distance ", rig.distance(), " pan ", rig.pan_offset())
	await shot("cam_zoomed_out")
	# 3. F back to the ship, then a double click on a sailor on the main deck.
	await key(KEY_F)
	await settle_camera()
	var pick = null
	for s in g.sailors:
		if s.mode == Data.ABOARD and s.level == Data.MAIN and s.ladder == null:
			pick = s
			break
	if pick != null:
		var m = main.crew_view.model_of(pick)
		var at: Vector2 = rig.camera.unproject_position(m.global_position + Vector3(0.0, 0.9, 0.0))
		await double_click(at)
		await settle_camera()
		print("FOLLOW ", pick.name, " focus ", rig.focus_point(), " sailor ", m.global_position)
	await shot("cam_sailor")
	rig.set_preset("stern")
	await frames(2)
	# 4. At sea, 100000 sim units (2000 m) from the harbour, clear. Looking back: no land.
	g.world.auto_weather = false
	g.weather.set_kind("clear")
	g.world.heading = PI * 0.5
	g.world.ship_pos = Vector2(700.0, -500.0 + 100000.0)
	await frames(3)
	look_back()
	await frames(4)
	print("AT SEA harbour distance ", main._harbour_distance(), " visible ", main.harbour.visible)
	await shot("cam_at_sea")
	# 5. About 900 m out, looking back: the hills low on the horizon, partly sunk.
	g.world.ship_pos = Vector2(700.0, -500.0 + 45000.0)
	await frames(3)
	look_back()
	await frames(4)
	print("LEAVING harbour distance ", main._harbour_distance(), " harbour y ", main.harbour.position.y)
	await shot("cam_leaving")
	rig.clear_free_pose()

func hold_key(code: Key, seconds: float) -> void:
	await press(code, true)
	await get_tree().create_timer(seconds).timeout
	await press(code, false)
