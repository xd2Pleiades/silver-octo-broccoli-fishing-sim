class_name NavMap
extends RefCounted
## One level's walkable space: a coarse grid of safe cells searched with A*, plus wall and solid
## collision. Port of class NavMap in fishing_sim/core/game.py (lines 746-870 and 871-984).
## `walls` and `open_edges` are Arrays of [Vector2, Vector2] segments. `solids` is an Array of Rect2.
## `inside` is a Callable(Vector2) -> bool. `post` is a Vector2 or null.
##
## Speed: cells live in packed arrays indexed by idx = li * gh + lj, where (li, lj) is the local
## grid cell. Because i is the major key, idx order equals the (i, j) tuple order Python uses for
## heap ties. Each cell's legal neighbours (walkable, and the diagonal rule) are worked out once in
## `adj`, so the A* loop does array reads only. Routes are the same as the Dictionary version;
## only the data layout and the loop structure changed.

const NAV := 12.0
const DI = [1, -1, 0, 0, 1, 1, -1, -1]
const DJ = [0, 0, 1, -1, 1, -1, 1, -1]
const STEP = [1.0, 1.0, 1.0, 1.0, 1.414, 1.414, 1.414, 1.414]

var walls: Array = []
var solids: Array = []
var post = null
var inside: Callable
var clear: float = 0.0
var i0: int = 0                     # global cell index of local li = 0
var j0: int = 0
var gw: int = 0                     # grid size in cells along i (x)
var gh: int = 0                     # grid size in cells along j (y)
var cost: PackedFloat64Array = PackedFloat64Array()   # step cost per idx; 0.0 = not walkable
var ctr: PackedVector2Array = PackedVector2Array()    # cell centre per idx
var comp: PackedInt32Array = PackedInt32Array()       # connected component per idx; 0 = none
var order: PackedInt32Array = PackedInt32Array()      # walkable cells in flood-fill order (Python comp insertion order)
var adj: PackedInt32Array = PackedInt32Array()        # idx * 8 + k -> neighbour idx, or -1 for no legal step
var n_walk: int = 0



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
	i0 = int(-L / 2.0 / c) - 1
	j0 = int(-B / 2.0 / c) - 1
	gw = (int(L / 2.0 / c) + 2) - i0
	gh = (int(B / 2.0 / c) + 2) - j0
	var n: int = gw * gh
	cost.resize(n)
	cost.fill(0.0)
	ctr.resize(n)
	comp.resize(n)
	comp.fill(0)
	for li in range(gw):
		for lj in range(gh):
			var idx: int = li * gh + lj
			var p: Vector2 = _centre_global(i0 + li, j0 + lj)
			ctr[idx] = p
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
			cost[idx] = 1.0 + scrape_cost + edge_cost
			n_walk += 1
	_label()
	_build_adj()


static func rect_walls(r: Rect2) -> Array:
	var c: Array = [r.position, r.position + Vector2(r.size.x, 0.0), r.end, r.position + Vector2(0.0, r.size.y)]
	var out: Array = []
	for i in range(4):
		out.append([c[i], c[(i + 1) % 4]])
	return out


func _label() -> void:
	## Flood-fill the walkable grid so level links can route across connected spaces.
	var n: int = cost.size()
	var n_comp := 0
	for start in range(n):
		if cost[start] == 0.0 or comp[start] != 0:
			continue
		n_comp += 1
		var stack: Array = [start]
		comp[start] = n_comp
		order.append(start)
		while not stack.is_empty():
			var cur: int = stack.pop_back()
			var li: int = cur / gh
			var lj: int = cur % gh
			for k in range(8):
				var di: int = DI[k]
				var dj: int = DJ[k]
				var nb: int = _idx(li + di, lj + dj)
				if nb < 0 or cost[nb] == 0.0 or comp[nb] != 0:
					continue
				if di != 0 and dj != 0 and (not _walk(li + di, lj) or not _walk(li, lj + dj)):
					continue
				comp[nb] = n_comp
				order.append(nb)
				stack.append(nb)


func _build_adj() -> void:
	## Legal steps out of each walkable cell: the neighbour must be walkable, and a diagonal
	## step needs both orthogonal cells walkable too. This depends only on the static map.
	var n: int = cost.size()
	adj.resize(n * 8)
	adj.fill(-1)
	for idx in range(n):
		if cost[idx] == 0.0:
			continue
		var li: int = idx / gh
		var lj: int = idx % gh
		for k in range(8):
			var di: int = DI[k]
			var dj: int = DJ[k]
			var nb: int = _idx(li + di, lj + dj)
			if nb < 0 or cost[nb] == 0.0:
				continue
			if di != 0 and dj != 0 and (not _walk(li + di, lj) or not _walk(li, lj + dj)):
				continue
			adj[idx * 8 + k] = nb


func connected(a: Vector2, b: Vector2) -> bool:
	if n_walk == 0:
		return false
	return comp[_nearest_idx(a)] == comp[_nearest_idx(b)]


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


func _centre_global(gi: int, gj: int) -> Vector2:
	return Vector2((gi + 0.5) * NAV, (gj + 0.5) * NAV)


func _idx(li: int, lj: int) -> int:
	## Index of local cell (li, lj), or -1 when outside the grid.
	if li < 0 or li >= gw or lj < 0 or lj >= gh:
		return -1
	return li * gh + lj


func _walk(li: int, lj: int) -> bool:
	var idx: int = _idx(li, lj)
	return idx >= 0 and cost[idx] != 0.0


func _local_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / NAV) - i0, floori(p.y / NAV) - j0)


func _point_idx(p: Vector2) -> int:
	## Index of the walkable cell containing p, or -1.
	var lc: Vector2i = _local_of(p)
	var idx: int = _idx(lc.x, lc.y)
	if idx < 0 or cost[idx] == 0.0:
		return -1
	return idx


func _nearest_idx(p: Vector2) -> int:
	var idx: int = _point_idx(p)
	if idx >= 0:
		return idx
	var best := -1
	var best_d := INF
	for k in range(cost.size()):
		if cost[k] == 0.0:
			continue
		var d: float = (ctr[k] - p).length_squared()
		if d < best_d:
			best_d = d
			best = k
	return best


func nearest_cell(p: Vector2) -> Vector2i:
	## Global cell (i, j) of the walkable cell nearest to p.
	var idx: int = _nearest_idx(p)
	return Vector2i(i0 + idx / gh, j0 + idx % gh)


func point_safe(point: Vector2) -> bool:
	## Check a target point itself, not only the centre of its grid cell.
	var p := point
	if n_walk == 0 or _point_idx(p) < 0 or not inside.call(p):
		return false
	for seg in walls:
		if p.distance_to(Data.closest_on_seg(p, seg[0], seg[1])) < clear:
			return false
	for solid in solids:
		if _rect_dist(p, solid) < clear:
			return false
	return not (post != null and p.distance_to(post) < clear + 9.0)


func _cost_at(p: Vector2) -> float:
	## Step cost of the cell holding p, or 0.0 when p is not on a walkable cell.
	var li: int = floori(p.x / NAV) - i0
	var lj: int = floori(p.y / NAV) - j0
	if li < 0 or li >= gw or lj < 0 or lj >= gh:
		return 0.0
	return cost[li * gh + lj]


func _line_ok(a: Vector2, b: Vector2, obstacles: Array) -> bool:
	var ca: float = _cost_at(a)
	var cb: float = _cost_at(b)
	if ca == 0.0:
		ca = 1.0
	if cb == 0.0:
		cb = 1.0
	var limit: float = maxf(1.5, maxf(ca, cb))
	var n: int = maxi(1, int(a.distance_to(b) / 8.0))
	var has_obs: bool = not obstacles.is_empty()
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var p: Vector2 = a.lerp(b, t)
		var li: int = floori(p.x / NAV) - i0
		var lj: int = floori(p.y / NAV) - j0
		if li < 0 or li >= gw or lj < 0 or lj >= gh:
			return false
		var c: float = cost[li * gh + lj]
		if c == 0.0 or c > limit:
			return false
		# String-pulling must not erase a crowd-aware detour through another sailor.
		# Ignore the very first/final stretch so an already-nearby coworker or the
		# intended endpoint doesn't make every short approach impossible.
		if has_obs and p.distance_to(a) > 30.0 and p.distance_to(b) > 42.0:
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
	if n_walk == 0:
		return [b]
	var n: int = cost.size()
	var s: int = _nearest_idx(a)
	var requested_t: int = _nearest_idx(b)
	var start_component: int = comp[s]
	var t: int = requested_t
	# A target can land just beyond a bulkhead or in a bow cell excluded by hull clearance.
	# Select the nearest cell in the sailor's actual connected component instead.
	if comp[requested_t] != start_component:
		var best_cell := -1
		var best_d := INF
		# Python scans comp.items(), which is in flood-fill order, so ties go to the earlier cell.
		for k in order:
			if comp[k] == start_component:
				var d: float = (ctr[k] - b).length_squared()
				if d < best_d:
					best_d = d
					best_cell = k
		if best_cell >= 0:
			t = best_cell
	# Strongest penalty in another sailor's personal space, fading smoothly. Only walkable cells
	# inside an obstacle's radius get a penalty, summed in obstacle order as before.
	var crowd := PackedFloat64Array()
	crowd.resize(n)
	crowd.fill(0.0)
	for ob in obstacles:
		var op: Vector2 = ob[0]
		var radius: float = ob[1]
		var lo: Vector2i = _local_of(op - Vector2(radius, radius))
		var hi: Vector2i = _local_of(op + Vector2(radius, radius))
		for li in range(maxi(lo.x - 1, 0), mini(hi.x + 2, gw)):
			for lj in range(maxi(lo.y - 1, 0), mini(hi.y + 2, gh)):
				var idx: int = li * gh + lj
				if cost[idx] == 0.0:
					continue
				var d: float = op.distance_to(ctr[idx])
				if d < radius:
					var k: float = 1.0 - d / radius
					crowd[idx] += 18.0 * k * k
	# Exact task coordinates can fall in a walkable cell but too close to a wall/solid for a
	# sailor's body radius. Use the centre of the nearest safe cell as the final approach point.
	var goal_is_reachable: bool = point_safe(b) and _point_idx(b) >= 0 and comp[_point_idx(b)] == start_component
	var goal: Vector2 = b if (goal_is_reachable and t == requested_t) else ctr[t]
	if s == t:
		return [goal]
	var ti: int = t / gh
	var tj: int = t % gh
	var best := PackedFloat64Array()
	best.resize(n)
	best.fill(INF)
	var came := PackedInt32Array()
	came.resize(n)
	came.fill(-1)
	best[s] = 0.0
	# Local binary heap on (f, g, idx). Kept inline: calls and member access cost too much per step.
	var hf := PackedFloat64Array()
	var hg := PackedFloat64Array()
	var hi := PackedInt32Array()
	hf.resize(256)
	hg.resize(256)
	hi.resize(256)
	var hn := 0
	# push start
	hf[0] = Vector2(s / gh - ti, s % gh - tj).length()
	hg[0] = 0.0
	hi[0] = s
	hn = 1
	while hn > 0:
		# pop the smallest entry
		var cur: int = hi[0]
		var queued_g: float = hg[0]
		hn -= 1
		if hn > 0:
			var lf: float = hf[hn]
			var lg: float = hg[hn]
			var lc: int = hi[hn]
			var hole := 0
			while true:
				var l: int = 2 * hole + 1
				if l >= hn:
					break
				var m: int = l
				var r: int = l + 1
				if r < hn and (hf[r] < hf[l] or (hf[r] == hf[l] and (hg[r] < hg[l] or (hg[r] == hg[l] and hi[r] < hi[l])))):
					m = r
				if hf[m] < lf or (hf[m] == lf and (hg[m] < lg or (hg[m] == lg and hi[m] < lc))):
					hf[hole] = hf[m]
					hg[hole] = hg[m]
					hi[hole] = hi[m]
					hole = m
				else:
					break
			hf[hole] = lf
			hg[hole] = lg
			hi[hole] = lc
		# A cell can be discovered several times; do not expand stale, more expensive entries.
		if queued_g > best[cur] + 1e-9:
			continue
		if cur == t:
			break
		var base: int = cur * 8
		var bc: float = best[cur]
		for k in range(8):
			var nb: int = adj[base + k]
			if nb < 0:
				continue
			var ng: float = bc + STEP[k] * cost[nb] + crowd[nb]
			if ng < best[nb]:
				best[nb] = ng
				came[nb] = cur
				var dx: int = nb / gh - ti
				var dy: int = nb % gh - tj
				var nf: float = ng + Vector2(dx, dy).length()
				if hn >= hf.size():
					hf.resize(hf.size() * 2)
					hg.resize(hg.size() * 2)
					hi.resize(hi.size() * 2)
				var pos_i: int = hn
				hn += 1
				while pos_i > 0:
					var par: int = (pos_i - 1) >> 1
					var pf: float = hf[par]
					if nf < pf or (nf == pf and (ng < hg[par] or (ng == hg[par] and nb < hi[par]))):
						hf[pos_i] = pf
						hg[pos_i] = hg[par]
						hi[pos_i] = hi[par]
						pos_i = par
					else:
						break
				hf[pos_i] = nf
				hg[pos_i] = ng
				hi[pos_i] = nb
	if came[t] == -1:
		return []
	var cells: Array = []
	var walk: int = t
	while walk != s:
		cells.append(ctr[walk])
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
