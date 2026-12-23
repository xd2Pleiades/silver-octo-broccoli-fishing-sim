extends Node3D
## The playable 3D game. Owns the simulation (Game), the orders (Orders, when it exists), the views
## and the interface (GameUI, when it exists). Steps the sim, places the ship from the sea and the
## wave field, and routes input: the open panel first, then the camera and clicks here, then
## orders.key. Views read the simulation and never change it.

const ORDERS_SCRIPT := "res://sim/orders.gd"
const UI_SCRIPT := "res://ui/game_ui.gd"
const MAX_DT := 0.05                 # the largest simulation step, seconds
const HULL_HEIGHT := 1.5             # hull origin above the average water, metres
const SMOOTH_T := 0.3                # ship heave, pitch and roll smoothing, seconds
const PITCH_MAX := 8.0 * PI / 180.0
const ROLL_MAX := 14.0 * PI / 180.0
const PICK_RADIUS := 0.9             # metres from a sailor's body to count as a click on him
const KEY_NAMES := {KEY_SPACE: "space", KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up",
		KEY_DOWN: "down", KEY_COMMA: "comma", KEY_PERIOD: "period"}
const HELD := {"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN,
		"space": KEY_SPACE, "x": KEY_X, "z": KEY_Z, "q": KEY_Q, "e": KEY_E,
		"comma": KEY_COMMA, "period": KEY_PERIOD}

var game: Game
var orders = null                    # Orders, loaded at run time; null until sim/orders.gd exists
var ui = null                        # GameUI, loaded at run time; null until ui/game_ui.gd exists
var sky: SkyWeather
var sea: SeaView
var harbour: HarbourView
var ship_root: Node3D
var ship_model: ShipModel
var rig: CameraRig
var crew_view: CrewView
var line_view: LineView
var deck_view: DeckView
var frame_usec := 0                  # wall time of the last _process call, microseconds

var _elapsed := 0.0
var _smooth_avg := 0.0
var _smooth_pitch := 0.0
var _smooth_roll := 0.0
var _ship_ready := false
var _water_y := 0.0


func _ready() -> void:
	game = Game.new()
	if ResourceLoader.exists(ORDERS_SCRIPT):
		orders = load(ORDERS_SCRIPT).new(game)
	_make_views()
	if ResourceLoader.exists(UI_SCRIPT):
		ui = load(UI_SCRIPT).new()
		add_child(ui)
		ui.setup(self)
	rig.set_preset("stern")


## Starts over with a new crew after the season has ended.
func new_game() -> void:
	get_tree().reload_current_scene()


func _make_views() -> void:
	sky = SkyWeather.new()
	add_child(sky)
	sea = SeaView.new()
	add_child(sea)
	harbour = HarbourView.new()
	add_child(harbour)
	harbour.build()
	# HarbourView adds a flat 8 km water plane at y = 0, the same height as the sea. It would
	# z-fight with the wave mesh and show through the hull, so the SeaView alone is the water.
	for c in harbour.get_children():
		if c is MeshInstance3D and c.mesh is PlaneMesh:
			c.visible = false
	ship_root = Node3D.new()
	add_child(ship_root)
	ship_model = ShipModel.new()
	ship_root.add_child(ship_model)
	ship_model.build()
	rig = CameraRig.new()
	add_child(rig)
	rig.ship_model = ship_model
	rig.sea = sea
	crew_view = CrewView.new()
	add_child(crew_view)
	crew_view.setup(game)
	line_view = LineView.new()
	add_child(line_view)
	line_view.setup(game)
	deck_view = DeckView.new()
	add_child(deck_view)
	deck_view.ship_model = ship_model
	deck_view.setup(game)


func _process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	var dt: float = minf(delta, MAX_DT)
	var keys: Dictionary = _held_keys()
	var steps: int = 1
	if orders != null and not game.auction_active:
		steps = maxi(1, int(orders.timescale))
	for i in steps:
		game.update(dt, keys)
		if orders != null:
			orders.update(dt)
	_elapsed += delta
	refresh(delta)
	if ui != null:
		ui.sync(delta)
	frame_usec = Time.get_ticks_usec() - t0


## Places the ship and syncs every view with the simulation's current state, without stepping it.
func refresh(delta: float) -> void:
	var w = game.world
	var day: float = float(w.daylight())
	var sea_c: Vector2 = w.ship_pos * Data.U
	# The sea first: the ship's heave and pitch are sampled from it.
	sea.sync(Vector3(sea_c.x, 0.0, sea_c.y), float(w.waves.time), float(w.waves.strength),
			float(w.waves.base_angle), float(game.weather.wind), day)
	_update_ship(delta)
	var xf: Transform3D = ship_root.transform
	sea.set_ship(xf, float(game.ship.length) * Data.U, float(game.ship.beam) * Data.U, true)
	sea.set_ship_speed(float(w.speed) / maxf(float(w.max_speed), 1.0))
	rig.follow(xf, delta)
	sky.sync(delta, float(w.hour()), day, game.weather, rig.camera.transform.origin)
	sea.set_light(sky.sun_dir, sky.sun_color, sky.sky_color, sky.horizon_color, sky.sun_energy)
	crew_view.view_level = rig.view_level
	deck_view.view_level = rig.view_level
	crew_view.sync(delta, xf, sea)
	line_view.sync(delta, xf, sea)
	deck_view.sync(delta, xf, sea)
	harbour.set_night(1.0 - day)
	harbour.lighthouse_blink(_elapsed)


## Ship transform: position from the sim, height and pitch from the sea at bow, stern, port and
## starboard, roll from the sim's deck slope and list. Smoothed; roll and pitch are limited.
func _update_ship(delta: float) -> void:
	var w = game.world
	var ship = game.ship
	var h: float = float(w.heading)
	var fwd := Vector2.RIGHT.rotated(h)
	var stb := Vector2(0.0, 1.0).rotated(h)
	var c: Vector2 = w.ship_pos
	var bl: float = float(ship.length) * 0.45
	var bw: float = float(ship.beam) * 0.45
	var hb: float = sea.height_at(_metres(c + fwd * bl))
	var hs: float = sea.height_at(_metres(c - fwd * bl))
	var hp: float = sea.height_at(_metres(c - stb * bw))
	var hst: float = sea.height_at(_metres(c + stb * bw))
	var avg: float = (hb + hs + hp + hst) * 0.25
	var pitch: float = atan2(hb - hs, 2.0 * bl * Data.U)
	var roll_slope: float = float(w.deck_slope().y)
	var roll: float = atan(roll_slope) + float(ship.list_trim)
	pitch = clampf(pitch, -PITCH_MAX, PITCH_MAX)
	roll = clampf(roll, -ROLL_MAX, ROLL_MAX)
	if not _ship_ready:
		_smooth_avg = avg
		_smooth_pitch = pitch
		_smooth_roll = roll
		_ship_ready = true
	else:
		var k: float = 1.0 - exp(-delta / SMOOTH_T)
		_smooth_avg = lerpf(_smooth_avg, avg, k)
		_smooth_pitch = lerpf(_smooth_pitch, pitch, k)
		_smooth_roll = lerpf(_smooth_roll, roll, k)
	_water_y = _smooth_avg
	var bas: Basis = Basis(Vector3.UP, -h) * Basis(Vector3(0.0, 0.0, 1.0), _smooth_pitch) * Basis(Vector3(1.0, 0.0, 0.0), _smooth_roll)
	var origin := Vector3(c.x * Data.U, _smooth_avg + HULL_HEIGHT, c.y * Data.U)
	ship_root.transform = Transform3D(bas, origin)


func _metres(p: Vector2) -> Vector2:
	return p * Data.U


func _held_keys() -> Dictionary:
	var keys: Dictionary = {}
	if ui != null and ui.has_method("panel_open") and ui.panel_open():
		return keys
	for key_name in HELD:
		keys[key_name] = Input.is_key_pressed(HELD[key_name])
	return keys


func _input(event: InputEvent) -> void:
	if ui != null and ui.has_method("handle_input") and ui.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if rig.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_click_select(mb.position)
			get_viewport().set_input_as_handled()
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_click_order(mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		crew_view.set_hover(pick_sailor(mm.position))
	elif event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and _key_command(ke):
			get_viewport().set_input_as_handled()


## The sailor whose body is closest to the ray through screen_pos, or null.
func pick_sailor(screen_pos: Vector2):
	var cam: Camera3D = rig.camera
	var o: Vector3 = cam.project_ray_origin(screen_pos)
	var d: Vector3 = cam.project_ray_normal(screen_pos)
	var best = null
	var best_d := PICK_RADIUS
	for s in game.sailors:
		if s.mode == Data.SHORE or s.mode == Data.RESCUE_BOAT:
			continue
		var m: SailorModel = crew_view.model_of(s)
		if m == null or not m.visible:
			continue
		var pts: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
				m.global_position, crew_view.head_position(s), o, o + d * 500.0)
		var dd: float = pts[0].distance_to(pts[1])
		if dd < best_d:
			best_d = dd
			best = s
	return best


func _click_select(screen_pos: Vector2) -> void:
	var s = pick_sailor(screen_pos)
	if s != null and orders != null:
		orders.select(s)


## Right click without a drag: on the deck of the current level, a menu (or a plain move without
## a UI); on open water, a steering order to that point.
func _click_order(screen_pos: Vector2) -> void:
	var cam: Camera3D = rig.camera
	var o: Vector3 = cam.project_ray_origin(screen_pos)
	var d: Vector3 = cam.project_ray_normal(screen_pos)
	var deck_p = _deck_hit(o, d)
	if deck_p != null:
		if orders == null:
			return
		var level: int = rig.view_level
		if ui != null and ui.has_method("show_menu"):
			var target = pick_sailor(screen_pos)
			ui.show_menu(screen_pos, orders.deck_menu(deck_p, level, target))
		else:
			orders.move_order(deck_p, level)
		return
	var sea_p = _sea_hit(o, d)
	if sea_p != null and orders != null:
		orders.sea_order(sea_p)


## Where the ray meets the deck plane of the current view level inside the hull, in sim deck units.
func _deck_hit(o: Vector3, d: Vector3):
	var inv: Transform3D = ship_root.global_transform.affine_inverse()
	var lo: Vector3 = inv * o
	var ld: Vector3 = inv.basis * d
	var lvl: int = rig.view_level
	if absf(ld.y) < 1e-6:
		return null
	var t: float = (float(Data.LEVEL_Y[lvl]) - lo.y) / ld.y
	if t <= 0.0:
		return null
	var hit: Vector3 = lo + ld * t
	var p := Vector2(hit.x / Data.U, hit.z / Data.U)
	return p if _inside_level(p, lvl) else null


func _inside_level(p: Vector2, lvl: int) -> bool:
	var ship = game.ship
	if lvl == Data.BELOW:
		for r in ship.below_rooms:
			if Data.rect_has(r, p):
				return true
		return false
	if lvl == Data.WHEELHOUSE:
		return Data.rect_has(ship.wheelhouse_floor, p)
	return ship.on_deck(p)


## Where the ray meets the water (the average sea level at the hull), in sim world units.
func _sea_hit(o: Vector3, d: Vector3):
	if absf(d.y) < 1e-6:
		return null
	var t: float = (_water_y - o.y) / d.y
	if t <= 0.0:
		return null
	var hit: Vector3 = o + d * t
	return Vector2(hit.x / Data.U, hit.z / Data.U)


## Keys that are not held controls. Returns true when used.
func _key_command(ke: InputEventKey) -> bool:
	if KEY_NAMES.has(ke.keycode):
		var nm: String = KEY_NAMES[ke.keycode]
		return orders != null and orders.key(nm)
	var key_name: String = OS.get_keycode_string(ke.keycode).to_lower()
	if key_name == "f11":
		var full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return true
	if key_name == "q" or key_name == "e":
		if not _anyone_on_ladder():
			rig.view_level = rig.view_level + (1 if key_name == "q" else -1)
			return true
	return orders != null and orders.key(key_name)


func _anyone_on_ladder() -> bool:
	for s in game.sailors:
		if s.ladder != null:
			return true
	return false
