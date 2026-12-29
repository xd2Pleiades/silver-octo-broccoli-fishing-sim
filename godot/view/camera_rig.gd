class_name CameraRig
extends Node3D
## Camera for the ship, RTS style. The focus is the ship plus a pan offset. The offset is kept in the
## ship's heading frame (x ahead, y to starboard, metres), so the view travels with the ship and is
## limited to PAN_LIMIT. W A S D and the mouse at a screen edge (edge_scroll) pan on the sea plane,
## relative to where the camera looks; the speed grows with the zoom distance. Wheel zooms toward the
## point under the cursor, from DIST_MIN to DIST_MAX. A right drag or a middle drag turns it. A right
## drag shorter than DRAG_PX is an order click, so handle_input() returns false for it. F returns to
## the ship; follow_node() centres on a sailor until the next pan or F. Reads the simulation only.

const DIST_MIN := 5.0
const DIST_MAX := 400.0
const DRAG_PX := 6.0
const ORBIT_RAD_PER_PX := 0.005
const PITCH_MIN := 0.04
const PITCH_MAX := 1.45
const FOCUS_RATE := 6.0          # per second, exponential smoothing
const YAW_RATE := 2.5
const CAM_CLEAR_M := 0.6         # the lens stays this far above the sea
const STERN_YAW := 0.0           # orbit offsets from straight astern, radians
const STARBOARD_QUARTER_YAW := -0.7
const PAN_LIMIT := 400.0         # metres from the ship
const PAN_PER_DIST := 0.6        # pan speed in metres per second, per metre of zoom distance
const PAN_ACCEL := 6.0           # pan velocity smoothing, per second
const PAN_HOME_RATE := 4.0       # F: offset decay, per second
const EDGE_PX := 12.0            # mouse this close to a screen edge pans
const SAILOR_HEIGHT := 0.9       # the focus on a followed sailor, metres above his floor
const SAILOR_DIST := 9.0         # zoom when following a sailor (closer than this stays as it is)

var camera: Camera3D = Camera3D.new()
var ship_model = null            # ShipModel, set by main: gets set_view_level
var sea = null                   # SeaView, set by main: keeps the lens above the water
var edge_scroll := true          # the mouse at a screen edge pans
var input_blocked := false       # set by main while a panel is open: no keyboard or edge pan
var pan_axis := Vector2.ZERO     # extra pan input: x right, y forward, -1 to 1 (tests, demos)
var ground_y := 0.0              # height of the water, for the cursor zoom

var _view_level: int = Data.MAIN
var _focus := Vector3.ZERO
var _focus_ready := false
var _heading := 0.0
var _heading_ready := false
var _hd := 0.0                   # the ship's raw heading at the last follow()
var _ship_xz := Vector2.ZERO     # the ship's origin at the last follow(), (x, z)
var _pan := Vector2.ZERO         # pan offset in the ship frame: x ahead, y to starboard, metres
var _pan_vel := Vector2.ZERO     # pan velocity on the sea plane, (x, z) metres per second
var _home := false               # F was pressed: the offset is decaying to zero
var _follow: Node3D = null       # a sailor's model, followed while set
var _orbit_yaw := STERN_YAW
var _pitch := 0.3
var _cam_dir := Vector3(0.0, 0.3, 1.0)   # unit vector from the focus to the lens, set by follow()
var _dist := 22.0
var _mid := false
var _rdown := false
var _rdrag := false
var _rstart := Vector2.ZERO
var _free := false
var _free_pos := Vector3.ZERO
var _free_target := Vector3.ZERO
var _mouse_seen := false         # a mouse motion has been received in this window
var _mouse_pos := Vector2.ZERO


var view_level: int:
	get:
		return _view_level
	set(v):
		_view_level = clampi(v, Data.BELOW, Data.WHEELHOUSE)
		if ship_model != null:
			ship_model.set_view_level(_view_level)


func _init() -> void:
	camera.near = 0.2
	camera.far = 12000.0
	camera.fov = 45.0
	add_child(camera)


func _ready() -> void:
	camera.current = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_seen = false


## Moves the camera with the hull. ship_xform is the ship's transform in world metres.
func follow(ship_xform: Transform3D, delta: float) -> void:
	var fwd: Vector3 = ship_xform.basis.x
	var hd: float = atan2(fwd.z, fwd.x)
	_hd = hd
	var ship_xz := Vector2(ship_xform.origin.x, ship_xform.origin.z)
	if _focus_ready:                 # carried along with the ship; only the camera's own moves are eased
		_focus += Vector3(ship_xz.x - _ship_xz.x, 0.0, ship_xz.y - _ship_xz.y)
	_ship_xz = ship_xz
	if not _heading_ready:
		_heading = hd
		_heading_ready = true
	else:
		_heading += Data.shortest_angle(hd, _heading) * (1.0 - exp(-YAW_RATE * delta))

	var level_up: float = 1.2 if _view_level == Data.MAIN else 0.8
	_update_pan(delta)
	var target_focus := Vector3.ZERO
	if _follow != null and not is_instance_valid(_follow):
		_follow = null
	if _follow != null:
		target_focus = _follow.global_position + Vector3(0.0, SAILOR_HEIGHT, 0.0)
	else:
		var pw: Vector2 = _ship_xz + _pan_world()
		target_focus = Vector3(pw.x, ship_xform.origin.y + float(Data.LEVEL_Y[_view_level]) + level_up, pw.y)
	if not _focus_ready:
		_focus = target_focus
		_focus_ready = true
	else:
		_focus = _focus.lerp(target_focus, 1.0 - exp(-FOCUS_RATE * delta))

	# The rig sits at the world origin, so local and world transforms are the same. Using local
	# transforms and Basis.looking_at keeps the rig usable before it is in the tree.
	if _free:
		_aim(_free_pos, _free_target)
		return

	# The camera sits behind the stern (heading + PI) plus the orbit offset.
	var a: float = _heading + PI + _orbit_yaw
	# Below deck the bulkheads block a low view, so look down more steeply there.
	var pitch: float = maxf(_pitch, 0.95) if _view_level == Data.BELOW else _pitch
	var dir := Vector3(cos(a) * cos(pitch), sin(pitch), sin(a) * cos(pitch))
	_cam_dir = dir
	var cam_pos: Vector3 = _focus + dir * _dist
	if sea != null:
		var sea_y: float = sea.height_at(Vector2(cam_pos.x, cam_pos.z))
		cam_pos.y = maxf(cam_pos.y, sea_y + CAM_CLEAR_M)
	_aim(cam_pos, _focus)


## Where the camera looks: the focus point (world metres).
func focus_point() -> Vector3:
	return _focus


## The pan offset in the ship frame: x ahead, y to starboard, metres.
func pan_offset() -> Vector2:
	return _pan


## The zoom distance from the focus, metres.
func distance() -> float:
	return _dist


## F: the focus returns to the ship, the offset decays smoothly to zero, and a followed sailor is let go.
func focus_ship() -> void:
	_release_follow()
	_home = true
	_pan_vel = Vector2.ZERO


## Centres on a sailor's model (a Node3D) and follows him until the next pan or F.
func follow_node(node: Node3D) -> void:
	if node == null:
		return
	_follow = node
	_home = false
	_pan_vel = Vector2.ZERO
	if _dist > SAILOR_DIST:
		_dist = SAILOR_DIST


## Frames the ship: "deck", "stern", "starboard", "bridge" or "overview". Resets the pan offset.
func set_preset(preset: String) -> void:
	_free = false
	_follow = null
	_pan = Vector2.ZERO
	_pan_vel = Vector2.ZERO
	_home = false
	match preset:
		"deck":
			view_level = Data.MAIN
			_dist = 11.0
			_pitch = 0.22
			_orbit_yaw = STARBOARD_QUARTER_YAW
		"stern":
			view_level = Data.MAIN
			_dist = 25.0
			_pitch = 0.42
			_orbit_yaw = STERN_YAW
		"starboard":
			view_level = Data.MAIN
			_dist = 16.0
			_pitch = 0.2
			_orbit_yaw = STARBOARD_QUARTER_YAW
		"bridge":
			view_level = Data.WHEELHOUSE
			_dist = 12.0
			_pitch = 0.15
			_orbit_yaw = STERN_YAW
		"overview":
			view_level = Data.MAIN
			_dist = 120.0
			_pitch = 0.55
			_orbit_yaw = STERN_YAW
		_:
			push_warning("CameraRig: unknown preset " + preset)


## A fixed camera pose in world metres, for the demo renders. clear_free_pose() returns to orbit.
func set_free_pose(pos: Vector3, target: Vector3) -> void:
	_free = true
	_free_pos = pos
	_free_target = target


func clear_free_pose() -> void:
	_free = false


## Returns true when the event was used by the camera. A right press is never used; a right
## release is used only when the press was a drag longer than DRAG_PX.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(0.9, mb.position)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(1.11, mb.position)
				return true
			MOUSE_BUTTON_MIDDLE:
				_mid = mb.pressed
				return true
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_rdown = true
					_rdrag = false
					_rstart = mb.position
					return false
				var was_drag: bool = _rdrag
				_rdown = false
				_rdrag = false
				return was_drag
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		_mouse_seen = true
		_mouse_pos = mm.position
		if _rdown and not _rdrag and mm.position.distance_to(_rstart) > DRAG_PX:
			_rdrag = true
		if _mid or _rdrag:
			_orbit_yaw -= mm.relative.x * ORBIT_RAD_PER_PX
			_pitch = clampf(_pitch + mm.relative.y * ORBIT_RAD_PER_PX, PITCH_MIN, PITCH_MAX)
			return true
	return false


## Zooms by factor, keeping the point of the sea under the cursor where it is. Only the focus moves,
## so the camera keeps its direction: the new focus is the old one scaled about the cursor point.
func _zoom_at(factor: float, screen: Vector2) -> void:
	var new_d: float = clampf(_dist * factor, DIST_MIN, DIST_MAX)
	if _follow == null and _focus_ready and camera.is_inside_tree() and not _free:
		var rd: Vector3 = camera.project_ray_normal(screen)
		var ro: Vector3 = camera.project_ray_origin(screen)
		var dir: Vector3 = _cam_dir
		if rd.y < -1e-4:
			var t0: float = (ground_y - ro.y) / rd.y
			if t0 > 0.0:
				var g0: Vector3 = ro + rd * t0
				# The new lens point lies on the cursor ray through g0, at the height the new distance gives.
				var cy: float = _focus.y + dir.y * new_d
				var t: float = (g0.y - cy) / rd.y
				if t > 0.0:
					var cpos: Vector3 = g0 - rd * t
					var nf: Vector3 = cpos - dir * new_d
					_set_pan_world(Vector2(nf.x, nf.z) - _ship_xz)
					var pw: Vector2 = _ship_xz + _pan_world()
					_focus.x = pw.x
					_focus.z = pw.y
					_home = false
	_dist = new_d
	# Aim now, not at the next follow(): a second wheel tick in the same frame must see this camera.
	if _focus_ready and camera.is_inside_tree() and not _free:
		_aim(_focus + _cam_dir * _dist, _focus)


func _update_pan(delta: float) -> void:
	var ax := Vector2.ZERO
	if not input_blocked:
		ax = _key_axis() + _edge_axis()
	ax = (pan_axis + ax).limit_length(1.0)
	if ax != Vector2.ZERO:
		_home = false
		_release_follow()
	if _home:
		_pan = _pan.lerp(Vector2.ZERO, 1.0 - exp(-PAN_HOME_RATE * delta))
		if _pan.length() < 0.01:
			_pan = Vector2.ZERO
			_home = false
		_pan_vel = Vector2.ZERO
		return
	# The camera's own ground directions: forward and right, flat on the sea.
	var cb: Basis = camera.transform.basis
	var f3: Vector3 = -cb.z
	f3.y = 0.0
	var r3: Vector3 = cb.x
	r3.y = 0.0
	var want: Vector2 = (Vector2(r3.x, r3.z).normalized() * ax.x
			+ Vector2(f3.x, f3.z).normalized() * ax.y) * (PAN_PER_DIST * _dist)
	_pan_vel = _pan_vel.lerp(want, 1.0 - exp(-PAN_ACCEL * delta))
	if _follow == null and _pan_vel.length_squared() > 1e-10:
		_set_pan_world(_pan_world() + _pan_vel * delta)


## Keyboard pan: W forward, S back, A left, D right. Shift is the orders modifier, so it stops the pan.
func _key_axis() -> Vector2:
	if Input.is_key_pressed(KEY_SHIFT):
		return Vector2.ZERO
	var a := Vector2.ZERO
	if Input.is_key_pressed(KEY_D):
		a.x += 1.0
	if Input.is_key_pressed(KEY_A):
		a.x -= 1.0
	if Input.is_key_pressed(KEY_W):
		a.y += 1.0
	if Input.is_key_pressed(KEY_S):
		a.y -= 1.0
	return a


## Edge pan: the mouse within EDGE_PX of a screen edge, in a focused window, seen by this rig.
func _edge_axis() -> Vector2:
	if not edge_scroll or not _mouse_seen or DisplayServer.get_name() == "headless":
		return Vector2.ZERO
	if not get_window().has_focus():
		return Vector2.ZERO
	var size: Vector2 = get_viewport().get_visible_rect().size
	var p: Vector2 = _mouse_pos
	if not Rect2(Vector2.ZERO, size).has_point(p):
		return Vector2.ZERO
	var a := Vector2.ZERO
	if p.x <= EDGE_PX:
		a.x = -1.0
	elif p.x >= size.x - EDGE_PX:
		a.x = 1.0
	if p.y <= EDGE_PX:
		a.y = 1.0
	elif p.y >= size.y - EDGE_PX:
		a.y = -1.0
	return a


func _release_follow() -> void:
	if _follow == null:
		return
	_follow = null
	_set_pan_world(Vector2(_focus.x, _focus.z) - _ship_xz)


## The pan offset as a world (x, z) vector.
func _pan_world() -> Vector2:
	var f := Vector2(cos(_hd), sin(_hd))
	var s := Vector2(-sin(_hd), cos(_hd))
	return f * _pan.x + s * _pan.y


## Sets the pan offset from a world (x, z) vector, in the ship frame, limited to PAN_LIMIT.
func _set_pan_world(w: Vector2) -> void:
	var f := Vector2(cos(_hd), sin(_hd))
	var s := Vector2(-sin(_hd), cos(_hd))
	_pan = Vector2(w.dot(f), w.dot(s)).limit_length(PAN_LIMIT)


func _aim(pos: Vector3, target: Vector3) -> void:
	var fwd: Vector3 = target - pos
	if fwd.length_squared() < 1e-6:
		return
	camera.transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), pos)
