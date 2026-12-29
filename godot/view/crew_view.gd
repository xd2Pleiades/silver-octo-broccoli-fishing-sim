class_name CrewView
extends Node3D
## One SailorModel per entry in game.sailors. Places each one from the simulation (deck level,
## ladder climb, swimming on the sea, bunk, dead) and picks its pose from the sailor's task. Carried
## fish are FishModels in the hands. A lifeline is drawn from the thrower to the swimmer. Reads only.

const BUNK_LIE_Y := -1.76         # a sleeper's origin, on the blanket (top at -1.75 m), metres
const LIE_MID_M := 0.88          # a lying man's middle is this far from his feet, where his origin is
const SWIM_SINK := 0.25          # a swimmer's feet sit this far under the sea surface, metres
const ROPE_SAG := 0.4            # lifeline sag at its middle, metres
const ROPE_SEG := 8
const LIFE_R := 0.02             # lifeline radius, metres

var _g = null                    # Game, untyped
var view_level: int = Data.MAIN  # set by main: which level the camera shows
var show_all_levels: bool = false  # true: sailors on every level are shown (the cutaway view)
var _models: Dictionary = {}     # Sailor -> SailorModel
var _carry_nodes: Dictionary = {}  # Sailor -> Node3D of the fish in hand
var _carry_catch: Dictionary = {}  # Sailor -> Catch in hand
var _rope: ImmediateMesh = ImmediateMesh.new()
var _rope_mat: StandardMaterial3D = StandardMaterial3D.new()
var _hover = null                # the sailor under the mouse, or null
var _ring: MeshInstance3D = null # faint ring under the hovered sailor


func setup(game) -> void:
	_g = game
	_rope_mat.albedo_color = Color("#d9c99a")
	_rope_mat.roughness = 0.9
	_rope_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = _rope
	mi.material_override = _rope_mat
	add_child(mi)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 16
	tm.ring_segments = 8
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.92, 0.6, 0.3)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	_ring.material_override = rm
	_ring.visible = false
	add_child(_ring)


## The sailor under the mouse (or null): he gets a faint ring so the player sees he can be clicked.
func set_hover(s) -> void:
	_hover = s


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
	_place_ring()


func _place_ring() -> void:
	var m: SailorModel = _models.get(_hover, null) if _hover != null else null
	if m == null or not m.visible:
		_ring.visible = false
		return
	_ring.visible = true
	_ring.transform = Transform3D(Basis.IDENTITY, m.transform.origin + Vector3(0.0, 0.03, 0.0))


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
	if show_all_levels:
		return true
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
		# He lies along the surface with his middle at wpos: a swimmer head first, a body on its back.
		var b := Basis(Vector3.UP, -facing)
		var back: Vector3 = b.x * (LIE_MID_M if s.mode == Data.SWIMMING else -LIE_MID_M)
		return Transform3D(b, Vector3(wm.x, y, wm.y) - back)
	var lvl_y: float = float(Data.LEVEL_Y[int(s.level)])
	if s.sleeping_in_bunk and s.ladder == null:
		lvl_y = BUNK_LIE_Y           # lying on the blanket, not sunk in it
	if s.ladder != null:
		var lad: Dictionary = s.ladder
		var k: float = clampf(float(lad["t"]) / (Sailor.CLIMB_TIME * lerpf(1.0, 0.75, float(s.skill))), 0.0, 1.0)
		var to_y: float = float(Data.LEVEL_Y[int(lad["to"])])
		lvl_y = lerpf(lvl_y, to_y, k * k * (3.0 - 2.0 * k))
	var deck_p: Vector2 = s.pos
	if s.sleeping_in_bunk and s.ladder == null:
		facing = 0.0                 # along the bunk, head aft, his middle at its centre
		deck_p = s.pos + Vector2(LIE_MID_M / Data.U, 0.0)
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


## Where the lifeline ends for a swimmer: the swimmer's hands, in world metres, or null when none.
func lifeline_end(s):
	var sm: SailorModel = _models.get(s, null)
	if sm == null or not sm.is_inside_tree():
		return null
	return sm.hand_point()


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
		segs.append([tm.hand_point(), sm.hand_point()])
	if segs.is_empty():
		return
	_rope.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _rope_mat)
	for seg in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var pts: Array = []
		for i in ROPE_SEG + 1:
			pts.append(_rope_point(a, b, float(i) / ROPE_SEG))
		_tube(pts)
	_rope.surface_end()


## A thin four-sided tube along a polyline, into the open ImmediateMesh surface.
func _tube(pts: Array) -> void:
	var prev: Array = _ring_at(pts, 0)
	for j in range(1, pts.size()):
		var cur: Array = _ring_at(pts, j)
		for r in 4:
			var r1: int = (r + 1) % 4
			for v in [prev[r], cur[r], cur[r1], prev[r], cur[r1], prev[r1]]:
				_rope.surface_add_vertex(v)
		prev = cur


func _ring_at(pts: Array, j: int) -> Array:
	var c: Vector3 = pts[j]
	var a: Vector3 = pts[maxi(j - 1, 0)]
	var b: Vector3 = pts[mini(j + 1, pts.size() - 1)]
	var t: Vector3 = (b - a).normalized()
	var side: Vector3 = t.cross(Vector3.UP)
	if side.length() < 0.01:
		side = t.cross(Vector3.RIGHT)
	side = side.normalized()
	var up: Vector3 = side.cross(t).normalized()
	var out: Array = []
	for r in 4:
		var ang: float = TAU * float(r) / 4.0
		out.append(c + (side * cos(ang) + up * sin(ang)) * LIFE_R)
	return out


func _rope_point(a: Vector3, b: Vector3, t: float) -> Vector3:
	var p: Vector3 = a.lerp(b, t)
	p.y -= ROPE_SAG * 4.0 * t * (1.0 - t)
	return p
