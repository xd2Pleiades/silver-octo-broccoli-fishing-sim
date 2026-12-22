class_name NavMap
extends RefCounted
## One level's walkable space: a coarse grid of safe cells searched with A*, plus wall and solid
## collision. Port of class NavMap in fishing_sim/core/game.py (lines 746-870 and 871-984).
## `walls` and `open_edges` are Arrays of [Vector2, Vector2] segments. `solids` is an Array of Rect2.
## `inside` is a Callable(Vector2) -> bool. `post` is a Vector2 or null.

const NAV := 12.0
const NEIGH = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

var walls: Array = []
var solids: Array = []
var post = null
var inside: Callable
var clear: float = 0.0
var nav: Dictionary = {}      # Vector2i cell -> step cost
var comp: Dictionary = {}     # Vector2i cell -> connected component id (1, 2, ...)


func _init(extent: Vector2, p_inside: Callable, p_walls: Array, p_solids: Array, p_clear: float,
		p_post = null, p_open_edges: Array = []) -> void:
	walls = p_walls
	solids = p_solids
	post = p_post
	inside = p_inside
	clear = p_clear
	var L: float = extent.x
	var B: float = extent.y
	var c: float = NAV
	for i in range(int(-L / 2.0 / c) - 1, int(L / 2.0 / c) + 2):
		for j in range(int(-B / 2.0 / c) - 1, int(B / 2.0 / c) + 2):
			var cell := Vector2i(i, j)
			var p: Vector2 = _centre(cell)
			if not inside.call(p):
				continue
			var wall_clearance: float = _seg_dist(p, walls)
			var solid_clearance: float = _solid_dist(p)
			if wall_clearance < clear or solid_clearance < clear:
				continue
			if post != null and p.distance_to(post) < clear + 9.0:
				continue
			var dopen: float = _seg_dist(p, p_open_edges)
			# Stay comfortably clear of the hull, machinery and bunks rather than
			# merely squeezing through every cell which clears the hard radius.
			var clearance: float = minf(wall_clearance, solid_clearance)
			var scrape_cost: float = maxf(0.0, 64.0 - clearance) / 16.0
			var edge_cost: float = maxf(0.0, 90.0 - dopen) / 10.0
			nav[cell] = 1.0 + scrape_cost + edge_cost
	_label()


static func rect_walls(r: Rect2) -> Array:
	var c: Array = [r.position, r.position + Vector2(r.size.x, 0.0), r.end, r.position + Vector2(0.0, r.size.y)]
	var out: Array = []
	for i in range(4):
		out.append([c[i], c[(i + 1) % 4]])
	return out


func _label() -> void:
	## Flood-fill the walkable grid so level links can route across connected spaces.
	comp = {}
	var n := 0
	for start in nav.keys():
		if comp.has(start):
			continue
		n += 1
		var stack: Array = [start]
		comp[start] = n
		while not stack.is_empty():
			var cur: Vector2i = stack.pop_back()
			for d in NEIGH:
				var nb: Vector2i = cur + d
				if nav.has(nb) and not comp.has(nb):
					if d.x != 0 and d.y != 0 and (not nav.has(Vector2i(cur.x + d.x, cur.y)) or not nav.has(Vector2i(cur.x, cur.y + d.y))):
						continue
					comp[nb] = n
					stack.append(nb)


func connected(a: Vector2, b: Vector2) -> bool:
	if nav.is_empty():
		return false
	return comp.get(nearest_cell(a), -1) == comp.get(nearest_cell(b), -1)


static func _rect_dist(p: Vector2, r: Rect2) -> float:
	var dx: float = maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy: float = maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


func _solid_dist(p: Vector2) -> float:
	## Nearest solid distance, 999 when there are none (Python default=999.0).
	if solids.is_empty():
		return 999.0
	var best := INF
	for solid in solids:
		best = minf(best, _rect_dist(p, solid))
	return best


func _seg_dist(p: Vector2, segs: Array) -> float:
	## Nearest distance to any segment, 999 when there are none (Python default=999.0).
	if segs.is_empty():
		return 999.0
	var best := INF
	for seg in segs:
		best = minf(best, p.distance_to(Data.closest_on_seg(p, seg[0], seg[1])))
	return best


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / NAV), floori(p.y / NAV))


func _centre(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * NAV, (c.y + 0.5) * NAV)


func nearest_cell(p: Vector2) -> Vector2i:
	var c: Vector2i = _cell(p)
	if nav.has(c):
		return c
	var best := Vector2i.ZERO
	var best_d := INF
	for k in nav.keys():
		var d: float = (_centre(k) - p).length_squared()
		if d < best_d:
			best_d = d
			best = k
	return best


func point_safe(point: Vector2) -> bool:
	## Check a target point itself, not only the centre of its grid cell.
	var p := point
	if nav.is_empty() or not nav.has(_cell(p)) or not inside.call(p):
		return false
	for seg in walls:
		if p.distance_to(Data.closest_on_seg(p, seg[0], seg[1])) < clear:
			return false
	for solid in solids:
		if _rect_dist(p, solid) < clear:
			return false
	return not (post != null and p.distance_to(post) < clear + 9.0)


func _line_ok(a: Vector2, b: Vector2, obstacles: Array) -> bool:
	var ca: float = nav.get(_cell(a), 1.0)
	var cb: float = nav.get(_cell(b), 1.0)
	var limit: float = maxf(1.5, maxf(ca, cb))
	var n: int = maxi(1, int(a.distance_to(b) / 8.0))
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var p: Vector2 = a.lerp(b, t)
		var cost = nav.get(_cell(p), null)
		if cost == null or cost > limit:
			return false
		# String-pulling must not erase a crowd-aware detour through another sailor.
		# Ignore the very first/final stretch so an already-nearby coworker or the
		# intended endpoint doesn't make every short approach impossible.
		if not obstacles.is_empty() and p.distance_to(a) > 30.0 and p.distance_to(b) > 42.0:
			for ob in obstacles:
				if p.distance_to(ob[0]) < ob[1] * 0.72:
					return false
	return true


func find_path(a_in: Vector2, b_in: Vector2, obstacles: Array = []) -> Array:
	## A* route planning with optional soft costs around moving crew.
	## Static wall/solid collision remains authoritative. Nearby sailors (obstacles: [pos, radius]
	## pairs) add a route cost instead of becoming hard walls.
	var a: Vector2 = a_in
	var b: Vector2 = b_in
	if nav.is_empty():
		return [b]
	var s: Vector2i = nearest_cell(a)
	var requested_t: Vector2i = nearest_cell(b)
	var start_component: int = comp.get(s, -1)
	var t: Vector2i = requested_t
	# A target can land just beyond a bulkhead or in a bow cell excluded by hull clearance.
	# Select the nearest cell in the sailor's actual connected component instead.
	if start_component != -1 and comp.get(requested_t, -1) != start_component:
		var best_cell := Vector2i.ZERO
		var best_d := INF
		var found := false
		for cell in comp.keys():
			if comp[cell] == start_component:
				var d: float = (_centre(cell) - b).length_squared()
				if d < best_d:
					best_d = d
					best_cell = cell
					found = true
		if found:
			t = best_cell
	var crowd_cost: Dictionary = {}
	if not obstacles.is_empty():
		for cell in nav.keys():
			var p: Vector2 = _centre(cell)
			var penalty := 0.0
			for ob in obstacles:
				var d: float = p.distance_to(ob[0])
				var radius: float = ob[1]
				if d < radius:
					# Strongest in another sailor's personal space, fading smoothly.
					var k: float = 1.0 - d / radius
					penalty += 18.0 * k * k
			if penalty != 0.0:
				crowd_cost[cell] = penalty
	# Exact task coordinates can fall in a walkable cell but too close to a wall/solid for a
	# sailor's body radius. Use the centre of the nearest safe cell as the approach point then.
	var goal_is_reachable: bool = point_safe(b) and nav.has(_cell(b)) and comp.get(_cell(b), -2) == start_component
	var goal: Vector2 = b if (goal_is_reachable and t == requested_t) else _centre(t)
	if s == t:
		return [goal]
	var best: Dictionary = {s: 0.0}
	var came: Dictionary = {}
	var frontier: Array = []
	_heap_push(frontier, [Vector2(s - t).length(), 0.0, s])
	while not frontier.is_empty():
		var top: Array = _heap_pop(frontier)
		var queued_g: float = top[1]
		var cur: Vector2i = top[2]
		# A cell can be discovered several times; do not expand stale, more expensive entries.
		if queued_g > float(best.get(cur, INF)) + 1e-9:
			continue
		if cur == t:
			break
		for d in NEIGH:
			var nb: Vector2i = cur + d
			if not nav.has(nb):
				continue
			if d.x != 0 and d.y != 0 and (not nav.has(Vector2i(cur.x + d.x, cur.y)) or not nav.has(Vector2i(cur.x, cur.y + d.y))):
				continue
			var step_len: float = 1.414 if (d.x != 0 and d.y != 0) else 1.0
			var ng: float = float(best[cur]) + step_len * float(nav[nb]) + float(crowd_cost.get(nb, 0.0))
			if ng < float(best.get(nb, 1e18)):
				best[nb] = ng
				came[nb] = cur
				var heuristic: float = Vector2(nb - t).length()
				_heap_push(frontier, [ng + heuristic, ng, nb])
	if not came.has(t):
		return []
	var cells: Array = []
	var walk: Vector2i = t
	while walk != s:
		cells.append(_centre(walk))
		walk = came[walk]
	cells.reverse()
	# Include the real goal in the string-pull checks.
	var pts: Array = [a]
	pts.append_array(cells)
	pts.append(goal)
	var out: Array = []
	var i := 0
	while i < pts.size() - 1:          # skip waypoints only when the whole segment is clear
		var j: int = pts.size() - 1
		while j > i + 1 and not _line_ok(pts[i], pts[j], obstacles):
			j -= 1
		out.append(pts[j])
		i = j
	return out


func collide(pos_in: Vector2, vel_in: Vector2, r: float) -> Array:
	## Push a body of radius r out of walls, solids and the post. Returns [pos, vel].
	var pos: Vector2 = pos_in
	var vel: Vector2 = vel_in
	for seg in walls:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var c: Vector2 = Data.closest_on_seg(pos, a, b)
		var d: Vector2 = pos - c
		var dist: float = d.length()
		if dist < r:
			var n: Vector2
			if dist > 1e-6:
				n = d / dist
			elif c.length() > 1e-6:
				n = (-c).normalized()
			else:
				n = Vector2(1, 0)
			pos = c + n * r
			var vn: float = vel.dot(n)
			if vn < 0.0:
				vel -= n * vn
	for solid in solids:
		var rx: float = solid.position.x
		var ry: float = solid.position.y
		var rw: float = solid.size.x
		var rh: float = solid.size.y
		var cx: float = clampf(pos.x, rx, rx + rw)
		var cy: float = clampf(pos.y, ry, ry + rh)
		var d: Vector2 = pos - Vector2(cx, cy)
		var dist: float = d.length()
		if dist < r:
			var n: Vector2
			if dist > 1e-6:
				n = d / dist
				pos = Vector2(cx, cy) + n * r
			else:
				# centre inside the box: push out through the nearest side
				var opts: Array = [[pos.x - rx, Vector2(-1, 0)], [rx + rw - pos.x, Vector2(1, 0)],
						[pos.y - ry, Vector2(0, -1)], [ry + rh - pos.y, Vector2(0, 1)]]
				var best_dd := INF
				n = Vector2.ZERO
				for o in opts:
					if float(o[0]) < best_dd:
						best_dd = float(o[0])
						n = o[1]
				pos = pos + n * (best_dd + r)
			var vn2: float = vel.dot(n)
			if vn2 < 0.0:
				vel -= n * vn2
	if post != null:
		var dp: Vector2 = pos - post
		if dp.length() < r + 9.0:
			var np: Vector2 = dp.normalized() if dp.length() > 1e-6 else Vector2(1, 0)
			pos = post + np * (r + 9.0)
	return [pos, vel]


# --- binary min-heap ordered like Python's heapq on (f, g, cell) tuples.

static func _entry_less(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	var ca: Vector2i = a[2]
	var cb: Vector2i = b[2]
	if ca.x != cb.x:
		return ca.x < cb.x
	return ca.y < cb.y


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i: int = h.size() - 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if _entry_less(h[i], h[parent]):
			var tmp = h[i]
			h[i] = h[parent]
			h[parent] = tmp
			i = parent
		else:
			break


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		var n: int = h.size()
		while true:
			var l: int = 2 * i + 1
			var r: int = l + 1
			var m: int = i
			if l < n and _entry_less(h[l], h[m]):
				m = l
			if r < n and _entry_less(h[r], h[m]):
				m = r
			if m == i:
				break
			var tmp = h[i]
			h[i] = h[m]
			h[m] = tmp
			i = m
	return top
