class_name LineView
extends Node3D
## The mainline as a smooth rope through game.line.pts, the floats that bob on the sea, snoods
## with their hooks, and the hooked fish alongside during a fight. Rebuilt each frame into reused
## ImmediateMeshes and pooled nodes, in world metres. Reads the simulation only.
##
## While setting, the rope runs from the stern roller to the point paid out last; while hauling, from
## the hauler over the starboard rail to the head. While soaking the line floats free of the ship.
## The run from the ship goes round the hull (CLEAR_M out); the rest of the line passes under the keel.

## Metres drawn per unit of line depth z. The sim's hook depth is z * Data.DEPTH_M (0.4 m); this
## smaller scale keeps the sag visible without making the mainline hang to the bottom.
const DEPTH_SCALE := 0.05
const ROPE_R := 0.03
const RING := 6
const SUB := 4                   # smoothing steps between two line points
const SNOOD_M := 1.6             # snood length below the mainline, metres
const BOB_AMP := 0.12            # float bob height, metres
const RAIL_H := 0.9              # height of the rail blocks the rope runs over, metres
const CLEAR_M := 2.0             # waypoints keep this far outside the hull outline, metres
const START_OUT_M := 0.4         # the rope starts this far outboard of the rail, metres
const HAUL_TOP_M := 1.35         # top of the hauler drum, where the mainline leaves it, metres
const SAG_MIN_M := 0.25          # the run from the rail to the first float dips at least this far
const SAG_PER_M := 0.12          # and this much per metre of run
const SAG_STEPS := 8             # points that make the dip smooth
const HOOKED_OFF_M := 1.2        # the hooked fish is this far off the float, metres
const NEAR_ROLLER_M := 2.5       # line points closer to the stern roller than this are not drawn yet
const UNDER_KEEL_Y := -3.8       # rope under the ship passes this low, below the keel, metres
const HOOKED_SINK_M := -0.05       # and its centre this far under the surface (negative: awash), metres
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
var _rail_idx := 0               # index in the chain of the point on the rail
var _hooked_for = null           # the line point it is on
var _time := 0.0
var _hull: PackedVector2Array = PackedVector2Array()
var _corners: Array = []         # four points outside the hull box, sim deck units
var _seqs: Array = []            # corner orders to try: single corners, then pairs, then triples

## Rope samples of the last sync, in ship-local metres. The tests check them against the hull.
var last_samples_local: Array = []
var last_chain: Array = []           # the rope's points of the last sync, in world metres


func _init() -> void:
	for i in 4:
		_seqs.append([i])
	for i in 4:
		for j in 4:
			if i != j:
				_seqs.append([i, j])
	for i in 4:
		for j in 4:
			for k in 4:
				if i != j and j != k and i != k:
					_seqs.append([i, j, k])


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
	last_samples_local = []
	if pts.is_empty():
		_hide_pool()
		_sync_hooked(null, sea, [], ship_xform)
		return
	_set_hull()
	var chain: Array = _chain(pts, ship_xform, sea)
	last_chain = chain
	_draw_rope(chain, ship_xform)
	_draw_snoods(pts, sea)
	_place_floats(pts, sea)
	var hooked = null
	if line.fight != null:
		hooked = line.fight.hook
	elif line.gaff != null:
		hooked = line.gaff.get("hook", null)
	_sync_hooked(hooked, sea, pts, ship_xform)


## The hull outline and four corners of its box, pushed out by CLEAR_M.
func _set_hull() -> void:
	var ship = _g.ship
	_hull = ship.hull
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in _hull:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var m: float = CLEAR_M / Data.U
	_corners = [Vector2(lo.x - m, lo.y - m), Vector2(hi.x + m, lo.y - m),
			Vector2(hi.x + m, hi.y + m), Vector2(lo.x - m, hi.y + m)]


## The rope's points in world metres, starting at the ship while the line is attached to it.
func _chain(pts: Array, ship_xform: Transform3D, sea) -> Array:
	## Routing works in ship-local deck units, the frame of the hull outline.
	var ship = _g.ship
	var inv: Transform3D = ship_xform.affine_inverse()
	var phase: int = _g.line.phase
	var out: Array = []
	var last = null                  # the previous point in deck units; null before the first one
	var order: Array = pts
	_rail_idx = -1
	if phase == Data.HAULING:
		# From the top of the drum, over the rail.
		var hc: Vector2 = ship.hauler.get_center()
		out.append(ship_xform * Vector3(hc.x * Data.U, HAUL_TOP_M, hc.y * Data.U))
		last = Vector2(hc.x, float(ship.beam) * 0.5 + START_OUT_M / Data.U)
		_rail_idx = 1
	elif phase == Data.SETTING:
		last = Vector2(-float(ship.length) * 0.5 - START_OUT_M / Data.U, 0.0)
		_rail_idx = 0
		order = pts.duplicate()
		order.reverse()              # new points are added at the end of the list
		# A point just dropped at the roller would bend the rope back into the stern.
		while order.size() > 1 and _g.world.deck_of(order[0]["pos"]).distance_to(last) < NEAR_ROLLER_M / Data.U:
			order.pop_front()
	if last != null:
		out.append(ship_xform * Vector3(last.x * Data.U, RAIL_H, last.y * Data.U))
	for i in order.size():
		var pw: Vector3 = _point_m(order[i], sea)
		var lp: Vector3 = inv * pw
		var d := Vector2(lp.x / Data.U, lp.z / Data.U)
		var inside: bool = Geometry2D.is_point_in_polygon(d, _hull)
		if i == 0 and last != null:
			if inside:
				d = _outside(d)
				pw = ship_xform * Vector3(d.x * Data.U, lp.y, d.y * Data.U)
			for w in _route(last, d):
				out.append(_water_m(w, ship_xform, sea))
		else:
			if last != null:
				for h in _hull_hits(last, d):
					out.append(ship_xform * Vector3(h.x * Data.U, UNDER_KEEL_Y, h.y * Data.U))
			if inside:
				pw = ship_xform * Vector3(lp.x, minf(lp.y, UNDER_KEEL_Y), lp.z)
		out.append(pw)
		last = d
	return out


## Where the run a-b meets the hull outline, nearest to a first, just outside it, in deck units.
func _hull_hits(a: Vector2, b: Vector2) -> Array:
	var hits: Array = []
	var n: int = _hull.size()
	for i in n:
		var h = Geometry2D.segment_intersects_segment(a, b, _hull[i], _hull[(i + 1) % n])
		if h != null:
			hits.append(h)
	hits.sort_custom(func(p, q): return a.distance_squared_to(p) < a.distance_squared_to(q))
	return hits


## The nearest point on the expanded hull box, for a point that lies inside the hull outline.
func _outside(d: Vector2) -> Vector2:
	var lo: Vector2 = _corners[0]
	var hi: Vector2 = _corners[2]
	var best := Vector2(lo.x, d.y)
	var best_d: float = d.x - lo.x
	var cands: Array = [[hi.x - d.x, Vector2(hi.x, d.y)], [d.y - lo.y, Vector2(d.x, lo.y)], [hi.y - d.y, Vector2(d.x, hi.y)]]
	for c in cands:
		if float(c[0]) < best_d:
			best_d = float(c[0])
			best = c[1]
	return best


## A point of the deck plane on the water, in world metres.
func _water_m(d: Vector2, ship_xform: Transform3D, sea) -> Vector3:
	var w: Vector3 = ship_xform * Vector3(d.x * Data.U, 0.0, d.y * Data.U)
	if sea != null:
		w.y = sea.height_at(Vector2(w.x, w.z))
	return w


## Waypoints (sim deck units) that take a straight run from a to b round the outside of the hull.
## Empty when the straight run is clear.
func _route(a: Vector2, b: Vector2) -> Array:
	if not _crosses(a, b):
		return []
	var best: Array = []
	var best_len := INF
	for seq in _seqs:
		var path: Array = [a]
		for k in seq:
			path.append(_corners[k])
		path.append(b)
		var ok := true
		var total := 0.0
		for i in range(path.size() - 1):
			if _crosses(path[i], path[i + 1]):
				ok = false
				break
			total += path[i].distance_to(path[i + 1])
		if ok and total < best_len:
			best_len = total
			best = path.slice(1, path.size() - 1)
	return best


func _crosses(a: Vector2, b: Vector2) -> bool:
	var n: int = _hull.size()
	for i in n:
		if Geometry2D.segment_intersects_segment(a, b, _hull[i], _hull[(i + 1) % n]) != null:
			return true
	return false


## A line point in world metres: on the sea surface, sunk by its depth.
func _point_m(p: Dictionary, sea) -> Vector3:
	var wp: Vector2 = p["pos"]
	var x: float = wp.x * Data.U
	var z: float = wp.y * Data.U
	var surf: float = 0.0
	if sea != null:
		surf = sea.height_at(Vector2(x, z))
	return Vector3(x, surf - float(p["z"]) * DEPTH_SCALE, z)


## Puts a smooth dip into the first run from the rail: points on a quadratic curve that sags below
## the straight line. The plan view of the run is unchanged, so it stays outside the hull.
func _sag(chain: Array) -> Array:
	if _rail_idx < 0 or chain.size() < _rail_idx + 2:
		return chain
	var a: Vector3 = chain[_rail_idx]
	var b: Vector3 = chain[_rail_idx + 1]
	var run: float = Vector2(b.x - a.x, b.z - a.z).length()
	var sag: float = clampf(SAG_PER_M * run, SAG_MIN_M, 1.5)
	var mid: Vector3 = (a + b) * 0.5
	var ctrl: Vector3 = mid + Vector3(0.0, -2.0 * sag, 0.0)
	var out: Array = chain.slice(0, _rail_idx + 1)
	for k in range(1, SAG_STEPS):
		var t: float = float(k) / SAG_STEPS
		out.append((1.0 - t) * (1.0 - t) * a + 2.0 * (1.0 - t) * t * ctrl + t * t * b)
	out.append_array(chain.slice(_rail_idx + 1))
	return out


func _draw_rope(chain_in: Array, ship_xform: Transform3D) -> void:
	var chain: Array = _sag(chain_in)
	var n: int = chain.size()
	var samples: Array = []
	for i in range(n - 1):
		var p0: Vector3 = chain[maxi(i - 1, 0)]
		var p1: Vector3 = chain[i]
		var p2: Vector3 = chain[i + 1]
		var p3: Vector3 = chain[mini(i + 2, n - 1)]
		for k in SUB:
			samples.append(_catmull(p0, p1, p2, p3, float(k) / SUB))
	samples.append(chain[n - 1])
	if samples.size() < 2:
		return
	var inv: Transform3D = ship_xform.affine_inverse()
	for s in samples:
		last_samples_local.append(inv * s)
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


## The hooked fish at the surface, off the float: lying horizontal, nose along the ship, its body
## broken by the surface, at its true size. Seen broadside from the ship.
func _sync_hooked(point, sea, pts: Array, ship_xform: Transform3D) -> void:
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
	var out_dir: Vector3 = ship_xform.basis.z.normalized() * HOOKED_OFF_M
	var q: Vector3 = p + out_dir
	var surf: float = sea.height_at(Vector2(q.x, q.z)) if sea != null else 0.0
	_hooked.transform = Transform3D(ship_xform.basis.orthonormalized(), Vector3(q.x, surf - HOOKED_SINK_M, q.z))
