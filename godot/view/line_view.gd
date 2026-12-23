class_name LineView
extends Node3D
## The mainline as a smooth rope through game.line.pts, the floats that bob on the sea, snoods
## with their hooks, and the hooked fish alongside during a fight. Rebuilt each frame into reused
## ImmediateMeshes and pooled nodes, in world metres. Reads the simulation only.

## Metres drawn per unit of line depth z. The sim's hook depth is z * Data.DEPTH_M (0.4 m); this
## smaller scale keeps the sag visible without making the mainline hang to the bottom.
const DEPTH_SCALE := 0.05
const ROPE_R := 0.03
const RING := 6
const SUB := 4                   # smoothing steps between two line points
const SNOOD_M := 1.6             # snood length below the mainline, metres
const BOB_AMP := 0.12            # float bob height, metres
const ROPE_COLOUR := Color("#6e5a3c")
const SNOOD_COLOUR := Color("#d8d2c4")

var _g = null
var _rope_im: ImmediateMesh = ImmediateMesh.new()
var _rope_mat: StandardMaterial3D = StandardMaterial3D.new()
var _snood_im: ImmediateMesh = ImmediateMesh.new()
var _snood_mat: StandardMaterial3D = StandardMaterial3D.new()
var _floats: Array = []          # pool of buoy Node3D
var _hooks: Array = []           # pool of hook Node3D
var _hooked: Node3D = null       # the fish alongside the hauler
var _hooked_for = null           # the line point it is on
var _time := 0.0


func setup(game) -> void:
	_g = game
	_rope_mat.albedo_color = ROPE_COLOUR
	_rope_mat.roughness = 0.85
	_snood_mat.albedo_color = SNOOD_COLOUR
	_snood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rope_mi := MeshInstance3D.new()
	rope_mi.mesh = _rope_im
	add_child(rope_mi)
	var snood_mi := MeshInstance3D.new()
	snood_mi.mesh = _snood_im
	add_child(snood_mi)


## sea is the SeaView (its wave time must already be synced). ship_xform is the ship's transform.
func sync(delta: float, ship_xform: Transform3D, sea) -> void:
	_time += delta
	if _g == null:
		return
	var line = _g.line
	var pts: Array = line.pts
	_rope_im.clear_surfaces()
	_snood_im.clear_surfaces()
	if pts.is_empty():
		_hide_pool()
		_sync_hooked(null, sea)
		return

	var world_pts: Array = [_start_point(ship_xform)]
	for p in pts:
		world_pts.append(_point_m(p, sea))
	_draw_rope(world_pts)
	_draw_snoods(pts, sea)
	_place_floats(pts, sea)
	var hooked = null
	if line.fight != null:
		hooked = line.fight.hook
	elif line.gaff != null:
		hooked = line.gaff.get("hook", null)
	_sync_hooked(hooked, sea, pts)


## Where the mainline leaves the ship: the hauler on the starboard quarter while hauling, the
## stern roller otherwise. Ship-local metres, then world.
func _start_point(ship_xform: Transform3D) -> Vector3:
	var ship = _g.ship
	var local := Vector3(-ship.length * 0.5 * Data.U, 0.9, 0.0)
	if _g.line.phase == Data.HAULING:
		var c: Vector2 = ship.hauler.get_center()
		local = Vector3(c.x * Data.U, 0.8, c.y * Data.U)
	return ship_xform * local


## A line point in world metres: on the sea surface, sunk by its depth.
func _point_m(p: Dictionary, sea) -> Vector3:
	var wp: Vector2 = p["pos"]
	var x: float = wp.x * Data.U
	var z: float = wp.y * Data.U
	var surf: float = 0.0
	if sea != null:
		surf = sea.height_at(Vector2(x, z))
	return Vector3(x, surf - float(p["z"]) * DEPTH_SCALE, z)


func _draw_rope(world_pts: Array) -> void:
	var n: int = world_pts.size()
	var samples: Array = []
	for i in range(n - 1):
		var p0: Vector3 = world_pts[maxi(i - 1, 0)]
		var p1: Vector3 = world_pts[i]
		var p2: Vector3 = world_pts[i + 1]
		var p3: Vector3 = world_pts[mini(i + 2, n - 1)]
		for k in SUB:
			samples.append(_catmull(p0, p1, p2, p3, float(k) / SUB))
	samples.append(world_pts[n - 1])
	if samples.size() < 2:
		return
	_rope_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _rope_mat)
	var prev_ring: Array = _ring(samples, 0)
	for j in range(1, samples.size()):
		var ring: Array = _ring(samples, j)
		for r in RING:
			var r1: int = (r + 1) % RING
			_quad_vertex(prev_ring[r], ring[r], ring[r1], prev_ring[r1])
		prev_ring = ring
	_rope_im.surface_end()


func _ring(samples: Array, j: int) -> Array:
	var c: Vector3 = samples[j]
	var a: Vector3 = samples[maxi(j - 1, 0)]
	var b: Vector3 = samples[mini(j + 1, samples.size() - 1)]
	var t: Vector3 = (b - a).normalized()
	var side: Vector3 = t.cross(Vector3.UP)
	if side.length() < 0.01:
		side = t.cross(Vector3.RIGHT)
	side = side.normalized()
	var up: Vector3 = side.cross(t).normalized()
	var out: Array = []
	for r in RING:
		var ang: float = TAU * float(r) / RING
		var nrm: Vector3 = side * cos(ang) + up * sin(ang)
		out.append({"p": c + nrm * ROPE_R, "n": nrm})
	return out


func _quad_vertex(a: Dictionary, b: Dictionary, c: Dictionary, d: Dictionary) -> void:
	for v in [a, b, c, a, c, d]:
		_rope_im.surface_set_normal(v["n"])
		_rope_im.surface_add_vertex(v["p"])


func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _draw_snoods(pts: Array, sea) -> void:
	var lines: Array = []
	for i in pts.size():
		var p: Dictionary = pts[i]
		if bool(p["float"]):
			continue
		var top: Vector3 = _point_m(p, sea)
		var bottom: Vector3 = top + Vector3(0.0, -SNOOD_M, 0.0)
		lines.append([top, bottom])
	if lines.is_empty():
		return
	_snood_im.surface_begin(Mesh.PRIMITIVE_LINES, _snood_mat)
	for seg in lines:
		_snood_im.surface_add_vertex(seg[0])
		_snood_im.surface_add_vertex(seg[1])
	_snood_im.surface_end()
	# One hook at the end of each snood, from the pool.
	for i in lines.size():
		var hook: Node3D = _pool_node(_hooks, i, "hook")
		var bottom: Vector3 = lines[i][1]
		hook.transform = Transform3D(Basis.IDENTITY, bottom)
		hook.visible = true
	for i in range(lines.size(), _hooks.size()):
		_hooks[i].visible = false


func _place_floats(pts: Array, sea) -> void:
	var idx: Array = []
	for i in pts.size():
		if bool(pts[i]["float"]) or i == 0 or i == pts.size() - 1:
			idx.append(i)
	for k in idx.size():
		var i: int = idx[k]
		var buoy: Node3D = _pool_node(_floats, k, "float")
		var p: Vector3 = _point_m(pts[i], sea)
		p.y += sin(_time * 1.3 + float(i) * 0.9) * BOB_AMP
		buoy.transform = Transform3D(Basis.IDENTITY, p)
		buoy.visible = true
	for k in range(idx.size(), _floats.size()):
		_floats[k].visible = false


func _pool_node(pool: Array, i: int, kind: String) -> Node3D:
	while pool.size() <= i:
		var n: Node3D = Props.float_buoy() if kind == "float" else Props.hook()
		add_child(n)
		pool.append(n)
	return pool[i]


func _hide_pool() -> void:
	for n in _floats:
		n.visible = false
	for n in _hooks:
		n.visible = false


## The hooked fish at the surface alongside, while it is fought or gaffed.
func _sync_hooked(point, sea, pts: Array = []) -> void:
	if point == null:
		if _hooked != null:
			_hooked.queue_free()
			_hooked = null
			_hooked_for = null
		return
	if _hooked == null or not is_same(_hooked_for, point):
		if _hooked != null:
			_hooked.queue_free()
		_hooked = FishModel.make(str(point["name"]))
		add_child(_hooked)
		_hooked_for = point
	var p: Vector3 = _point_m(point, sea)
	var yaw := 0.0
	if pts.size() > 1 and is_same(pts[0], point):
		var d: Vector3 = _point_m(pts[1], sea) - p
		yaw = atan2(d.z, d.x)
	_hooked.transform = Transform3D(Basis(Vector3.UP, -yaw), p + Vector3(0.0, 0.15, 0.0))
