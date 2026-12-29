extends "res://tests/test_base.gd"
## The camera rig: pan in the camera's own directions, the 400 m limit, the pan travelling with the
## ship, F, the zoom toward the cursor, the keys in main (Q and E with a sailor on a ladder, plain A
## against Shift+A), a short right click still reaching the order menu, and the harbour's horizon.

const DT := 0.1
const SHIP_XF := Transform3D(Basis.IDENTITY, Vector3(100.0, 0.0, 50.0))


func _root() -> Node:
	return Engine.get_main_loop().root


func _rig() -> CameraRig:
	var rig := CameraRig.new()
	_root().add_child(rig)
	return rig


func _drop(n: Node) -> void:
	_root().remove_child(n)
	n.free()


func _settle(rig: CameraRig, xf: Transform3D, frames: int) -> void:
	for i in frames:
		rig.follow(xf, DT)


## The sea point (y = ground_y) under a screen position, from the rig's camera.
func _ground_at(rig: CameraRig, p: Vector2) -> Vector3:
	var o: Vector3 = rig.camera.project_ray_origin(p)
	var d: Vector3 = rig.camera.project_ray_normal(p)
	return o + d * ((rig.ground_y - o.y) / d.y)


## The camera's forward and right directions, flat on the sea.
func _ground_axes(rig: CameraRig) -> Array:
	var b: Basis = rig.camera.transform.basis
	var f: Vector3 = -b.z
	f.y = 0.0
	var r: Vector3 = b.x
	r.y = 0.0
	return [f.normalized(), r.normalized()]


func _wheel(rig: CameraRig, p: Vector2, up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	e.position = p
	rig.handle_input(e)


func _key(main, code: Key, shift: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.shift_pressed = shift
	main._input(e)


func test_pan_moves_focus_in_camera_directions() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 40)
	# Turn the camera first, so the test is not only about the default view.
	var m := InputEventMouseMotion.new()
	m.position = Vector2(300.0, 300.0)
	m.relative = Vector2(160.0, 0.0)
	var mid := InputEventMouseButton.new()
	mid.button_index = MOUSE_BUTTON_MIDDLE
	mid.pressed = true
	rig.handle_input(mid)
	rig.handle_input(m)
	mid.pressed = false
	rig.handle_input(mid)
	_settle(rig, SHIP_XF, 40)

	for axis in [Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0)]:
		_settle(rig, SHIP_XF, 40)
		var axes: Array = _ground_axes(rig)
		var f0: Vector3 = rig.focus_point()
		rig.pan_axis = axis
		_settle(rig, SHIP_XF, 30)
		rig.pan_axis = Vector2.ZERO
		_settle(rig, SHIP_XF, 60)
		var d: Vector3 = rig.focus_point() - f0
		d.y = 0.0
		check(d.length() > 3.0, "pan %s moves the focus (%.2f m)" % [axis, d.length()])
		var want: Vector3 = (axes[0] * axis.y + axes[1] * axis.x).normalized()
		var along: float = d.normalized().dot(want)
		check(along > 0.98, "pan %s follows the camera's own axes (dot %.3f)" % [axis, along])
	_drop(rig)


func test_pan_is_limited_to_400_metres() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 5)
	rig.pan_axis = Vector2(1.0, 0.0)
	_settle(rig, SHIP_XF, 3000)
	var off: Vector2 = rig.pan_offset()
	check(off.length() <= 400.0 + 1e-3, "the pan offset is at most 400 m (%.2f)" % off.length())
	check(off.length() > 399.0, "the pan reaches the 400 m limit (%.2f)" % off.length())
	var fp: Vector3 = rig.focus_point()
	var from_ship := Vector2(fp.x - SHIP_XF.origin.x, fp.z - SHIP_XF.origin.z).length()
	check(from_ship <= 400.5, "the focus is at most 400 m from the ship (%.2f)" % from_ship)
	_drop(rig)


func test_pan_travels_with_the_ship() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 5)
	rig.pan_axis = Vector2(0.0, 1.0)
	_settle(rig, SHIP_XF, 40)
	rig.pan_axis = Vector2.ZERO
	_settle(rig, SHIP_XF, 40)
	var off: Vector2 = rig.pan_offset()
	# The ship moves 60 m east and turns 0.5 rad: the offset stays the same in the ship's frame.
	var moved := Transform3D(Basis(Vector3.UP, -0.5), SHIP_XF.origin + Vector3(60.0, 0.0, 0.0))
	_settle(rig, moved, 80)
	var fp: Vector3 = rig.focus_point()
	var rel := Vector2(fp.x - moved.origin.x, fp.z - moved.origin.z)
	var fwd := Vector2(cos(0.5), sin(0.5))
	var stb := Vector2(-sin(0.5), cos(0.5))
	near(rel.dot(fwd), off.x, 0.05, "the pan offset stays ahead of the ship")
	near(rel.dot(stb), off.y, 0.05, "the pan offset stays to starboard of the ship")
	_drop(rig)


func test_home_returns_to_the_ship() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 5)
	rig.pan_axis = Vector2(0.0, 1.0)
	_settle(rig, SHIP_XF, 30)
	rig.pan_axis = Vector2.ZERO
	_settle(rig, SHIP_XF, 30)
	check(rig.pan_offset().length() > 5.0, "the view was panned away before F")
	rig.focus_ship()
	_settle(rig, SHIP_XF, 200)
	var want: Vector3 = SHIP_XF.origin + Vector3(0.0, float(Data.LEVEL_Y[rig.view_level]) + 1.2, 0.0)
	var got: Vector3 = rig.focus_point()
	check(got.distance_to(want) < 0.1, "F returns within 0.1 m of the ship focus (%.3f m)" % got.distance_to(want))
	check(rig.pan_offset().length() < 0.01, "the pan offset is zero after F")
	_drop(rig)


func test_zoom_keeps_the_point_under_the_cursor() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 30)
	var size: Vector2 = _root().get_viewport().get_visible_rect().size
	var cursor: Vector2 = size * 0.5 + Vector2(150.0, -90.0)
	var before: Vector3 = _ground_at(rig, cursor)
	for i in 3:
		_wheel(rig, cursor, true)
	_settle(rig, SHIP_XF, 30)
	var after: Vector3 = _ground_at(rig, cursor)
	check(before.distance_to(after) <= 0.5, "zoom in keeps the ground point (%.3f m off)" % before.distance_to(after))
	for i in 6:
		_wheel(rig, cursor, false)
	_settle(rig, SHIP_XF, 30)
	after = _ground_at(rig, cursor)
	check(before.distance_to(after) <= 0.5, "zoom out keeps the ground point (%.3f m off)" % before.distance_to(after))
	_drop(rig)


func test_zoom_range_is_5_to_400_metres() -> void:
	var rig := _rig()
	_settle(rig, SHIP_XF, 5)
	var c: Vector2 = _root().get_viewport().get_visible_rect().size * 0.5
	for i in 120:
		_wheel(rig, c, false)
	check(absf(rig.distance() - 400.0) < 1e-3, "the zoom stops at 400 m (%.2f)" % rig.distance())
	for i in 200:
		_wheel(rig, c, true)
	check(absf(rig.distance() - 5.0) < 1e-3, "the zoom stops at 5 m (%.2f)" % rig.distance())
	_drop(rig)


func test_horizon_sinks_the_harbour() -> void:
	var h := HarbourView.new()
	_root().add_child(h)
	h.set_horizon(300.0)
	near(h.position.y, 0.0, 1e-6, "no drop within 400 m")
	check(h.visible, "the harbour is shown within 1900 m")
	h.set_horizon(900.0)
	near(h.position.y, -(500.0 * 500.0) / (2.0 * 9800.0), 1e-4, "the drop at 900 m")
	h.set_horizon(1950.0)
	check(not h.visible, "the harbour is hidden beyond 1900 m")
	_drop(h)


func test_q_and_e_change_level_while_a_sailor_climbs() -> void:
	var main = load("res://main.tscn").instantiate()
	_root().add_child(main)
	var g = main.game
	var s = g.sailors[0]
	s.ladder = {"link": null, "to": 0, "t": 0.0, "from": s.pos, "dest": s.pos, "flipped": false}
	var start: int = main.rig.view_level
	_key(main, KEY_Q, false)
	check(main.rig.view_level == mini(start + 1, Data.WHEELHOUSE), "Q goes up a level while a sailor is on a ladder")
	var mid: int = main.rig.view_level
	_key(main, KEY_E, false)
	check(main.rig.view_level == mid - 1, "E goes down a level while a sailor is on a ladder")
	_key(main, KEY_E, false)
	check(main.rig.view_level == maxi(mid - 2, Data.BELOW), "E goes down again")
	_key(main, KEY_Q, false)
	check(main.rig.view_level == maxi(mid - 1, Data.BELOW), "Q goes back up")
	_drop(main)


func test_plain_a_is_the_camera_and_shift_a_drops_the_anchor() -> void:
	var main = load("res://main.tscn").instantiate()
	_root().add_child(main)
	var g = main.game
	var before: bool = g.anchor_deployed
	_key(main, KEY_A, false)
	check(g.anchor_deployed == before, "plain A does not drop the anchor")
	_key(main, KEY_A, true)
	check(g.anchor_deployed != before, "Shift+A drops the anchor")
	_drop(main)


func test_short_right_click_reaches_the_order_menu() -> void:
	var main = load("res://main.tscn").instantiate()
	_root().add_child(main)
	main.refresh(0.05)
	var g = main.game
	var deck = null
	var x := 0.0
	while x < float(g.ship.length) and deck == null:
		var y := 0.0
		while y < float(g.ship.beam) and deck == null:
			var p := Vector2(x, y)
			if g.ship.on_deck(p):
				deck = p
			y += 0.5
		x += 0.5
	check(deck != null, "the ship has a deck point to click")
	if deck == null:
		_drop(main)
		return
	var u: float = Data.U
	var world: Vector3 = main.ship_root.transform * Vector3(deck.x * u, float(Data.LEVEL_Y[main.rig.view_level]), deck.y * u)
	var at: Vector2 = main.rig.camera.unproject_position(world)
	var ui = main.ui
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = at
	main._input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.pressed = false
	release.position = at
	main._input(release)
	check(ui.panel_open(), "a short right click opens the order menu")
	ui.close_menu()

	# A drag longer than 6 px is a camera turn, not an order.
	press.pressed = true
	main._input(press)
	var mm := InputEventMouseMotion.new()
	mm.position = at + Vector2(0.0, 20.0)
	mm.relative = Vector2(0.0, 20.0)
	main._input(mm)
	release.position = at + Vector2(0.0, 20.0)
	main._input(release)
	check(not ui.panel_open(), "a right drag does not open the order menu")
	_drop(main)


func test_focus_keeps_up_with_a_fast_ship() -> void:
	## Speed x12 moves her about 10 m a frame, and docking can shift her at once. She must stay in the middle.
	var rig := _rig()
	_settle(rig, SHIP_XF, 30)
	var rest: Vector3 = rig.focus_point() - SHIP_XF.origin
	var xf := SHIP_XF
	for i in 20:
		xf.origin.x += 10.0
		rig.follow(xf, DT)
	near(rig.focus_point().distance_to(xf.origin + rest), 0.0, 0.05, "the camera keeps up at 10 m a frame")
	xf.origin.z += 500.0
	rig.follow(xf, DT)
	near(rig.focus_point().distance_to(xf.origin + rest), 0.0, 0.05, "the camera goes with a jump of 500 m")
	_drop(rig)
