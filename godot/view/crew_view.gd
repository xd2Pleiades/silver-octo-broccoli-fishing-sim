class_name CrewView
extends Node3D
## One SailorModel per entry in game.sailors. Places each one from the simulation (deck level,
## ladder climb, swimming on the sea, bunk, dead) and picks its pose from the sailor's task. Carried
## fish are FishModels in the hands. A lifeline is drawn from the thrower to the swimmer. Reads only.

const SWIM_SINK := 0.25          # a swimmer's feet sit this far under the sea surface, metres
const ROPE_SAG := 0.4            # lifeline sag at its middle, metres
const ROPE_SEG := 8

var _g = null                    # Game, untyped
var view_level: int = Data.MAIN  # set by main: which level the camera shows
var _models: Dictionary = {}     # Sailor -> SailorModel
var _carry_nodes: Dictionary = {}  # Sailor -> Node3D of the fish in hand
var _carry_catch: Dictionary = {}  # Sailor -> Catch in hand
var _rope: ImmediateMesh = ImmediateMesh.new()
var _rope_mat: StandardMaterial3D = StandardMaterial3D.new()


func setup(game) -> void:
	_g = game
	_rope_mat.albedo_color = Color("#d9c99a")
	_rope_mat.roughness = 0.9
	_rope_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = _rope
	add_child(mi)


## Updates every model. ship_xform is the ship's transform in world metres; sea is the SeaView.
func sync(delta: float, ship_xform: Transform3D, sea) -> void:
	if _g == null:
		return
	var alive := {}
	for s in _g.sailors:
		alive[s] = true
		var m: SailorModel = _model_for(s)
		_place(s, m, delta, ship_xform, sea)
	for s in _models.keys():
		if not alive.has(s):
			_models[s].queue_free()
			_models.erase(s)
	_draw_lifeline(sea)


func model_count() -> int:
	return _models.size()


func model_of(s) -> SailorModel:
	return _models.get(s, null)


## World point at the sailor's head (for name tags and speech bubbles).
func head_position(s) -> Vector3:
	var m: SailorModel = _models.get(s, null)
	if m == null:
		return Vector3.ZERO
	var h := 1.65
	if s.mode == Data.SWIMMING:
		h = 0.35
	elif s.mode == Data.DEAD or s.sleeping_in_bunk:
		h = 0.4
	return m.global_transform * Vector3(0.0, h, 0.0)


func _model_for(s) -> SailorModel:
	if _models.has(s):
		return _models[s]
	var m := SailorModel.new()
	add_child(m)
	m.setup(int(s.role), s.jacket, s.hair, s.skin)
	_models[s] = m
	return m


func _place(s, m: SailorModel, delta: float, ship_xform: Transform3D, sea) -> void:
	var mode: int = int(s.mode)
	# Place and animate even when hidden, so the model is right when it shows again.
	m.transform = _pose_transform(s, ship_xform, sea)
	m.visible = not (mode == Data.SHORE or mode == Data.RESCUE_BOAT) and _on_view(s)
	var swimming: bool = _is_in_sea(s)
	var speed_units: float = float(s.wvel.length()) if swimming else float(s.vel.length())
	var pose: String = _pose(s, speed_units)
	m.animate(delta, pose, speed_units * Data.U, deg_to_rad(float(s.lean_deg)))
	if not m.visible:
		return
	m.set_selected(bool(s.selected))
	m.set_harness(bool(_g.harness) and mode == Data.ABOARD and s.working and s.task == "haul")
	_sync_carry(s, m)


## Below the main deck the planks are hidden, so only the crew below are shown; above it, the
## crew below are hidden. A sailor on a ladder counts by both its levels.
func _on_view(s) -> bool:
	var lvl: int = int(s.level)
	var to_lvl: int = int(s.ladder["to"]) if s.ladder != null else lvl
	if view_level == Data.BELOW:
		return lvl == Data.BELOW or to_lvl == Data.BELOW
	return not (lvl == Data.BELOW and to_lvl == Data.BELOW)


func _is_in_sea(s) -> bool:
	return s.mode == Data.SWIMMING or (s.mode == Data.DEAD and not _g.ship.on_deck(s.pos))


func _pose_transform(s, ship_xform: Transform3D, sea) -> Transform3D:
	var facing: float = float(s.facing)
	if _is_in_sea(s):
		var wm := Vector2(s.wpos.x, s.wpos.y) * Data.U
		var y: float = Data.WATERLINE_Y
		if sea != null:
			y = sea.height_at(wm) - SWIM_SINK
		return Transform3D(Basis(Vector3.UP, -facing), Vector3(wm.x, y, wm.y))
	var lvl_y: float = float(Data.LEVEL_Y[int(s.level)])
	if s.ladder != null:
		var lad: Dictionary = s.ladder
		var k: float = clampf(float(lad["t"]) / (Sailor.CLIMB_TIME * lerpf(1.0, 0.75, float(s.skill))), 0.0, 1.0)
		var to_y: float = float(Data.LEVEL_Y[int(lad["to"])])
		lvl_y = lerpf(lvl_y, to_y, k * k * (3.0 - 2.0 * k))
	var deck_p: Vector2 = s.pos
	var local := Transform3D(Basis(Vector3.UP, -facing), Vector3(deck_p.x * Data.U, lvl_y, deck_p.y * Data.U))
	return ship_xform * local


func _pose(s, speed_units: float) -> String:
	if s.mode == Data.DEAD:
		return "sleep"
	if s.mode == Data.SWIMMING:
		return "swim"
	if s.sleeping_in_bunk:
		return "sleep"
	if s.ladder != null:
		return "climb"
	var task: String = str(s.task)
	match task:
		"dress":
			return "cut"
		"gaff":
			return "gaff"
		"bucket":
			return "bucket"
		"clean":
			return "clean"
		"helm":
			return "helm"
		"engine":
			return "engine"
		"rescue":
			return "throw" if str(s.line_state) == "throw" else "walk"
	if s.working and str(s.duty) == "haul":
		return "haul"
	if s.working and str(s.duty) == "set":
		return "set"
	if speed_units * Data.U > 0.25:
		return "walk"
	if not s.carry.is_empty():
		return "carry"
	if str(s.anim) == Sailor.BRACE_HOLD:
		return "brace"
	return "idle"


func _sync_carry(s, m: SailorModel) -> void:
	var cur = _carry_catch.get(s, null)
	var first = s.carry[0] if not s.carry.is_empty() else null
	if is_same(first, cur):
		return
	var old = _carry_nodes.get(s, null)
	if first == null:
		m.set_carry(null)
		_carry_catch.erase(s)
		_carry_nodes.erase(s)
	else:
		var node: Node3D = FishModel.make(str(first.name))
		FishModel.set_quality(node, float(first.quality), bool(first.bled))
		m.set_carry(node)
		_carry_catch[s] = first
		_carry_nodes[s] = node
	if old != null:
		old.queue_free()


func _draw_lifeline(sea) -> void:
	_rope.clear_surfaces()
	var segs: Array = []
	for s in _g.sailors:
		if s.mode != Data.SWIMMING or s.lifeline == null:
			continue
		var thrower = s.lifeline
		var tm: SailorModel = _models.get(thrower, null)
		var sm: SailorModel = _models.get(s, null)
		if tm == null or sm == null or not tm.visible or not sm.visible:
			continue
		var a: Vector3 = tm.transform.origin + Vector3(0.0, 1.2, 0.0)
		var b: Vector3 = sm.transform.origin + Vector3(0.0, 0.4, 0.0)
		segs.append([a, b])
	if segs.is_empty():
		return
	_rope.surface_begin(Mesh.PRIMITIVE_LINES, _rope_mat)
	for seg in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		for i in ROPE_SEG:
			var t0: float = float(i) / ROPE_SEG
			var t1: float = float(i + 1) / ROPE_SEG
			_rope.surface_add_vertex(_rope_point(a, b, t0))
			_rope.surface_add_vertex(_rope_point(a, b, t1))
	_rope.surface_end()


func _rope_point(a: Vector3, b: Vector3, t: float) -> Vector3:
	var p: Vector3 = a.lerp(b, t)
	p.y -= ROPE_SAG * 4.0 * t * (1.0 - t)
	return p
