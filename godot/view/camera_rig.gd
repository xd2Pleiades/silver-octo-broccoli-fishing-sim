class_name CameraRig
extends Node3D
## Orbit camera for the ship. It follows the hull's heading softly and never copies the roll.
## Wheel zooms from 6 to 160 m; a right drag or a middle drag turns it. A right drag shorter than
## 6 px is an order click, so handle_input() returns false for it. Reads the simulation only.

const DIST_MIN := 6.0
const DIST_MAX := 160.0
const DRAG_PX := 6.0
const ORBIT_RAD_PER_PX := 0.005
const PITCH_MIN := 0.04
const PITCH_MAX := 1.45
const FOCUS_RATE := 6.0          # per second, exponential smoothing
const YAW_RATE := 2.5
const CAM_CLEAR_M := 0.6         # the lens stays this far above the sea
const STERN_YAW := 0.0           # orbit offsets from straight astern, radians
const STARBOARD_QUARTER_YAW := -0.7

var camera: Camera3D = Camera3D.new()
var ship_model = null            # ShipModel, set by main: gets set_view_level
var sea = null                   # SeaView, set by main: keeps the lens above the water

var _view_level: int = Data.MAIN
var _focus := Vector3.ZERO
var _focus_ready := false
var _heading := 0.0
var _heading_ready := false
var _orbit_yaw := STERN_YAW
var _pitch := 0.3
var _dist := 22.0
var _mid := false
var _rdown := false
var _rdrag := false
var _rstart := Vector2.ZERO
var _free := false
var _free_pos := Vector3.ZERO
var _free_target := Vector3.ZERO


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


## Moves the camera with the hull. ship_xform is the ship's transform in world metres.
func follow(ship_xform: Transform3D, delta: float) -> void:
	var fwd: Vector3 = ship_xform.basis.x
	var hd: float = atan2(fwd.z, fwd.x)
	if not _heading_ready:
		_heading = hd
		_heading_ready = true
	else:
		_heading += Data.shortest_angle(hd, _heading) * (1.0 - exp(-YAW_RATE * delta))

	var level_up: float = 1.2 if _view_level == Data.MAIN else 0.8
	var target_focus: Vector3 = ship_xform.origin + Vector3(0.0, float(Data.LEVEL_Y[_view_level]) + level_up, 0.0)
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
	var cam_pos: Vector3 = _focus + dir * _dist
	if sea != null:
		var sea_y: float = sea.height_at(Vector2(cam_pos.x, cam_pos.z))
		cam_pos.y = maxf(cam_pos.y, sea_y + CAM_CLEAR_M)
	_aim(cam_pos, _focus)


## Frames the ship: "deck", "stern", "starboard", "bridge" or "overview".
func set_preset(preset: String) -> void:
	_free = false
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
					_zoom(0.9)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom(1.11)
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
		if _rdown and not _rdrag and mm.position.distance_to(_rstart) > DRAG_PX:
			_rdrag = true
		if _mid or _rdrag:
			_orbit_yaw -= mm.relative.x * ORBIT_RAD_PER_PX
			_pitch = clampf(_pitch + mm.relative.y * ORBIT_RAD_PER_PX, PITCH_MIN, PITCH_MAX)
			return true
	return false


func _zoom(factor: float) -> void:
	_dist = clampf(_dist * factor, DIST_MIN, DIST_MAX)


func _aim(pos: Vector3, target: Vector3) -> void:
	var fwd: Vector3 = target - pos
	if fwd.length_squared() < 1e-6:
		return
	camera.transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), pos)
