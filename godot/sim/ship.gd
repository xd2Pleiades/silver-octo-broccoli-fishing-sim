class_name Ship
extends RefCounted
## Deck geometry, walking routes, hatches, washes and the water state. Port of class Ship in
## fishing_sim/core/game.py (lines 1019-1563 plus Link, Wash and rect_walls). Drawing is left out,
## and so are the drawing caches built by _build_art. Deck coordinates: origin at the ship's centre,
## bow toward +x, starboard +y. Names are the Python names.

const LINK_REACH := 45.0       # how close to a ladder or hatch a sailor must be to climb it by hand
const STATION_HIT_R := 22.0    # deck units: how close a right-click must be to count as "on" a station


class Link:
	## A way between two levels: a ladder or a hatch with a spot to stand on each side.
	var name: String = ""
	var kind: String = ""
	var ends: Dictionary = {}

	func _init(p_name: String, p_kind: String, la: int, pa: Vector2, lb: int, pb: Vector2) -> void:
		name = p_name
		kind = p_kind
		ends = {la: pa, lb: pb}

	func pos(level: int) -> Vector2:
		return ends[level]

	func other(level: int) -> int:
		for l in ends.keys():
			if l != level:
				return l
		return level


class Wash:
	## A wave breaking over the rail: a sheet of green water that sweeps across the deck and drains.
	var side: String = ""
	var cx: float = 0.0
	var width: float = 0.0
	var depth: float = 0.0
	var dir: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var life: float = 3.4

	func _init(p_side: String, p_cx: float, p_width: float, p_depth: float) -> void:
		side = p_side
		cx = p_cx
		width = p_width
		depth = p_depth
		match side:
			"stbd":
				dir = Vector2(0, -1)
			"port":
				dir = Vector2(0, 1)
			"bow":
				dir = Vector2(-1, 0)
			_:
				dir = Vector2(1, 0)

	func strength() -> float:
		return clampf(age / 0.15, 0.0, 1.0) * exp(-0.9 * maxf(age - 0.5, 0.0))

	func rect(ship) -> Rect2:
		var L: float = ship.length
		var B: float = ship.beam
		var f: float = minf(depth, 420.0 * age)
		if side == "stbd":
			return Rect2(cx - width / 2.0, B / 2.0 - f, width, f)
		if side == "port":
			return Rect2(cx - width / 2.0, -B / 2.0, width, f)
		if side == "bow":
			return Rect2(L / 2.0 - f, -width / 2.0, f, width)
		return Rect2(-L / 2.0, -width / 2.0, f, width)

	func front(ship) -> Array:
		var r: Rect2 = rect(ship)
		var x: float = r.position.x
		var y: float = r.position.y
		var w: float = r.size.x
		var h: float = r.size.y
		match side:
			"stbd":
				return [Vector2(x, y), Vector2(x + w, y)]
			"port":
				return [Vector2(x, y + h), Vector2(x + w, y + h)]
			"bow":
				return [Vector2(x, y), Vector2(x, y + h)]
			_:
				return [Vector2(x + w, y), Vector2(x + w, y + h)]

	func contains(ship, p: Vector2) -> bool:
		return Data.rect_has(rect(ship), p)


# --- state ----------------------------------------------------------------------------------
var length: float = 1650.0
var beam: float = 420.0
var slope: Vector2 = Vector2.ZERO
var wet: float = 0.0            # damp deck
var flood: float = 0.0          # standing water on deck
var engine_flood: float = 0.0   # bilge water in the engine room
var hold_flood: float = 0.0     # water in the ice hold
var bucket_count: int = 4
var washes: Array = []
var spray: Array = []           # [pos, vel, age, life]
var deck_foam: Array = []       # [pos, vel, age, life, ln, wd]
var last_flood_report = null
# Owned by FloodingModel (see FloodingModel.attach):
var list_lat: float = 0.0
var list_trim: float = 0.0
var freeboard_factor: float = 1.0
var pump_flow: float = 0.0
var flood_net: float = 0.0
var flood_state: String = "NORMAL"
var flood_taking_t: float = 0.0
var flood_calm_t: float = 0.0

var hull: PackedVector2Array = PackedVector2Array()
var hatch_states: Dictionary = {}
var walls: Array = []           # [a, b] hull segments that are solid
var open_edges: Array = []      # [a, b] hull segments that are open (hatches, stern)
var solids: Array = []          # Rect2
var planks: Array = []          # [x0, x1, y]
var below_walls: Array = []     # [a, b] lower-deck walls, including bulkheads
var below_solids: Array = []    # Rect2
var maps: Dictionary = {}       # Data level -> NavMap
var nav: PackedFloat64Array = PackedFloat64Array()   # main deck step costs (0.0 = blocked), as Python Ship.nav
var wheelhouse_floor: Rect2 = Rect2()

var wheelhouse: Rect2 = Rect2()
var wheelhouse_stations: Dictionary = {}   # name -> Vector2
var hauler: Rect2 = Rect2()
var lifeboat: Rect2 = Rect2()
var bait_boxes: Array = []      # Rect2
var hatches: Array = []         # Rect2
var table: Rect2 = Rect2()
var engine_hatch: Rect2 = Rect2()
var hose_station: Vector2 = Vector2.ZERO
var post: Vector2 = Vector2.ZERO
var openings: Array = []        # Rect2
var markers: Dictionary = {}    # name -> Vector2
var bitts: Array = []           # Vector2
var anchor_pos: Vector2 = Vector2.ZERO
var roller: Rect2 = Rect2()
var marker_level: Dictionary = {}
var links: Array = []          # Link
var below_rooms: Array = []     # Rect2
var below_aft_stores: Rect2 = Rect2()
var crew_quarters: Rect2 = Rect2()
var below_forepeak: Rect2 = Rect2()
var below_casing: Rect2 = Rect2()
var bunks: Array = []           # Rect2
var bunk_centres: Array = []    # Vector2
var bunk_stands: Array = []     # Vector2
var below_generator: Rect2 = Rect2()
var below_switchboard: Rect2 = Rect2()
var ice_bins: Array = []        # Rect2
var stores_racks: Array = []    # Rect2
var companionway: Rect2 = Rect2()
var bulkheads: Array = []       # [x, door centre y or null, door width]
var steel: Array = []           # Rect2: bare steel that is slick when wet


func _init(p_length: float = 1650.0, p_beam: float = 420.0) -> void:
	length = p_length
	beam = p_beam
	FloodingModel.attach(self)           # list, freeboard, pump and flooding-state fields
	hull = PackedVector2Array()
	_build_hull()
	_layout()
	# Dogged-closed by default: the crew open these only when access or stowing fish requires it.
	hatch_states = {"engine": false, "hold_1": false, "hold_2": false}
	hold_flood = 0.0
	var n: int = hull.size()
	walls = []
	for i in range(n):
		if not is_open(i):
			walls.append([hull[i], hull[(i + 1) % n]])
	solids = [wheelhouse, hauler, lifeboat, table] + bait_boxes
	open_edges = []
	for i in range(n):
		if is_open(i):
			open_edges.append([hull[i], hull[(i + 1) % n]])
	_build_nav()
	planks = []
	var y: float = -beam * 0.5 + 8.0
	while y < beam * 0.5:
		for pair in _scan(y):
			planks.append([pair[0], pair[1], y])
		y += 18.0


func _rect(r: Array) -> Rect2:
	return Rect2(length * r[0], beam * r[1], length * r[2], beam * r[3])


static func _grow(r: Rect2, g: float) -> Rect2:
	return Rect2(r.position.x - g, r.position.y - g, r.size.x + 2.0 * g, r.size.y + 2.0 * g)


func _half_width(u: float) -> float:
	var w := 1.0
	if u < 0.15:
		w = lerpf(0.82, 1.0, Data.smooth(0.0, 0.15, u))
	elif u > 0.6:
		w = 1.0 - pow((u - 0.6) / 0.4, 1.8)
	return w * beam * 0.5


func _build_hull() -> void:
	var n := 28
	var top: Array = []
	for i in range(n + 1):
		var u: float = float(i) / float(n)
		top.append(Vector2(-length * 0.5 + u * length, _half_width(u)))
	var bottom: Array = []
	for i in range(n - 1, -1, -1):
		var u2: float = float(i) / float(n)
		bottom.append(Vector2(-length * 0.5 + u2 * length, -_half_width(u2)))
	# last edge (port stern -> starboard stern) is the open stern
	hull = PackedVector2Array(top + bottom)


func _layout() -> void:
	var L: float = length
	var B: float = beam
	var D: Dictionary = Data.LAYOUT

	wheelhouse = _rect(D["wheelhouse"])
	wheelhouse_stations = {}
	var st: Dictionary = D["wheelhouse_stations"]
	for k in st.keys():
		wheelhouse_stations[k] = Vector2(L * st[k][0], B * st[k][1])
	hauler = _rect(D["hauler"])
	lifeboat = _rect(D["lifeboat"])
	bait_boxes = []
	for r in D["bait_boxes"]:
		bait_boxes.append(_rect(r))
	hatches = []
	for r in D["hatches"]:
		hatches.append(_rect(r))
	table = _rect(D["table"])
	engine_hatch = _rect(D["engine_hatch"])
	hose_station = Vector2(L * D["hose_station"][0], B * D["hose_station"][1])
	post = Vector2(L * D["post"][0], B * D["post"][1])
	openings = []
	for r in D["openings"]:
		openings.append(_rect(r))
	markers = {}
	var mk: Dictionary = D["markers"]
	for k in mk.keys():
		var m: Array = mk[k]
		markers[k] = Vector2(L * m[0] + m[2], B * m[1] + m[3])
	var fp: Dictionary = D["forepeak"]
	bitts = []
	for xy in fp["bitts"]:
		bitts.append(Vector2(L * xy[0], B * xy[1]))
	anchor_pos = Vector2(L * fp["anchor"][0], B * fp["anchor"][1])
	roller = Rect2(-L * 0.5 - 4.0, -B * 0.10, 10.0, B * 0.2)
	marker_level = D["marker_levels"].duplicate(true)
	links = []
	for entry in D["links"]:
		var a: Array = entry[3]
		var b: Array = entry[5]
		links.append(Link.new(entry[0], entry[1], int(entry[2]),
				Vector2(L * a[0] + a[2], B * a[1] + a[3]),
				int(entry[4]), Vector2(L * b[0] + b[2], B * b[1] + b[3])))
	var bl: Dictionary = D["below"]
	# Compartment rectangles drive rendering/work semantics. The navigation map below
	# adds the actual watertight bulkheads and door gaps, so rooms are distinct spaces.
	below_rooms = [_rect(bl["engine_room"]), _rect(bl["ice_hold"])]
	below_aft_stores = _rect(bl["aft_stores"])
	crew_quarters = _rect(bl["crew_quarters"])
	below_forepeak = _rect(bl["forepeak"])
	below_casing = _rect(bl["casing"])
	bunks = []
	for r in bl.get("bunks", []):
		bunks.append(_rect(r))
	bunk_centres = []
	for r in bunks:
		bunk_centres.append(Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5))
	bunk_stands = []
	for xy in bl.get("bunk_stands", []):
		bunk_stands.append(Vector2(L * xy[0], B * xy[1]))
	below_generator = _rect(bl["generator"])
	below_switchboard = _rect(bl["switchboard"])
	ice_bins = []
	for r in bl["ice_bins"]:
		ice_bins.append(_rect(r))
	stores_racks = []
	for r in bl["stores_racks"]:
		stores_racks.append(_rect(r))
	companionway = _rect(D["companionway"])
	# Athwartships bulkheads: (x, door centre y or None, door width). Each becomes real wall
	# segments in the lower nav map, with a gap where there is a door.
	bulkheads = []
	for bk in bl["bulkheads"]:
		var dy = bk[1]
		bulkheads.append([L * bk[0], null if dy == null else B * dy, bk[2]])
	# Bunks and machinery are solid to walking crew.
	below_solids = [below_casing, below_generator, below_switchboard] + ice_bins + stores_racks + bunks
	# bare steel standing proud of the planking: slick when wet (hatch coamings, engine casing, roller, hauler base)
	steel = []
	for r in hatches:
		steel.append(_grow(r, 5.0))
	steel.append(_grow(engine_hatch, 5.0))
	steel.append(_grow(roller, 22.0))
	steel.append(_grow(hauler, 12.0))


func steel_grip(p: Vector2) -> float:
	## Footing at p: planks grip; wet steel does not.
	for r in steel:
		if Data.rect_has(r, p):
			return 1.0 - 0.55 * clampf(wet + flood, 0.0, 1.0)
	return 1.0


# --- walking routes: every level has its own map; links join them

func _build_nav() -> void:
	var L: float = length
	var B: float = beam
	var hull_ref: PackedVector2Array = hull
	var main_map := NavMap.new(Vector2(L, B), func(p: Vector2) -> bool: return Data.in_poly(p, hull_ref),
			walls, solids, 19.0, post, open_edges)
	var wx: float = wheelhouse.position.x
	var wy: float = wheelhouse.position.y
	var ww: float = wheelhouse.size.x
	var wh: float = wheelhouse.size.y
	var wh_floor := Rect2(wx + 3.0, wy + 3.0, ww - 6.0, wh - 6.0)
	# The lower deck uses the inboard hull footprint, with watertight bulkheads forming real
	# compartment boundaries. Door gaps and each room's own ladder are the only intended routes.
	var lower_walls: Array = []
	var n: int = hull.size()
	for i in range(n):
		lower_walls.append([hull[i], hull[(i + 1) % n]])
	var reach: float = B * 0.5 + 40.0
	for bk in bulkheads:
		var bx: float = bk[0]
		var door_y = bk[1]
		var door_w: float = bk[2]
		if door_y == null:
			lower_walls.append([Vector2(bx, -reach), Vector2(bx, reach)])
		else:
			lower_walls.append([Vector2(bx, -reach), Vector2(bx, float(door_y) - door_w * 0.5)])
			lower_walls.append([Vector2(bx, float(door_y) + door_w * 0.5), Vector2(bx, reach)])
	below_walls = lower_walls
	var below_inside: Callable = func(p: Vector2) -> bool:
		return Data.in_poly(p, hull_ref) and (-L * 0.47 < p.x and p.x < L * 0.47)
	var in_floor: Callable = func(p: Vector2) -> bool:
		return Data.rect_has(wh_floor, p)
	maps = {
		Data.MAIN: main_map,
		Data.WHEELHOUSE: NavMap.new(Vector2(L, B), in_floor, NavMap.rect_walls(wh_floor), [], 17.0),
		Data.BELOW: NavMap.new(Vector2(L, B), below_inside, below_walls, below_solids, 17.0),
	}
	wheelhouse_floor = wh_floor
	nav = main_map.cost


func find_path(a: Vector2, b: Vector2, level: int = Data.MAIN, obstacles: Array = []) -> Array:
	return maps[level].find_path(a, b, obstacles)


func station_at(p: Vector2, radius = null):
	## [name, pos] of the wheelhouse station within `radius` of p, or null.
	var r: float = STATION_HIT_R if radius == null else float(radius)
	var best = null
	for name in wheelhouse_stations.keys():
		var pos: Vector2 = wheelhouse_stations[name]
		var d: float = pos.distance_to(p)
		if d <= r and (best == null or d < best[2]):
			best = [name, pos, d]
	if best == null:
		return null
	return [best[0], best[1]]


func wheelhouse_floor_point(p: Vector2) -> Vector2:
	## p clamped into the walkable wheelhouse floor, inset by the nav clearance.
	var fx: float = wheelhouse_floor.position.x
	var fy: float = wheelhouse_floor.position.y
	var fw: float = wheelhouse_floor.size.x
	var fh: float = wheelhouse_floor.size.y
	var m := 18.0
	return Vector2(clampf(p.x, fx + m, fx + fw - m), clampf(p.y, fy + m, fy + fh - m))


func wheelhouse_entry_space(goal_in: Vector2, sailor) -> bool:
	## Check that the wheelhouse landing is valid and not actively obstructed. Only a sailor
	## physically using or standing in the doorway reserves it.
	var goal: Vector2 = goal_in
	if not Data.rect_has(wheelhouse_floor, goal):
		return false
	var nav_wh: NavMap = maps[Data.WHEELHOUSE]
	var entry_link = null
	for lk in links:
		if lk.ends.has(Data.MAIN) and lk.ends.has(Data.WHEELHOUSE):
			entry_link = lk
			break
	if entry_link == null:
		return false
	var entry: Vector2 = entry_link.pos(Data.WHEELHOUSE)
	if not nav_wh.connected(entry, goal):
		return false

	var door_clearance := 27.0
	for other in sailor.g.sailors:
		if other == sailor or other.mode == Data.DEAD or other.mode == Data.SWIMMING:
			continue
		var occupied: Array = []
		if other.ladder != null:
			var lk2 = other.ladder.get("link")
			if lk2 != null and lk2.ends.has(Data.WHEELHOUSE):
				occupied.append(lk2.pos(Data.WHEELHOUSE))
		elif other.mode == Data.ABOARD and other.level == Data.WHEELHOUSE:
			occupied.append(Vector2(other.pos))
		for point in occupied:
			if point.distance_to(entry) < door_clearance:
				return false
	return true


static func hatch_key_for_link(link):
	## The hatch state controlling a physical hatch link, or null for an open stair/wall.
	if link.name == "engine ladder" or link.name == "engine-room companionway":
		return "engine"
	if link.name == "hold ladder":
		# The ladder is physically aligned with the aft of the two hold covers.
		return "hold_1"
	return null


func hatch_is_open(key: String) -> bool:
	return bool(hatch_states.get(key, false))


func hatch_interaction_points(level: int) -> Array:
	## Accessible handles for the engine and hold hatch covers on the currently viewed level.
	var points: Array = []
	if level == Data.MAIN:
		points.append(["engine", "engine-room hatch", engine_hatch.position + engine_hatch.size * 0.5])
		for i in range(hatches.size()):
			var r: Rect2 = hatches[i]
			points.append(["hold_%d" % (i + 1), "ice-hold hatch %d" % (i + 1), r.position + r.size * 0.5])
	elif level == Data.WHEELHOUSE:
		# The companionway to the forward cabin is a passage, not the engine-room cover.
		pass
	else:
		# At the lower end, each compartment has its own hatch landing; the two hold covers
		# are also independently serviceable from inside the ice room.
		for lk in links:
			var key = hatch_key_for_link(lk)
			if key != null and lk.ends.has(level):
				var label: String = "engine-room hatch" if key == "engine" else "ice-hold hatch 2"
				points.append([key, label, lk.pos(level)])
		for i in range(hatches.size()):
			var r2: Rect2 = hatches[i]
			points.append(["hold_%d" % (i + 1), "ice-hold hatch %d" % (i + 1), r2.position + r2.size * 0.5])
	return points


func next_link(la: int, lb: int, pos: Vector2, goal: Vector2):
	## The first ladder or hatch to take to get from (level la, pos) to (level lb, goal), or null.
	## A tiny graph search: levels are nodes, links are edges, walking to a link costs its distance.
	var best: Array = [1e18, null]
	_next_link_go(lb, goal, best, la, pos, 0.0, null, {})
	return best[1]


func _next_link_go(lb: int, goal: Vector2, best: Array, level: int, p: Vector2, cost: float, first, used: Dictionary) -> void:
	if level == lb and maps[level].connected(p, goal):
		var tot: float = cost + p.distance_to(goal)
		if tot < float(best[0]):
			best[0] = tot
			best[1] = first
	for lk in links:
		if not lk.ends.has(level) or used.has(lk.name):
			continue
		if not maps[level].connected(p, lk.pos(level)):      # a bulkhead between him and that ladder
			continue
		var o: int = lk.other(level)
		var nu: Dictionary = used.duplicate()
		nu[lk.name] = true
		var nf = first if first != null else lk
		_next_link_go(lb, goal, best, o, lk.pos(o), cost + p.distance_to(lk.pos(level)) + 60.0, nf, nu)


func link_near(level: int, pos: Vector2, direction: int):
	## The ladder or hatch within reach that leads one level up (direction +1) or down (-1), or null.
	var best = null
	var bd: float = LINK_REACH
	for lk in links:
		if not lk.ends.has(level):
			continue
		var o: int = lk.other(level)
		if (o - level) * direction <= 0:
			continue
		var d: float = pos.distance_to(lk.pos(level))
		if d <= bd:
			best = lk
			bd = d
	return best


func hull_frame(p: Vector2) -> Array:
	## Nearest bit of rail to p: [point, along-the-rail direction, inward direction].
	var best := Vector2.ZERO
	var best_d := 1e18
	var best_i := 0
	var n: int = hull.size()
	for i in range(n):
		var c: Vector2 = Data.closest_on_seg(p, hull[i], hull[(i + 1) % n])
		var d: float = p.distance_to(c)
		if d < best_d:
			best = c
			best_d = d
			best_i = i
	var ab: Vector2 = hull[(best_i + 1) % n] - hull[best_i]
	var tangent: Vector2 = ab.normalized() if ab.length() > 0.0 else Vector2(1, 0)
	var inward: Vector2 = (-best).normalized() if best.length() > 0.0 else Vector2(-1, 0)
	return [best, tangent, inward]


# --- water ----------------------------------------------------------------------------------

static func _opt(o, key: String, fallback):
	## getattr(o, key, fallback) for objects whose fields may be missing.
	var v = o.get(key)
	return fallback if v == null else v


func spawn_wash(side: String, intensity: float, g, cx = null) -> void:
	## Green water over a rail. `cx` is where along the ship it came aboard (null = random).
	var L: float = length
	var B: float = beam
	var w: Wash
	var ex: float
	var ey: float
	if side == "stbd" or side == "port":
		var cx_v: float = randf_range(-L * 0.32, L * 0.38) if cx == null else float(cx)
		cx_v = clampf(cx_v, -L * 0.34, L * 0.40)
		w = Wash.new(side, cx_v, randf_range(170.0, 260.0) + 120.0 * intensity, B * (0.34 + 0.46 * intensity))
		ex = w.cx
		ey = B / 2.0 if side == "stbd" else -B / 2.0
	else:
		w = Wash.new(side, 0.0, randf_range(120.0, 200.0) + 60.0 * intensity, L * (0.08 + 0.12 * intensity))
		ex = (L / 2.0 - 40.0) if side == "bow" else (-L / 2.0 + 5.0)
		ey = 0.0
	washes.append(w)
	if side == "stbd" and intensity > 0.6 and g.gaffs > 0 and randf() < 0.3:
		g.gaffs -= 1
		g.crew.say("The sea took a gaff over the rail! %d left." % g.gaffs)
	wet = minf(1.0, wet + 0.2 + 0.2 * intensity)
	FloodingModel.boarded(self, side, intensity)          # volume, list and freeboard feedback
	var along: Vector2 = Vector2(0, 1) if (side == "bow" or side == "stern") else Vector2(1, 0)
	for _i in range(26):                                  # spray
		var sp_pos: Vector2 = Vector2(ex, ey) + along * randf_range(-w.width / 2.0, w.width / 2.0)
		var sp_vel: Vector2 = w.dir * randf_range(120.0, 340.0) + along * randf_range(-40.0, 40.0)
		spray.append([sp_pos, sp_vel, 0.0, randf_range(0.5, 1.0)])
	for _i in range(int(8.0 + 14.0 * intensity)):         # foam streaks carried across the planking
		var fo_pos: Vector2 = Vector2(ex, ey) + along * randf_range(-w.width / 2.0, w.width / 2.0) + w.dir * randf_range(0.0, 36.0)
		var fo_vel: Vector2 = w.dir * randf_range(150.0, 400.0) * (0.6 + 0.6 * intensity)
		deck_foam.append([fo_pos, fo_vel, 0.0, randf_range(3.5, 8.5), randf_range(18.0, 64.0), randf_range(2.5, 6.5)])
	if deck_foam.size() > 110:
		deck_foam = deck_foam.slice(deck_foam.size() - 110)
	if intensity > 0.8 and float(g.time_since_wave_msg) > 20.0:
		var names := {"stbd": "starboard rail", "port": "port rail", "bow": "bow", "stern": "stern"}
		g.crew.say("A sea comes green over the %s!" % names[side])
		g.time_since_wave_msg = 0.0


func splash_out(strike: Dictionary) -> void:
	## Spray thrown up on the *outside* of the rail where a wave breaks against the hull.
	var e: float = strike["energy"]
	var nxv: float = strike["nx"]
	var nyv: float = strike["ny"]
	var n := Vector2(nxv, nyv)
	var t := Vector2(-nyv, nxv)
	var base: Vector2 = Vector2(float(strike["local_x"]), float(strike["local_y"])) + n * 6.0
	for _i in range(int(10.0 + 22.0 * e)):
		var vel: Vector2 = n * randf_range(60.0, 130.0 + 260.0 * e) + t * randf_range(-90.0, 90.0)
		spray.append([base + t * randf_range(-50.0, 50.0), vel, 0.0, randf_range(0.45, 0.95)])
	if spray.size() > 260:
		spray = spray.slice(spray.size() - 260)


func update_water(dt: float, g) -> void:
	var strength: float = g.world.waves.strength
	var sl: Vector2 = slope
	wet = maxf(wet - 0.02 * dt, 0.0)
	# Deck water drains through the scuppers inside FloodingModel.step below.
	# Bilge seepage is slow with the engine hatch dogged shut.
	var sea: float = clampf(strength, 0.0, 1.5)
	var engine_inflow: float = 0.00025 + 0.0010 * sea + 0.00025 * flood
	if hatch_is_open("engine"):
		engine_inflow += 0.0016 + 0.0060 * sea + 0.0040 * flood
	engine_flood = clampf(engine_flood + engine_inflow * dt, 0.0, 1.0)
	# Open hold covers admit a little wash water too.
	var open_hold_count := 0
	for key in ["hold_1", "hold_2"]:
		if hatch_is_open(key):
			open_hold_count += 1
	var hold_inflow: float = 0.00004 * sea
	if open_hold_count > 0:
		hold_inflow += float(open_hold_count) * (0.0008 + 0.0035 * sea + 0.0020 * flood)
	hold_flood = clampf(hold_flood + hold_inflow * dt, 0.0, 1.0)
	# Bilge pump is engine powered.
	var pump_power := 0.0
	if bool(_opt(g, "engine_ok", false)) and float(_opt(g, "fuel", 0.0)) > 0.0:
		pump_power = clampf(float(_opt(g, "engine_power", 0.0)), 0.0, 1.0)
	var hull_waves = _opt(g.world, "hull_waves", null)
	var immersion := 0.0
	if hull_waves != null:
		for v in hull_waves.immersion.values():
			immersion = maxf(immersion, float(v))
	last_flood_report = FloodingModel.step(self, dt, sea, sl.y, hatch_is_open("engine"),
			open_hold_count, pump_power, immersion)
	# Waves that actually reached the rail this step (detected by HullWaveInteraction).
	for st in _opt(g.world, "hull_strikes", []):
		if st["kind"] == "overtop":
			var zone: String = st["zone"]
			var cx = float(st["local_x"]) if (zone == "stbd" or zone == "port") else null
			spawn_wash(zone, float(st["energy"]), g, cx)
		else:
			splash_out(st)
	for w in washes:
		w.age += dt
	var keep_w: Array = []
	for w in washes:
		if w.age < w.life:
			keep_w.append(w)
	washes = keep_w
	for p in spray:
		p[0] += p[1] * dt
		p[1] *= exp(-2.5 * dt)
		p[2] += dt
	var keep_s: Array = []
	for p in spray:
		if p[2] < p[3]:
			keep_s.append(p)
	spray = keep_s
	for f in deck_foam:                                   # foam rides the sheet, then slows and fades
		f[0] += f[1] * dt
		f[1] *= exp(-1.7 * dt)
		f[2] += dt
	var keep_f: Array = []
	for f in deck_foam:
		if f[2] < f[3] and on_deck(f[0]):
			keep_f.append(f)
	deck_foam = keep_f


func wash_push(p: Vector2) -> Vector2:
	## Sum of the sweep of every wash covering point p (a vector, zero when dry).
	var push := Vector2.ZERO
	for w in washes:
		if w.contains(self, p):
			push += w.dir * w.strength()
	return push


# --- hull and deck shape --------------------------------------------------------------------

func _scan(y: float) -> Array:
	## Where the hull crosses the line y, as [x0, x1] pairs.
	return _spans(hull, 1, y)


func is_open(i: int) -> bool:
	if i == hull.size() - 1:
		return true
	var mid: Vector2 = (hull[i] + hull[i + 1]) * 0.5
	for r in openings:
		if Data.rect_has(r, mid):
			return true
	return false


func on_deck(p: Vector2) -> bool:
	return Data.in_poly(p, hull)


func nearest_hull_point(p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_d := 1e18
	var n: int = hull.size()
	for i in range(n):
		var c: Vector2 = Data.closest_on_seg(p, hull[i], hull[(i + 1) % n])
		var d: float = p.distance_to(c)
		if d < best_d:
			best = c
			best_d = d
	return best


func collide(pos: Vector2, vel: Vector2, r: float, level: int = Data.MAIN) -> Array:
	return maps[level].collide(pos, vel, r)


static func _inset_poly(points, d: float) -> Array:
	## A convex polygon moved inwards by d (mitred at the corners, with the mitre length capped).
	var n: int = points.size()
	var area := 0.0
	for i in range(n):
		var pa: Vector2 = points[i]
		var pb: Vector2 = points[(i + 1) % n]
		area += pa.x * pb.y - pb.x * pa.y
	var sgn: float = 1.0 if area > 0.0 else -1.0
	var out: Array = []
	for i in range(n):
		var p0: Vector2 = points[(i - 1 + n) % n]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[(i + 1) % n]
		var e1: Vector2 = p1 - p0
		var e2: Vector2 = p2 - p1
		if e1.length() < 1e-6 or e2.length() < 1e-6:
			out.append(p1)
			continue
		e1 = e1.normalized()
		e2 = e2.normalized()
		var n1: Vector2 = Vector2(-e1.y, e1.x) * sgn
		var n2: Vector2 = Vector2(-e2.y, e2.x) * sgn
		var bis: Vector2 = n1 + n2
		if bis.length() < 1e-6:
			out.append(p1 + n1 * d)
			continue
		bis = bis.normalized()
		out.append(p1 + bis * (d / maxf(0.35, bis.dot(n1))))
	return out


static func _clip_x(points, x0: float, x1: float) -> Array:
	## A convex polygon clipped to the vertical strip x0 <= x <= x1.
	var pts: Array = _clip_pass(Array(points), x0, true)
	if pts.is_empty():
		return []
	return _clip_pass(pts, x1, false)


static func _clip_pass(pts: Array, x: float, keep_min: bool) -> Array:
	## Keep p.x >= x (keep_min) or p.x <= x, cutting the edges that cross the line x.
	var out: Array = []
	var n: int = pts.size()
	for i in range(n):
		var a: Vector2 = pts[(i - 1 + n) % n]
		var b: Vector2 = pts[i]
		var ka: bool = (a.x >= x) if keep_min else (a.x <= x)
		var kb: bool = (b.x >= x) if keep_min else (b.x <= x)
		if kb:
			if not ka:
				out.append(_cut_at(a, b, x))
			out.append(b)
		elif ka:
			out.append(_cut_at(a, b, x))
	return out


static func _cut_at(a: Vector2, b: Vector2, x: float) -> Vector2:
	return Vector2(x, a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x))


static func _spans(points, axis: int, v: float) -> Array:
	## Where the line axis == v (axis 1: y == v, axis 0: x == v) crosses a polygon, as [lo, hi] pairs.
	var hits: Array = []
	var n: int = points.size()
	for i in range(n):
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		var pa: float = a.y if axis == 1 else a.x
		var pb: float = b.y if axis == 1 else b.x
		if (pa <= v and v < pb) or (pb <= v and v < pa):
			var qa: float = a.x if axis == 1 else a.y
			var qb: float = b.x if axis == 1 else b.y
			hits.append(qa + (v - pa) / (pb - pa) * (qb - qa))
	hits.sort()
	var out: Array = []
	for k in range(0, hits.size() - 1, 2):
		out.append([hits[k], hits[k + 1]])
	return out
