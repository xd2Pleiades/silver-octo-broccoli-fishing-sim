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
	await skip(45)
	main.rig.set_preset("overview")
	await shot("3_setting")
	for i in 40:
		await skip(5, false)
		if not main.game.items.is_empty() or not main.game.table.raw.is_empty():
			break
	await frames(3)
	main.rig.set_preset("starboard")
	await shot("4_hauling")
	for i in 160:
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
