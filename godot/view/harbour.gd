class_name HarbourView
extends Node3D
## The 1962 Hakodate fishing harbour, built from code. View only: it reads the coast and never
## changes the simulation. World metres = design units * Data.WORLD_SCALE * Data.U.
## The coast is the land polygon of game.py (about line 2262), copied here in design units.
## Buildings keep real size; only their placement follows the coast.

const K := Data.WORLD_SCALE * Data.U          # metres per design unit (0.06)
const SEED := 1962
const QUAY_X0 := -35.0
const QUAY_X1 := 60.0
const QUAY_FACE_Z := -15.2                    # quay face, metres; the sea is at larger z
const QUAY_BACK_Z := -34.0
const QUAY_TOP := 1.4
const BERTH := Vector3(14.0, 0.0, -10.0)      # ship berth centre, metres (700, -500) sim units
const LH_POS := Vector3(90.0, 0.0, -19.8)     # breakwater sea end (1500, -330) design units
const BW_START := Vector3(60.0, 0.0, -30.0)   # breakwater root (1000, -500) design units
const HORIZON_FREE_M := 400.0                 # no drop within this camera-to-harbour distance
const HORIZON_R_M := 9800.0                   # drop = (d - 400)^2 / (2 * R)
const HORIZON_HIDE_M := 1900.0                # hidden beyond this distance

## Coast polyline in design units, from the land polygon in game.py (land[2:]), east to west.
const COAST_D := [
	Vector2(4000, -900), Vector2(2600, -850), Vector2(2100, -700), Vector2(1700, -640),
	Vector2(1300, -560), Vector2(1000, -500), Vector2(700, -430), Vector2(500, -390),
	Vector2(-100, -380), Vector2(-400, -420), Vector2(-800, -520), Vector2(-1400, -640),
	Vector2(-2200, -760), Vector2(-4000, -900),
]

## Inland distances (m) of the terrain grid, from below the waterline to 1050 m inland.
const DS := [-12.0, -8.0, -5.0, -3.0, -1.5, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.5, 7.0,
	9.0, 11.0, 14.0, 17.0, 21.0, 26.0, 32.0, 40.0, 50.0, 62.0, 76.0, 92.0, 112.0, 136.0, 165.0,
	200.0, 245.0, 300.0, 365.0, 440.0, 530.0, 640.0, 770.0, 920.0, 1050.0]

const WALL_COLS := [Color(0.62, 0.52, 0.40), Color(0.70, 0.62, 0.50), Color(0.52, 0.44, 0.34),
	Color(0.76, 0.73, 0.66), Color(0.45, 0.42, 0.40), Color(0.58, 0.46, 0.36)]
const ROOF_COLS := [Color(0.30, 0.31, 0.34), Color(0.22, 0.24, 0.27), Color(0.36, 0.30, 0.26),
	Color(0.27, 0.28, 0.25)]

var _night: float = 0.0
var _rng := RandomNumberGenerator.new()
var _occ: Array = []                  # Rect2 (x, inland distance): buildings, kept clear of trees
var _lights: Array = []               # OmniLight3D nodes (the real lights, 4 in total)
var _lh_light: OmniLight3D
var _lh_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _win_lit_mat: StandardMaterial3D
var _mat_vc: StandardMaterial3D
var _mat_water: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_rock: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_win_dark: StandardMaterial3D
var _mat_lines: StandardMaterial3D
var _rock_x: Array = []
var _rock_c: Array = []
var _pine_x: Array = []
var _pine_c: Array = []
var _wall_x: Array = []
var _wall_c: Array = []
var _roof_x: Array = []
var _roof_c: Array = []
var _ref: Vector3 = Vector3.ZERO
var _has_ref: bool = false


## Builds the whole harbour under this node. Calling it again rebuilds from scratch.
func build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_occ.clear()
	_lights.clear()
	_rock_x.clear()
	_rock_c.clear()
	_pine_x.clear()
	_pine_c.clear()
	_wall_x.clear()
	_wall_c.clear()
	_roof_x.clear()
	_roof_c.clear()
	_rng.seed = SEED
	_make_materials()
	_build_terrain()
	_build_water()

	var st := _begin()           # static, vertex coloured: quay, town, boats, lighthouse, shrine
	var st_lamp := _begin()      # street and market lamps (emissive)
	var st_lh := _begin()        # lighthouse lantern (emissive, blinks)
	var st_wl := _begin()        # lit windows (emissive)
	var st_wd := _begin()        # dark windows
	_peak_mesh()
	_quay(st, st_lamp)
	_quay_props(st, st_lamp)
	_town_specials(st, st_lamp, st_wl, st_wd)
	_houses(st, st_wl, st_wd)
	_shrine(st)
	_boatyard(st)
	_breakwater(st)
	_lighthouse(st, st_lh)
	_boats(st)
	_street_lamps(st, st_lamp)
	_pines_and_rocks()
	_commit(st, _mat_vc)
	_commit(st_lamp, _lamp_mat)
	_commit(st_lh, _lh_mat)
	_commit(st_wl, _win_lit_mat)
	_commit(st_wd, _mat_win_dark)
	_wires_and_poles()
	_multimesh(_box_mesh(), _wall_x, _wall_c, _mat_wall)
	_multimesh(_roof_mesh(), _roof_x, _roof_c, _mat_roof)
	_multimesh(_pine_mesh(), _pine_x, _pine_c, _mat_pine)
	_multimesh(_rock_mesh(), _rock_x, _rock_c, _mat_rock)
	set_night(_night)


## Coast line z (metres) at x metres. The land lies at smaller z.
func coast_z(x: float) -> float:
	var xd: float = x / K
	var n: int = COAST_D.size()
	if xd >= COAST_D[0].x:
		return COAST_D[0].y * K
	if xd <= COAST_D[n - 1].x:
		return COAST_D[n - 1].y * K
	for i in range(n - 1):
		var a: Vector2 = COAST_D[i]
		var b: Vector2 = COAST_D[i + 1]
		if b.x <= xd and xd <= a.x:
			return lerpf(a.y, b.y, (xd - a.x) / (b.x - a.x)) * K
	return COAST_D[n - 1].y * K


## Land goes below the horizon as the ship sails out. d is the camera-to-harbour distance in metres:
## the node sinks by (d - 400)^2 / (2 * 9800) inside 400 m it does not move, and beyond 1900 m it is
## hidden. The whole node sinks, so nothing is left floating above the sea.
func set_horizon(d: float) -> void:
	var over: float = maxf(0.0, d - HORIZON_FREE_M)
	position = Vector3(0.0, -over * over / (2.0 * HORIZON_R_M), 0.0)
	visible = d <= HORIZON_HIDE_M


## Lights and emissive parts. set_night(0) is day; 1 is full night.
func set_night(k: float) -> void:
	_night = clampf(k, 0.0, 1.0)
	if _win_lit_mat == null:
		return
	_win_lit_mat.emission_energy_multiplier = 1.4 * _night
	_lamp_mat.emission_energy_multiplier = 4.0 * _night
	for l in _lights:
		var ol: OmniLight3D = l
		ol.light_energy = 2.5 * _night
	_apply_lighthouse()


## One flash every 4 seconds, 0.4 s on. Call from _process with the elapsed time.
func lighthouse_blink(time: float) -> void:
	_blink_time = time
	_apply_lighthouse()


var _blink_time: float = 0.0


func _apply_lighthouse() -> void:
	if _lh_light == null:
		return
	var on: bool = fposmod(_blink_time, 4.0) < 0.4
	var e: float = 1.0 if on else 0.12
	_lh_mat.emission_energy_multiplier = (6.0 * e + 0.05) * _night
	_lh_light.light_energy = 14.0 * e * _night


# ---------------------------------------------------------------- terrain and coast

func _slope(x: float) -> float:
	return coast_z(x + 0.5) - coast_z(x - 0.5)


## Local frame on the coast at x: X along the shore, Z seaward, Y up (right-handed).
func _frame(x: float) -> Basis:
	var s: float = _slope(x)
	var xa := Vector3(1.0, 0.0, s).normalized()
	var za := Vector3(-s, 0.0, 1.0).normalized()
	return Basis(xa, Vector3.UP, za)


func _hash(ix: int, iy: int) -> float:
	var n: int = ix * 73856093 + iy * 19349663 + SEED * 83492791
	n = (n ^ (n >> 13)) * 1103515245
	return float((n >> 3) & 0xffffff) / 16777215.0


func _vnoise(x: float, y: float) -> float:
	var ix: int = floori(x)
	var iy: int = floori(y)
	var fx: float = x - ix
	var fy: float = y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash(ix, iy)
	var b: float = _hash(ix + 1, iy)
	var c: float = _hash(ix, iy + 1)
	var d: float = _hash(ix + 1, iy + 1)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


func _fbm(x: float, y: float) -> float:
	return 0.5 * _vnoise(x, y) + 0.3 * _vnoise(x * 2.0, y * 2.0) + 0.2 * _vnoise(x * 4.0, y * 4.0)


## Height (m) of the beach, town flat and paddies by inland distance d (m). d < 0 is the sea.
func _base_h(d: float) -> float:
	if d <= 0.0:
		return maxf(-6.0, -0.4 + d * 0.5)
	if d <= 2.5:
		return -0.4 + d * 0.6
	if d <= 12.0:
		return 1.1 + (d - 2.5) * 0.04
	return 1.5 + minf(d - 12.0, 28.0) * 0.06


func _hill_h(x: float, d: float) -> float:
	var n1: float = _fbm(x / 110.0, d / 110.0)
	var near: float = 55.0 * Data.smooth(30.0, 140.0, d) * (0.45 + 0.55 * n1) * (1.0 - Data.smooth(260.0, 420.0, d))
	var n2: float = _fbm(x / 200.0 + 7.1, d / 200.0 + 3.3)
	var ridge: float = 1.0 - absf(2.0 * n2 - 1.0)              # long irregular ridge with humps
	var far: float = minf(120.0, 170.0 * Data.smooth(300.0, 600.0, d) * ridge * ridge)
	var r: float = Vector2(x - 6.0, d - 68.0).length()       # the shrine rise
	var knoll: float = 9.0 * pow(clampf(1.0 - r / 22.0, 0.0, 1.0), 2.0)
	return near + far + knoll


## Ground height (m, y up, water at 0) at x metres and inland distance d metres.
## The land fades to the water near x = +-300 so there is no edge in view.
func _terrain_h(x: float, d: float) -> float:
	var land: float = _base_h(d) + _hill_h(x, d)
	return lerpf(-1.5, land, Data.smooth(310.0, 250.0, absf(x)))


func _ground_at(x: float, z: float) -> float:
	return _terrain_h(x, coast_z(x) - z)


func _terrain_col(x: float, d: float, h: float) -> Color:
	var c: Color
	if d < 2.5:
		c = Color(0.56, 0.52, 0.44).lerp(Color(0.42, 0.45, 0.30), clampf(d / 2.5, 0.0, 1.0) * 0.5)
	else:
		var n: float = _fbm(x / 7.0, d / 7.0)
		var patch: float = _vnoise(x / 45.0 + 3.0, d / 45.0 + 9.0)
		c = Color(0.27, 0.34, 0.20).lerp(Color(0.19, 0.27, 0.16), n * 0.7 + patch * 0.3)
		c = c.lerp(Color(0.36, 0.34, 0.22), Data.smooth(0.7, 0.9, _vnoise(x / 15.0 + 1.0, d / 15.0)) * 0.35)
		if x < -40.0 and d > 40.0 and d < 140.0 and h < 40.0:          # terraced paddies
			var wet: bool = fposmod(d, 6.0) < 2.5
			c = c.lerp(Color(0.48, 0.60, 0.36) if wet else Color(0.34, 0.46, 0.26), 0.8)
		if d > 14.0 and d < 34.0 and absf(x) < 60.0 and h < 6.0:       # the town's rice fields
			c = c.lerp(Color(0.60, 0.66, 0.35), 0.5)
		c = c.lerp(Color(0.13, 0.22, 0.15), Data.smooth(18.0, 55.0, h))     # dark forest on the ridges
		var steep: float = absf(_terrain_h(x, d + 1.5) - _terrain_h(x, d - 1.5)) / 3.0
		c = c.lerp(Color(0.42, 0.40, 0.36), Data.smooth(0.35, 0.8, steep))
	return c.lerp(Color(0.60, 0.68, 0.74), Data.smooth(230.0, 900.0, d) * 0.7)


func _build_terrain() -> void:
	var nx: int = 201
	var nd: int = DS.size()
	var pos: Array = []
	var cols: Array = []
	pos.resize(nx * nd)
	cols.resize(nx * nd)
	for i in nx:
		var x: float = -300.0 + 3.0 * i
		var cz: float = coast_z(x)
		for j in nd:
			var d: float = DS[j]
			var h: float = _terrain_h(x, d)
			pos[i * nd + j] = Vector3(x, h, cz - d)
			cols[i * nd + j] = _terrain_col(x, d, h)
	var st := _begin()
	_set_ref(Vector3(0.0, -100000.0, 0.0))     # the ground faces up, away from the deep
	for i in nx - 1:
		for j in nd - 1:
			var p00: int = i * nd + j
			var p10: int = (i + 1) * nd + j
			var p01: int = i * nd + j + 1
			var p11: int = (i + 1) * nd + j + 1
			_tri_n(st, pos[p00], cols[p00], pos[p10], cols[p10], pos[p11], cols[p11])
			_tri_n(st, pos[p00], cols[p00], pos[p11], cols[p11], pos[p01], cols[p01])
	_clear_ref()
	_commit(st, _mat_vc)


func _build_water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(8000.0, 8000.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _mat_water
	add_child(mi)


## Ground normal from the height field, so the terrain shades smoothly.
func _ground_normal(x: float, d: float) -> Vector3:
	var dhdx: float = _terrain_h(x + 0.5, d) - _terrain_h(x - 0.5, d)
	var dhdd: float = _terrain_h(x, d + 0.5) - _terrain_h(x, d - 0.5)
	return Vector3(-dhdx, 1.0, dhdd).normalized()


const PEAK_X := -150.0
const PEAK_D := 900.0
const PEAK_R := 260.0
const PEAK_H := 230.0


## Height of the snow peak above the ground: a ridged dome that falls to 0 at its edge.
func _peak_h(x: float, d: float) -> float:
	var r: float = Vector2(x - PEAK_X, d - PEAK_D).length() / PEAK_R
	if r >= 1.0:
		return 0.0
	var ridged: float = 1.0 - absf(2.0 * _fbm(x / 45.0, d / 45.0) - 1.0)
	return PEAK_H * pow(1.0 - r, 1.5) * (0.35 + 0.65 * ridged)


## The snow peak lies on top of the terrain, so it meets the ground all round.
## Forest below, grey rock, then a snow cap with an uneven line. Hazy with distance.
func _peak_mesh() -> void:
	var n: int = 64
	var st := _begin()
	_set_ref(Vector3(0.0, -100000.0, 0.0))
	var haze := Color(0.60, 0.68, 0.74)
	for i in n:
		for j in n:
			var x0: float = PEAK_X - PEAK_R + 2.0 * PEAK_R * float(i) / float(n)
			var x1: float = PEAK_X - PEAK_R + 2.0 * PEAK_R * float(i + 1) / float(n)
			var d0: float = PEAK_D - PEAK_R + 2.0 * PEAK_R * float(j) / float(n)
			var d1: float = PEAK_D - PEAK_R + 2.0 * PEAK_R * float(j + 1) / float(n)
			var corners: Array = [Vector2(x0, d0), Vector2(x1, d0), Vector2(x1, d1), Vector2(x0, d1)]
			var pts: Array = []
			var cols: Array = []
			var nrm: Array = []
			for cp in corners:
				var p: Vector2 = cp
				var ph: float = _peak_h(p.x, p.y)
				var h: float = _terrain_h(p.x, p.y) + ph
				var frac: float = ph / PEAK_H
				var snow_line: float = 0.72 + 0.12 * (_vnoise(p.x / 18.0, p.y / 18.0) - 0.5)
				var c := Color(0.16, 0.25, 0.18).lerp(Color(0.40, 0.42, 0.44), Data.smooth(0.35, 0.6, frac))
				c = c.lerp(Color(0.93, 0.95, 1.0), Data.smooth(snow_line - 0.04, snow_line + 0.04, frac))
				c = c.lerp(haze, 0.4)
				pts.append(Vector3(p.x, h, coast_z(p.x) - p.y))
				cols.append(c)
				nrm.append(_ground_normal(p.x, p.y))
			_tri_v(st, pts[0], cols[0], nrm[0], pts[1], cols[1], nrm[1], pts[2], cols[2], nrm[2])
			_tri_v(st, pts[0], cols[0], nrm[0], pts[2], cols[2], nrm[2], pts[3], cols[3], nrm[3])
	_clear_ref()
	_commit(st, _mat_vc)


func _tri_v(st: SurfaceTool, a: Vector3, ca: Color, na: Vector3, b: Vector3, cb: Color, nb: Vector3, c: Vector3, cc: Color, nc: Vector3) -> void:
	var bb: Vector3 = b
	var bc: Vector3 = c
	var colb: Color = cb
	var colc: Color = cc
	var nbb: Vector3 = nb
	var nbc: Vector3 = nc
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - _ref) > 0.0:
		bb = c
		bc = b
		colb = cc
		colc = cb
		nbb = nc
		nbc = nb
	_vtx_n(st, a, ca, na)
	_vtx_n(st, bb, colb, nbb)
	_vtx_n(st, bc, colc, nbc)


## Quay dressing: crate stacks, rope coils, nets, glass floats, barrels, a weighing scale,
## ice blocks. Everything stands on the quay top (QUAY_TOP) between the bollards and the back.
func _quay_props(st: SurfaceTool, st_lamp: SurfaceTool) -> void:
	var I := Transform3D.IDENTITY
	var top: float = QUAY_TOP
	var wood := Color(0.56, 0.42, 0.28)
	var iron := Color(0.18, 0.18, 0.19)
	# crate stacks, 2 to 4 high
	var stacks: Array = [[-12.0, -23.0, 3], [24.0, -23.5, 4], [38.0, -29.0, 2], [56.0, -22.0, 3]]
	for sk in stacks:
		var sx: float = sk[0]
		var sz: float = sk[1]
		for k in int(sk[2]):
			var y0: float = top + k * 0.42
			var cw: float = 0.62 + 0.08 * float(k % 2)
			var col: Color = wood.lerp(Color(0.40, 0.30, 0.22), 0.3 * float(k % 2))
			_box(st, I, Vector3(sx, y0, sz), Vector3(sx + cw, y0 + 0.4, sz + 0.45), col)
			_box(st, I, Vector3(sx + 0.05, y0 + 0.4, sz + 0.05), Vector3(sx + cw - 0.05, y0 + 0.42, sz + 0.4), Color(0.85, 0.82, 0.7))
	# rope coils: three rings each
	for rc in [[-18.0, -18.5], [30.0, -18.5], [48.0, -31.0]]:
		for k in 3:
			_frust(st, I, Vector3(rc[0], top + 0.03 + k * 0.1, rc[1]), 0.5, 0.42, 0.08, 10, Color(0.72, 0.62, 0.42))
			_frust(st, I, Vector3(rc[0], top + 0.08 + k * 0.1, rc[1]), 0.22, 0.22, 0.03, 8, Color(0.55, 0.45, 0.30))
	# net piles
	_frust(st, I, Vector3(-22.0, top, -31.5), 0.9, 0.9, 0.4, 10, Color(0.34, 0.40, 0.30))
	_frust(st, I, Vector3(10.0, top, -31.5), 1.1, 1.1, 0.3, 10, Color(0.30, 0.34, 0.26))
	# glass floats in a bag on a rope, and a barrel row
	_frust(st, I, Vector3(-8.0, top, -19.0), 0.45, 0.35, 0.9, 8, Color(0.40, 0.44, 0.36))
	for k in 6:
		var fa: float = TAU * float(k) / 6.0
		_frust(st, I, Vector3(-8.0 + cos(fa) * 0.35, top + 1.0 + 0.05 * float(k % 2), -19.0 + sin(fa) * 0.35), 0.12, 0.12, 0.2, 6, Color(0.42, 0.85, 0.66))
	for bx in [-4.0, -2.0, 1.0, 3.0]:
		_frust(st, I, Vector3(bx, top, -18.0), 0.33, 0.33, 0.7, 9, Color(0.20, 0.26, 0.34))
		_frust(st, I, Vector3(bx, top + 0.25, -18.0), 0.335, 0.335, 0.04, 9, Color(0.55, 0.45, 0.30))
	# weighing scale: post, platform and a dial, about 1.9 m tall
	var sc := Transform3D(Basis(Vector3.UP, 0.3), Vector3(34.0, top, -18.0))
	_frust(st, sc, Vector3.ZERO, 0.05, 0.05, 1.7, 6, iron)
	_box(st, sc, Vector3(-0.5, 0.0, -0.4), Vector3(0.5, 0.1, 0.4), iron)
	_box(st, sc, Vector3(-0.45, 0.7, -0.35), Vector3(0.45, 0.8, 0.35), Color(0.60, 0.60, 0.56))
	_box(st, sc, Vector3(-0.2, 1.65, -0.05), Vector3(0.2, 1.9, 0.05), Color(0.92, 0.92, 0.88))
	# ice blocks stacked on pallets
	for k in 2:
		_box(st, I, Vector3(-27.0, top + 0.1, -26.0 + k * 1.0), Vector3(-26.0, top + 0.2 + 0.9, -25.0 + k * 1.0), Color(0.80, 0.86, 0.90))
	# people-sized props: two wooden posts with hanging fish, a figure of a standing worker
	for fx in [46.0, 52.0]:
		_frust(st, I, Vector3(fx, top, -18.5), 0.05, 0.05, 1.8, 5, wood)
		_box(st, I, Vector3(fx - 0.6, top + 1.3, -18.6), Vector3(fx + 0.6, top + 1.35, -18.5), wood)
		for k in 3:
			_box(st, I, Vector3(fx - 0.4 + float(k) * 0.4, top + 0.8, -18.6), Vector3(fx - 0.25 + float(k) * 0.4, top + 1.2, -18.5), Color(0.52, 0.56, 0.60))


# ---------------------------------------------------------------- materials and helpers

func _make_materials() -> void:
	_mat_vc = StandardMaterial3D.new()
	_mat_vc.vertex_color_use_as_albedo = true
	_mat_vc.roughness = 0.9
	_mat_vc.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_water = StandardMaterial3D.new()
	_mat_water.albedo_color = Color(0.09, 0.25, 0.32)
	_mat_water.roughness = 0.15
	_mat_water.metallic = 0.1

	_mat_wall = StandardMaterial3D.new()
	_mat_wall.albedo_texture = _wood_tex()
	_mat_wall.vertex_color_use_as_albedo = true
	_mat_wall.uv1_triplanar = true
	_mat_wall.uv1_world_triplanar = true
	_mat_wall.uv1_scale = Vector3(0.6, 0.6, 0.6)
	_mat_wall.roughness = 0.85

	_mat_roof = StandardMaterial3D.new()
	_mat_roof.albedo_texture = _tile_tex()
	_mat_roof.vertex_color_use_as_albedo = true
	_mat_roof.uv1_triplanar = true
	_mat_roof.uv1_world_triplanar = true
	_mat_roof.uv1_scale = Vector3(0.9, 0.9, 0.9)
	_mat_roof.roughness = 0.7

	_mat_rock = StandardMaterial3D.new()
	_mat_rock.vertex_color_use_as_albedo = true
	_mat_rock.roughness = 0.95

	_mat_pine = StandardMaterial3D.new()
	_mat_pine.vertex_color_use_as_albedo = true
	_mat_pine.roughness = 0.9
	_mat_pine.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_win_dark = StandardMaterial3D.new()
	_mat_win_dark.albedo_color = Color(0.12, 0.15, 0.20)
	_mat_win_dark.metallic = 0.2
	_mat_win_dark.roughness = 0.3
	_mat_win_dark.cull_mode = BaseMaterial3D.CULL_DISABLED

	_win_lit_mat = StandardMaterial3D.new()
	_win_lit_mat.albedo_color = Color(0.45, 0.36, 0.22)
	_win_lit_mat.emission_enabled = true
	_win_lit_mat.emission = Color(1.0, 0.72, 0.38)
	_win_lit_mat.emission_energy_multiplier = 0.0
	_win_lit_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(0.95, 0.85, 0.6)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.8, 0.45)
	_lamp_mat.emission_energy_multiplier = 0.0

	_lh_mat = StandardMaterial3D.new()
	_lh_mat.albedo_color = Color(1.0, 0.95, 0.8)
	_lh_mat.emission_enabled = true
	_lh_mat.emission = Color(1.0, 0.92, 0.7)
	_lh_mat.emission_energy_multiplier = 0.0

	_mat_lines = StandardMaterial3D.new()
	_mat_lines.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_lines.vertex_color_use_as_albedo = true


func _wood_tex() -> ImageTexture:
	## Weathered horizontal boards: grey-brown, each board a different tone, with grain and seams.
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		var board: int = y / 12
		var tone: float = 0.78 + 0.3 * _hash(board, 5)
		for x in 64:
			var grain: float = 0.93 + 0.07 * sin(float(x) * 0.35 + float(board) * 2.1 + float(y % 12) * 0.2)
			var seam: float = 0.55 if y % 12 == 0 else 1.0
			var f: float = tone * grain * seam * (0.94 + 0.06 * _hash(x, y))
			img.set_pixel(x, y, Color(0.52 * f, 0.47 * f, 0.40 * f))
	return ImageTexture.create_from_image(img)


func _tile_tex() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			var row: int = y / 8
			var off: int = (row % 2) * 8
			var f: float = 0.85 + 0.15 * _hash(x, y)
			var c: float = 0.30 * f
			if y % 8 == 0:
				c = 0.44 * f
			elif (x + off) % 16 == 0:
				c = 0.18 * f
			img.set_pixel(x, y, Color(c, c * 1.02, c * 1.08))
	return ImageTexture.create_from_image(img)


func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _commit(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
	return mi


func _vtx(st: SurfaceTool, p: Vector3, c: Color) -> void:
	st.set_color(c)
	st.add_vertex(p)


## Winding is chosen so the normal from SurfaceTool points away from the object centre (_ref)
## when a helper has set one. Without this the faces are lit from inside.
func _tri_c(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	## Flat normal per triangle. Winding is chosen so the normal points away from _ref when set.
	var bb: Vector3 = b
	var bc: Vector3 = c
	var colb: Color = cb
	var colc: Color = cc
	if _has_ref and (b - a).cross(c - a).dot((a + b + c) / 3.0 - _ref) > 0.0:
		bb = c
		bc = b
		colb = cc
		colc = cb
	var n: Vector3 = -(bb - a).cross(bc - a)
	if n.length_squared() > 0.0:
		n = n.normalized()
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(colb)
	st.add_vertex(bb)
	st.set_normal(n)
	st.set_color(colc)
	st.add_vertex(bc)


## Terrain triangle: smooth normals from the height field, one per vertex.
func _tri_n(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	var bb: Vector3 = b
	var bc: Vector3 = c
	var colb: Color = cb
	var colc: Color = cc
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - _ref) > 0.0:
		bb = c
		bc = b
		colb = cc
		colc = cb
	_vtx_n(st, a, ca, _ground_normal(a.x, coast_z(a.x) - a.z))
	_vtx_n(st, bb, colb, _ground_normal(bb.x, coast_z(bb.x) - bb.z))
	_vtx_n(st, bc, colc, _ground_normal(bc.x, coast_z(bc.x) - bc.z))


func _vtx_n(st: SurfaceTool, p: Vector3, c: Color, n: Vector3) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.add_vertex(p)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	_tri_c(st, a, col, b, col, c, col)


func _set_ref(p: Vector3) -> void:
	_ref = p
	_has_ref = true


func _clear_ref() -> void:
	_has_ref = false


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## Axis-aligned box in the local frame of t, from lo to hi (local metres).
func _box(st: SurfaceTool, t: Transform3D, lo: Vector3, hi: Vector3, col: Color) -> void:
	var c: Array = []
	for k in 8:
		var px: float = hi.x if (k & 1) else lo.x
		var py: float = hi.y if (k & 2) else lo.y
		var pz: float = hi.z if (k & 4) else lo.z
		c.append(t * Vector3(px, py, pz))
	_set_ref(t * ((lo + hi) * 0.5))
	_quad(st, c[0], c[2], c[6], c[4], col)
	_quad(st, c[1], c[3], c[7], c[5], col)
	_quad(st, c[0], c[1], c[5], c[4], col)
	_quad(st, c[2], c[3], c[7], c[6], col)
	_quad(st, c[0], c[1], c[3], c[2], col)
	_quad(st, c[4], c[5], c[7], c[6], col)
	_clear_ref()


## Frustum (or cylinder when r0 == r1) standing on base in the local frame of t.
func _frust(st: SurfaceTool, t: Transform3D, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	var top: Vector3 = base + Vector3(0.0, h, 0.0)
	var cb: Vector3 = t * base
	var ct: Vector3 = t * top
	_set_ref(t * (base + Vector3(0.0, h * 0.5, 0.0)))
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0: Vector3 = t * (base + p0 * r0)
		var b1: Vector3 = t * (base + p1 * r0)
		var u0: Vector3 = t * (top + p0 * r1)
		var u1: Vector3 = t * (top + p1 * r1)
		_quad(st, b0, b1, u1, u0, col)
		_tri(st, cb, b1, b0, col)
		if r1 > 0.0001:
			_tri(st, ct, u0, u1, col)
	_clear_ref()


## Gabled roof over x0..x1, z0..z1 with eaves at yb; the ridge runs along local x.
func _gable(st: SurfaceTool, t: Transform3D, x0: float, x1: float, z0: float, z1: float, yb: float, rh: float, col: Color) -> void:
	var zm: float = (z0 + z1) * 0.5
	var yr: float = yb + rh
	var a: Vector3 = t * Vector3(x0, yb, z0)
	var b: Vector3 = t * Vector3(x1, yb, z0)
	var c: Vector3 = t * Vector3(x1, yb, z1)
	var d: Vector3 = t * Vector3(x0, yb, z1)
	var r0: Vector3 = t * Vector3(x0, yr, zm)
	var r1: Vector3 = t * Vector3(x1, yr, zm)
	_set_ref(t * Vector3((x0 + x1) * 0.5, yb + rh * 0.3, zm))
	_quad(st, a, b, r1, r0, col)
	_quad(st, d, c, r1, r0, col)
	_tri(st, a, d, r0, col)
	_tri(st, b, c, r1, col)
	_clear_ref()


## Convex prism from a 4-point top and a 4-point bottom (world points).
func _slab8(st: SurfaceTool, top: Array, bot: Array, col: Color) -> void:
	var mid: Vector3 = Vector3.ZERO
	for i in 4:
		mid += (top[i] + bot[i]) * 0.125
	_set_ref(mid)
	_quad(st, top[0], top[1], top[2], top[3], col)
	_quad(st, bot[0], bot[1], bot[2], bot[3], col)
	for i in 4:
		var j: int = (i + 1) % 4
		_quad(st, top[i], top[j], bot[j], bot[i], col)
	_clear_ref()


## A cone with a snow cap: dark base, grey middle, white top above 70 % of the height.
func _cone_snow(st: SurfaceTool, t: Transform3D, r: float, h: float, seg: int) -> void:
	var mid_h: float = h * 0.7
	var base_c := Color(0.22, 0.32, 0.30)
	var mid_c := Color(0.46, 0.47, 0.50)
	var snow_c := Color(0.94, 0.96, 1.0)
	var apex: Vector3 = t * Vector3(0.0, h, 0.0)
	_set_ref(t * Vector3(0.0, h * 0.35, 0.0))
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0: Vector3 = t * (p0 * r)
		var b1: Vector3 = t * (p1 * r)
		var m0: Vector3 = t * Vector3(p0.x * r * 0.3, mid_h, p0.z * r * 0.3)
		var m1: Vector3 = t * Vector3(p1.x * r * 0.3, mid_h, p1.z * r * 0.3)
		_tri_c(st, b0, base_c, b1, base_c, m1, mid_c)
		_tri_c(st, b0, base_c, m1, mid_c, m0, mid_c)
		_tri_c(st, m0, snow_c, m1, snow_c, apex, snow_c)
	_clear_ref()


## Hull of a small boat: convex plan, bow at local +x, deck at 0.9 m, keel at -0.5 m.
func _hull(st: SurfaceTool, t: Transform3D, L: float, B: float, col: Color, deck: Color) -> void:
	var plan: Array = [Vector2(L * 0.5, 0.0), Vector2(L * 0.5 - 1.2, B * 0.5), Vector2(-L * 0.5 + 0.5, B * 0.5),
		Vector2(-L * 0.5, B * 0.4), Vector2(-L * 0.5, -B * 0.4), Vector2(-L * 0.5 + 0.5, -B * 0.5),
		Vector2(L * 0.5 - 1.2, -B * 0.5)]
	var top: Array = []
	var bot: Array = []
	for p in plan:
		top.append(t * Vector3(p.x, 0.9, p.y))
		bot.append(t * Vector3(p.x * 0.7, -0.5, p.y * 0.7))
	var ct: Vector3 = t * Vector3(0.0, 0.9, 0.0)
	var cb: Vector3 = t * Vector3(0.0, -0.5, 0.0)
	var dark := Color(0.22, 0.16, 0.12)
	_set_ref(t * Vector3(0.0, 0.2, 0.0))
	for i in plan.size():
		var j: int = (i + 1) % plan.size()
		_quad(st, top[i], top[j], bot[j], bot[i], col)
		_tri(st, ct, top[j], top[i], deck)
		_tri(st, cb, bot[i], bot[j], dark)
	_clear_ref()


## MultiMesh helper. cols may be empty (no per-instance colour).
func _multimesh(mesh: Mesh, xfs: Array, cols: Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = cols.size() > 0
	mm.instance_count = xfs.size()
	mm.mesh = mesh
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi


func _box_mesh() -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 1.0, 1.0)
	return bm


func _roof_mesh() -> ArrayMesh:
	var st := _begin()
	_gable(st, Transform3D.IDENTITY, -0.5, 0.5, -0.5, 0.5, 0.0, 1.0, Color.WHITE)
	return st.commit()


func _rock_mesh() -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	return sm


func _pine_mesh() -> ArrayMesh:
	var st := _begin()
	var trunk := Color(0.36, 0.26, 0.18)
	_frust(st, Transform3D.IDENTITY, Vector3.ZERO, 0.05, 0.04, 0.4, 5, trunk)
	## tiers: [base height, radius, cone height]
	var tiers: Array = [[0.2, 0.45, 0.45], [0.45, 0.36, 0.4], [0.7, 0.24, 0.3]]
	for tr in tiers:
		_frust(st, Transform3D.IDENTITY, Vector3(0.0, float(tr[0]), 0.0), float(tr[1]), 0.0, float(tr[2]), 7,
			Color(0.20, 0.32, 0.18))
	return st.commit()


func _rock_xf(p: Vector3, s: float) -> void:
	_rock_x.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), p))
	var g: float = _rng.randf_range(0.5, 0.78)
	_rock_c.append(Color(g, g * 0.97, g * 0.92))


func _pine_xf(p: Vector3, sh: float) -> void:
	var sr: float = sh * 0.4
	_pine_x.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sr, sh, sr)), p))
	var g: float = _rng.randf_range(0.82, 1.1)
	_pine_c.append(Color(g, g, g))


func _in_occ(x: float, d: float, grow: float) -> bool:
	for r in _occ:
		var rr: Rect2 = r
		if x >= rr.position.x - grow and x <= rr.end.x + grow and d >= rr.position.y - grow and d <= rr.end.y + grow:
			return true
	return false


## Local transform of a site on the coast at x, inland distance d, turned by yaw.
## Its origin is on the ground at that point.
func _site(x: float, d: float, yaw: float) -> Transform3D:
	var z: float = coast_z(x) - d
	var b: Basis = _frame(x) * Basis(Vector3.UP, yaw)
	return Transform3D(b, Vector3(x, _ground_at(x, z), z))


## Local y of the lowest ground under a footprint w by dep, less a small margin.
func _foot(t: Transform3D, w: float, dep: float) -> float:
	var m: float = 0.0
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var p: Vector3 = t * Vector3(sx * w, 0.0, sz * dep)
			m = minf(m, _ground_at(p.x, p.z) - t.origin.y)
	return m - 0.3


# ---------------------------------------------------------------- quay and sea works

func _quay(st: SurfaceTool, st_lamp: SurfaceTool) -> void:
	var I := Transform3D.IDENTITY
	var stone := Color(0.56, 0.54, 0.50)
	var concrete := Color(0.56, 0.56, 0.54)
	_box(st, I, Vector3(QUAY_X0, -6.0, QUAY_BACK_Z), Vector3(QUAY_X1, QUAY_TOP - 0.2, QUAY_FACE_Z), stone)
	_box(st, I, Vector3(QUAY_X0, QUAY_TOP - 0.2, QUAY_BACK_Z), Vector3(QUAY_X1, QUAY_TOP, QUAY_FACE_Z), concrete)
	# courses on the face
	var yy: float = -5.0
	while yy < 1.0:
		_box(st, I, Vector3(QUAY_X0, yy, QUAY_FACE_Z), Vector3(QUAY_X1, yy + 0.05, QUAY_FACE_Z + 0.04),
			Color(0.42, 0.40, 0.37))
		yy += 0.9

	var iron := Color(0.18, 0.18, 0.19)
	var top: float = QUAY_TOP
	for bx in [-30.0, -18.0, -6.0, 6.0, 18.0, 30.0, 42.0, 54.0]:          # bollards
		_frust(st, I, Vector3(bx, top, -17.0), 0.22, 0.2, 0.45, 8, iron)
	for fx in [-26.0, -12.0, 2.0, 16.0, 28.0, 40.0, 52.0]:               # tyre fenders, hung on the face
		var t_f := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(fx, 0.7, QUAY_FACE_Z + 0.3))
		_frust(st, t_f, Vector3(0.0, -0.25, 0.0), 0.32, 0.32, 0.5, 10, Color(0.10, 0.10, 0.11))
	# short ladder down the face
	for rx in [-30.0, -29.3]:
		_box(st, I, Vector3(rx, -1.0, QUAY_FACE_Z), Vector3(rx + 0.08, top, QUAY_FACE_Z + 0.45), Color(0.45, 0.4, 0.3))
	var ry: float = -1.0
	while ry < top:
		_box(st, I, Vector3(-30.0, ry, QUAY_FACE_Z + 0.4), Vector3(-29.3, ry + 0.05, QUAY_FACE_Z + 0.46), Color(0.45, 0.4, 0.3))
		ry += 0.35

	# fish crates stacked
	for sx in [8.0, 20.0, 34.0]:
		var sz: float = -21.5 if sx != 20.0 else -29.0
		for k in 3:
			var cw: float = _rng.randf_range(0.6, 0.75)
			var wood := Color(0.62, 0.48, 0.32) if k % 2 == 0 else Color(0.5, 0.38, 0.27)
			var y0: float = top + k * 0.42
			_box(st, I, Vector3(sx, y0, sz), Vector3(sx + cw, y0 + 0.4, sz + 0.45), wood)
			_box(st, I, Vector3(sx + 0.05, y0 + 0.4, sz + 0.05), Vector3(sx + cw - 0.05, y0 + 0.42, sz + 0.4),
				Color(0.85, 0.82, 0.7))
	# barrels of glass floats
	for bx in [44.0, 47.5]:
		_frust(st, I, Vector3(bx, top, -20.0), 0.4, 0.4, 0.8, 9, Color(0.23, 0.30, 0.38))
		for k in 5:
			var fa: float = TAU * float(k) / 5.0
			_frust(st, I, Vector3(bx + cos(fa) * 0.2, top + 0.8, -20.0 + sin(fa) * 0.2), 0.16, 0.16, 0.2, 6,
				Color(0.35, 0.78, 0.62))
	# net piles
	_frust(st, I, Vector3(-6.0, top, -30.0), 1.0, 1.0, 0.35, 10, Color(0.42, 0.45, 0.34))
	_frust(st, I, Vector3(26.0, top, -31.0), 0.85, 0.85, 0.32, 10, Color(0.36, 0.40, 0.30))
	# drying squid racks
	for rx in [-23.0, 52.0]:
		for pz in [-19.0, -28.0]:
			_frust(st, I, Vector3(rx, top, pz), 0.06, 0.06, 1.7, 5, Color(0.40, 0.30, 0.22))
		_box(st, I, Vector3(rx - 0.05, top + 1.55, -28.0), Vector3(rx + 0.05, top + 1.7, -19.0), Color(0.40, 0.30, 0.22))
		var sq: float = -27.5
		while sq < -19.5:
			_box(st, I, Vector3(rx - 0.04, top + 0.9, sq - 0.04), Vector3(rx + 0.04, top + 1.45, sq + 0.04),
				Color(0.92, 0.88, 0.80))
			sq += 0.8
	# hand cart
	var cart := Transform3D(Basis(Vector3.UP, 0.1), Vector3(-2.0, top, -24.0))
	_box(st, cart, Vector3(-0.6, 0.5, -0.4), Vector3(0.6, 0.6, 0.4), Color(0.45, 0.33, 0.22))
	_box(st, cart, Vector3(-0.6, 0.6, -0.42), Vector3(0.6, 0.7, 0.42), Color(0.3, 0.22, 0.16))
	_box(st, cart, Vector3(0.6, 0.2, -0.4), Vector3(1.7, 0.28, -0.34), iron)
	_box(st, cart, Vector3(0.6, 0.2, 0.34), Vector3(1.7, 0.28, 0.4), iron)
	_wheel(st, cart, Vector3(0.0, 0.3, 0.42), 0.3, 0.08, iron)
	_wheel(st, cart, Vector3(0.0, 0.3, -0.42), 0.3, 0.08, iron)
	# Daihatsu-style three-wheel truck, nose to +x
	var tr := Transform3D(Basis.IDENTITY, Vector3(-16.0, top, -27.0))
	_box(st, tr, Vector3(-1.2, 0.3, -0.7), Vector3(0.7, 1.0, 0.7), Color(0.72, 0.72, 0.68))
	_box(st, tr, Vector3(0.7, 0.2, -0.65), Vector3(1.9, 1.5, 0.65), Color(0.20, 0.36, 0.30))
	_box(st, tr, Vector3(1.3, 0.9, -0.6), Vector3(1.85, 1.2, 0.6), Color(0.6, 0.72, 0.78))
	_wheel(st, tr, Vector3(1.6, 0.35, 0.0), 0.35, 0.2, iron)
	_wheel(st, tr, Vector3(-0.9, 0.35, 0.72), 0.35, 0.2, iron)
	_wheel(st, tr, Vector3(-0.9, 0.35, -0.72), 0.35, 0.2, iron)


func _breakwater(_st: SurfaceTool) -> void:
	## Rubble mound of rocks from the root to the lighthouse. Rocks are in the MultiMesh.
	var a2 := Vector2(BW_START.x, BW_START.z)
	var b2 := Vector2(LH_POS.x, LH_POS.z)
	var dir2: Vector2 = (b2 - a2).normalized()
	var perp2 := Vector2(-dir2.y, dir2.x)
	var length: float = a2.distance_to(b2)
	var hw: float = 6.5
	for k in 270:
		var t: float = _rng.randf() * length
		var o: float = _rng.randf_range(-hw, hw) * 0.95
		var yt: float = 1.6 - 3.6 * pow(absf(o) / hw, 1.5)
		var p2: Vector2 = a2 + dir2 * t + perp2 * o
		var y: float = yt + _rng.randf_range(-0.5, 0.2)
		var s: float = _rng.randf_range(0.6, 1.6)
		_rock_xf(Vector3(p2.x, y, p2.y), s)
	# the mound under the lighthouse
	for k in 14:
		var p2b: Vector2 = b2 + dir2 * _rng.randf_range(-2.0, 1.0) + perp2 * _rng.randf_range(-3.0, 3.0)
		_rock_xf(Vector3(p2b.x, 0.9, p2b.y), _rng.randf_range(1.0, 1.8))
func _lighthouse(st: SurfaceTool, st_lh: SurfaceTool) -> void:
	var base_y: float = _ground_at(LH_POS.x, LH_POS.z) + 0.2
	var t := Transform3D(Basis.IDENTITY, Vector3(LH_POS.x, base_y, LH_POS.z))
	var white := Color(0.94, 0.93, 0.90)
	_frust(st, t, Vector3.ZERO, 1.7, 1.1, 9.0, 12, white)
	_frust(st, t, Vector3(0.0, 3.0, 0.0), 1.58, 1.52, 1.5, 12, Color(0.72, 0.12, 0.10))
	_frust(st, t, Vector3(0.0, 9.0, 0.0), 1.35, 1.35, 0.25, 12, Color(0.25, 0.26, 0.28))
	_frust(st_lh, t, Vector3(0.0, 9.25, 0.0), 0.9, 0.9, 1.2, 8, Color.WHITE)
	_frust(st, t, Vector3(0.0, 10.45, 0.0), 1.1, 0.0, 0.8, 10, Color(0.40, 0.14, 0.12))
	var light := OmniLight3D.new()
	light.position = t * Vector3(0.0, 9.8, 0.0)
	light.omni_range = 80.0
	light.light_color = Color(1.0, 0.92, 0.7)
	light.shadow_enabled = false
	add_child(light)
	_lh_light = light
	_lights.append(light)


# ---------------------------------------------------------------- town

func _town_specials(st: SurfaceTool, st_lamp: SurfaceTool, st_wl: SurfaceTool, st_wd: SurfaceTool) -> void:
	var stone := Color(0.82, 0.80, 0.74)
	# fish market: open to the sea, sign, lamps
	var m := _site(39.0, 17.0, 0.0)
	var mf: float = _foot(m, 18.0, 8.0)
	_box(st, m, Vector3(-9.0, mf, -4.0), Vector3(9.0, mf + 0.4, 4.0), stone)          # slab
	_box(st, m, Vector3(-9.0, mf, -4.0), Vector3(9.0, 5.0, -3.6), Color(0.78, 0.76, 0.70))  # back wall
	_box(st, m, Vector3(-9.0, mf, -4.0), Vector3(-8.6, 5.0, 4.0), Color(0.78, 0.76, 0.70))
	_box(st, m, Vector3(8.6, mf, -4.0), Vector3(9.0, 5.0, 4.0), Color(0.78, 0.76, 0.70))
	for px in [-8.4, -2.8, 2.8, 8.4]:
		_frust(st, m, Vector3(px, mf, 3.9), 0.2, 0.2, 5.0 - mf, 6, Color(0.42, 0.34, 0.26))
	_gable(st, m, -10.0, 10.0, -4.6, 5.2, 5.0, 2.8, Color(0.42, 0.46, 0.50))
	_box(st, m, Vector3(-4.5, 3.8, 4.1), Vector3(4.5, 4.6, 4.3), Color(0.45, 0.10, 0.08))
	var lab := Label3D.new()
	lab.text = "FISH MARKET"
	lab.pixel_size = 0.008
	lab.font_size = 64
	lab.outline_size = 8
	lab.modulate = Color(1.0, 0.94, 0.8)
	lab.position = m * Vector3(0.0, 4.2, 4.4)
	add_child(lab)
	_occ.append(Rect2(30.0, 13.0, 18.0, 8.0))
	for lx in [-6.5, 6.5]:
		_box(st_lamp, m, Vector3(lx - 0.25, 4.3, 4.0), Vector3(lx + 0.25, 4.7, 4.3), Color(1, 1, 1))
	var ml := OmniLight3D.new()
	ml.position = m * Vector3(0.0, 4.2, 4.8)
	ml.omni_range = 22.0
	ml.light_color = Color(1.0, 0.85, 0.6)
	ml.shadow_enabled = false
	add_child(ml)
	_lights.append(ml)
	# ice house
	var ih := _site(-8.0, 16.0, 0.0)
	var ihf: float = _foot(ih, 12.0, 7.0)
	_box(st, ih, Vector3(-6.0, ihf, -3.5), Vector3(6.0, 5.0, 3.5), Color(0.74, 0.72, 0.66))
	_gable(st, ih, -6.6, 6.6, -4.0, 4.1, 5.0, 2.6, Color(0.26, 0.28, 0.32))
	_frust(st, ih, Vector3(4.5, 5.0, -2.0), 0.45, 0.45, 4.5, 8, Color(0.35, 0.35, 0.36))
	for wx in [-3.0, 3.0]:
		_quad(st_wl if wx < 0.0 else st_wd, ih * Vector3(wx - 0.5, 1.2, 3.53), ih * Vector3(wx + 0.5, 1.2, 3.53),
			ih * Vector3(wx + 0.5, 2.2, 3.53), ih * Vector3(wx - 0.5, 2.2, 3.53), Color.WHITE)
	_occ.append(Rect2(-14.0, 13.0, 12.0, 7.0))
	# bathhouse with a tall chimney
	var bh := _site(-30.5, 17.0, 0.0)
	var bhf: float = _foot(bh, 6.0, 6.0)
	_box(st, bh, Vector3(-3.0, bhf, -3.0), Vector3(3.0, 4.2, 3.0), Color(0.38, 0.30, 0.26))
	_gable(st, bh, -3.4, 3.4, -3.4, 3.4, 4.2, 2.2, Color(0.30, 0.22, 0.18))
	_frust(st, bh, Vector3(2.0, 4.0, -1.0), 0.6, 0.5, 9.0, 9, Color(0.42, 0.30, 0.25))
	_occ.append(Rect2(-34.0, 14.0, 6.0, 6.0))
	# koban (police box)
	var kb := _site(12.0, 15.0, 0.0)
	var kbf: float = _foot(kb, 4.0, 4.0)
	_box(st, kb, Vector3(-2.0, kbf, -2.0), Vector3(2.0, 3.4, 2.0), Color(0.45, 0.50, 0.45))
	_gable(st, kb, -2.4, 2.4, -2.4, 2.4, 3.4, 1.6, Color(0.52, 0.28, 0.20))
	_occ.append(Rect2(10.0, 13.0, 4.0, 4.0))
	# storehouses with white walls
	for sxw in [54.0, -21.0]:
		var sh := _site(sxw, 17.0, 0.0)
		var shf: float = _foot(sh, 8.0, 6.0)
		_box(st, sh, Vector3(-4.0, shf, -3.0), Vector3(4.0, 5.6, 3.0), Color(0.80, 0.75, 0.66))
		_box(st, sh, Vector3(-4.04, shf, -3.04), Vector3(4.04, 1.3, 3.04), Color(0.28, 0.24, 0.20))
		_gable(st, sh, -4.5, 4.5, -3.4, 3.4, 5.6, 2.6, Color(0.25, 0.27, 0.30))
		for wx in [-2.0, 2.0]:
			_quad(st_wd, sh * Vector3(wx - 0.4, 1.4, 3.03), sh * Vector3(wx + 0.4, 1.4, 3.03),
				sh * Vector3(wx + 0.4, 2.3, 3.03), sh * Vector3(wx - 0.4, 2.3, 3.03), Color.WHITE)
		_occ.append(Rect2(sxw - 4.0, 14.0, 8.0, 6.0))
	# school: two storeys, clock on the front
	var sc := _site(-51.0, 40.5, 0.0)
	var scf: float = _foot(sc, 20.0, 8.0)
	_box(st, sc, Vector3(-10.0, scf, -4.0), Vector3(10.0, 6.0, 4.0), Color(0.78, 0.74, 0.62))
	_gable(st, sc, -10.6, 10.6, -4.6, 4.8, 6.0, 3.0, Color(0.30, 0.25, 0.22))
	for k in 5:
		var wx: float = -7.5 + k * 3.75
		_quad(st_wl if k % 2 == 0 else st_wd, sc * Vector3(wx - 0.5, 3.4, 4.03), sc * Vector3(wx + 0.5, 3.4, 4.03),
			sc * Vector3(wx + 0.5, 4.6, 4.03), sc * Vector3(wx - 0.5, 4.6, 4.03), Color.WHITE)
	_occ.append(Rect2(-61.0, 36.0, 20.0, 9.0))
	# fish drying racks
	for k in 4:
		var rk := _site(72.0, 13.0 + k * 3.0, 0.0)
		_frust(st, rk, Vector3(0.0, 0.0, 0.0), 0.06, 0.06, 1.8, 5, Color(0.40, 0.30, 0.22))
		_frust(st, rk, Vector3(5.0, 0.0, 0.0), 0.06, 0.06, 1.8, 5, Color(0.40, 0.30, 0.22))
		_box(st, rk, Vector3(0.0, 1.5, -0.05), Vector3(5.0, 1.62, 0.05), Color(0.40, 0.30, 0.22))
		for sq in 9:
			var sx: float = 0.4 + sq * 0.5
			_box(st, rk, Vector3(sx - 0.05, 0.9, -0.05), Vector3(sx + 0.05, 1.45, 0.05), Color(0.92, 0.88, 0.80))
	_occ.append(Rect2(70.0, 12.0, 16.0, 12.0))


## A wheel on a cylinder whose axis is the local z axis of parent, at pos (parent frame).
func _wheel(st: SurfaceTool, parent: Transform3D, pos: Vector3, r: float, w: float, col: Color) -> void:
	var t: Transform3D = parent * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pos)
	_frust(st, t, Vector3(0.0, -w * 0.5, 0.0), r, r, w, 9, col)


func _houses(st: SurfaceTool, st_wl: SurfaceTool, st_wd: SurfaceTool) -> void:
	var count: int = 0
	var rows: Array = [14.0, 24.0, 35.0, 46.0]
	for d0 in rows:
		var x: float = -66.0
		while x < 100.0 and count < 32:
			var w: float = _rng.randf_range(7.0, 10.0)
			var dep: float = _rng.randf_range(5.5, 7.0)
			var gap: float = _rng.randf_range(1.5, 3.0)
			var xc: float = x + w * 0.5
			var dc: float = d0 + dep * 0.5
			var clash: bool = _in_occ(xc, dc, 0.0) or _in_occ(x, d0, 0.5) or _in_occ(x + w, d0 + dep, 0.5)
			if not clash and _rng.randf() > 0.12:
				_house(xc, dc, w, dep, st, st_wl, st_wd)
				count += 1
			x += w + gap
	# ... the walls and roofs are drawn with MultiMesh in build()


func _house(xc: float, dc: float, w: float, dep: float, st: SurfaceTool, st_wl: SurfaceTool, st_wd: SurfaceTool) -> void:
	var yaw: float = _rng.randf_range(-0.05, 0.05)
	var t: Transform3D = _site(xc, dc, yaw)
	var foot: float = _foot(t, w, dep)
	var wall_h: float = _rng.randf_range(3.4, 4.2)
	var rh: float = dep * 0.45
	var H: float = wall_h - foot
	_wall_x.append(Transform3D(t.basis.scaled(Vector3(w, H, dep)), t * Vector3(0.0, foot + H * 0.5, 0.0)))
	_wall_c.append(WALL_COLS[_rng.randi() % WALL_COLS.size()])
	_roof_x.append(Transform3D(t.basis.scaled(Vector3(w * 1.12, rh, dep * 1.14)), t * Vector3(0.0, wall_h, 0.0)))
	_roof_c.append(ROOF_COLS[_rng.randi() % ROOF_COLS.size()])
	var zf: float = dep * 0.5
	# sliding door in the middle of the sea face
	_box(st, t, Vector3(-0.5, 0.0, zf), Vector3(0.5, 2.2, zf + 0.06), Color(0.30, 0.22, 0.16))
	_box(st, t, Vector3(-0.6, 2.2, zf), Vector3(0.6, 2.3, zf + 0.06), Color(0.22, 0.16, 0.12))
	# two shoji windows: paper panels with a dark lattice, warm glow when lit
	for k in 2:
		var lx: float = (-0.3 if k == 0 else 0.3) * w
		var lit: bool = _rng.randf() < 0.4
		var z2: float = zf + 0.03
		_box(st, t, Vector3(lx - 0.7, 1.0, zf), Vector3(lx + 0.7, 2.1, zf + 0.04), Color(0.25, 0.19, 0.14))
		_quad(st, t * Vector3(lx - 0.6, 1.1, z2), t * Vector3(lx + 0.6, 1.1, z2),
			t * Vector3(lx + 0.6, 2.0, z2), t * Vector3(lx - 0.6, 2.0, z2), Color(0.82, 0.78, 0.66))
		_box(st, t, Vector3(lx - 0.02, 1.1, z2), Vector3(lx + 0.02, 2.0, z2 + 0.02), Color(0.30, 0.22, 0.16))
		_box(st, t, Vector3(lx - 0.6, 1.53, z2), Vector3(lx + 0.6, 1.57, z2 + 0.02), Color(0.30, 0.22, 0.16))
		if lit:
			_quad(st_wl, t * Vector3(lx - 0.6, 1.1, z2 + 0.03), t * Vector3(lx + 0.6, 1.1, z2 + 0.03),
				t * Vector3(lx + 0.6, 2.0, z2 + 0.03), t * Vector3(lx - 0.6, 2.0, z2 + 0.03), Color.WHITE)
	_occ.append(Rect2(xc - w * 0.5, dc - dep * 0.5, w, dep))


func _shrine(st: SurfaceTool) -> void:
	var stone := Color(0.70, 0.68, 0.63)
	for i in 24:
		var d: float = 47.0 + float(i) * 1.1
		var z: float = coast_z(6.0) - d
		var gy: float = _ground_at(6.0, z)
		var c: Color = stone if i % 2 == 0 else Color(0.62, 0.60, 0.56)
		_box(st, Transform3D.IDENTITY, Vector3(4.6, gy - 1.0, z - 0.5), Vector3(7.4, gy + 0.2, z + 0.5), c)
	var sh := _site(6.0, 78.0, 0.0)
	var shf: float = _foot(sh, 8.0, 7.0)
	_box(st, sh, Vector3(-4.0, shf, -3.5), Vector3(4.0, 3.8, 3.5), Color(0.42, 0.30, 0.25))
	_gable(st, sh, -4.5, 4.5, -4.0, 4.0, 3.8, 3.2, Color(0.22, 0.20, 0.20))
	_occ.append(Rect2(2.0, 74.0, 8.0, 7.0))
	for d in [50.0, 58.0, 66.0]:
		var tz := _site(6.0, d, 0.0)
		var red := Color(0.72, 0.12, 0.10)
		_frust(st, tz, Vector3(-3.6, 0.0, 0.0), 0.22, 0.2, 4.2, 8, red)
		_frust(st, tz, Vector3(3.6, 0.0, 0.0), 0.22, 0.2, 4.2, 8, red)
		_box(st, tz, Vector3(-4.8, 3.9, -0.45), Vector3(4.8, 4.35, 0.45), red)
		_box(st, tz, Vector3(-5.3, 4.35, -0.55), Vector3(5.3, 4.5, 0.55), Color(0.15, 0.12, 0.10))
		_box(st, tz, Vector3(-4.2, 3.2, -0.25), Vector3(4.2, 3.4, 0.25), red)


func _boatyard(st: SurfaceTool) -> void:
	var yard := _site(-53.0, 19.0, 0.0)
	var yf: float = _foot(yard, 12.0, 6.0)
	_box(st, yard, Vector3(-6.0, yf, -3.0), Vector3(6.0, 5.0, 3.0), Color(0.42, 0.50, 0.55))
	_gable(st, yard, -6.5, 6.5, -3.5, 3.6, 5.0, 2.4, Color(0.36, 0.42, 0.46))
	_occ.append(Rect2(-60.0, 16.0, 14.0, 8.0))
	# the slip runs from the water up to the shed
	var xs: float = -53.0
	var zA: float = coast_z(xs) + 4.0
	var zB: float = coast_z(xs) - 15.0
	var yA: float = -2.2
	var yB: float = _ground_at(xs, zB) + 0.1
	var a0 := Vector3(xs - 2.0, yA, zA)
	var a1 := Vector3(xs + 2.0, yA, zA)
	var b0 := Vector3(xs - 2.0, yB, zB)
	var b1 := Vector3(xs + 2.0, yB, zB)
	var top: Array = [a0, a1, b1, b0]
	var bot: Array = [a0 + Vector3(0, -0.5, 0), a1 + Vector3(0, -0.5, 0), b1 + Vector3(0, -0.5, 0), b0 + Vector3(0, -0.5, 0)]
	_slab8(st, top, bot, Color(0.50, 0.45, 0.38))
	# a hull on the slip, long axis up the slip
	var am: Vector3 = (a0 + a1) * 0.5
	var bm: Vector3 = (b0 + b1) * 0.5
	var dir: Vector3 = (bm - am).normalized()
	var nrm: Vector3 = (Vector3.UP - dir * dir.y).normalized()
	var zax: Vector3 = dir.cross(nrm)
	var ht := Transform3D(Basis(dir, nrm, zax), (am + bm) * 0.5 + nrm * 0.5)
	_hull(st, ht, 7.0, 2.4, Color(0.55, 0.20, 0.14), Color(0.62, 0.50, 0.36))


func _boats(st: SurfaceTool) -> void:
	## Moored west of the quay, outside the approach strip (z -14..60 m for x -60..60).
	var specs: Array = [
		[Vector3(-48.0, 0.0, -20.0), 0.10, Color(0.18, 0.30, 0.48)],
		[Vector3(-56.0, 0.0, -22.0), -0.10, Color(0.62, 0.20, 0.16)],
		[Vector3(-42.0, 0.0, -24.0), 0.0, Color(0.90, 0.90, 0.86)],
		[Vector3(-63.0, 0.0, -18.0), 0.05, Color(0.20, 0.40, 0.28)],
	]
	for sp in specs:
		var t := Transform3D(Basis(Vector3.UP, sp[1]), sp[0])
		var L: float = 7.0
		var B: float = 2.4
		_hull(st, t, L, B, sp[2], Color(0.66, 0.56, 0.42))
		_box(st, t, Vector3(-L * 0.5 + 1.0, 0.9, -B * 0.35), Vector3(-L * 0.5 + 3.2, 2.2, B * 0.35), Color(0.86, 0.85, 0.80))
		_frust(st, t, Vector3(-L * 0.5 + 2.4, 2.2, 0.0), 0.06, 0.04, 3.6, 5, Color(0.6, 0.6, 0.6))


func _street_lamps(st: SurfaceTool, st_lamp: SurfaceTool) -> void:
	for lx in [-40.0, 12.0, 64.0]:
		var p := _site(lx, 12.5, 0.0)
		_frust(st, p, Vector3.ZERO, 0.09, 0.07, 4.5, 6, Color(0.20, 0.20, 0.21))
		_box(st, p, Vector3(-0.2, 4.4, -0.2), Vector3(0.2, 4.8, 0.2), Color(0.22, 0.22, 0.22))
		_box(st_lamp, p, Vector3(-0.2, 4.45, -0.2), Vector3(0.2, 4.7, 0.2), Color(1.0, 0.9, 0.6))
		if lx != 64.0:
			var l := OmniLight3D.new()
			l.position = p * Vector3(0.0, 4.6, 0.0)
			l.omni_range = 16.0
			l.light_color = Color(1.0, 0.85, 0.6)
			l.shadow_enabled = false
			add_child(l)
			_lights.append(l)


func _wires_and_poles() -> void:
	var st_pole := _begin()
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	var tops: Array = []
	var xs: Array = []
	var x: float = -70.0
	while x <= 100.0:
		xs.append(x)
		x += 26.0
	for px in xs:
		if _in_occ(px, 12.5, 0.0):
			tops.append(null)
			continue
		var p := _site(px, 12.5, 0.0)
		_frust(st_pole, p, Vector3.ZERO, 0.12, 0.1, 7.0, 6, Color(0.36, 0.26, 0.18))
		_box(st_pole, p, Vector3(-1.0, 6.5, -0.07), Vector3(1.0, 6.7, 0.07), Color(0.36, 0.26, 0.18))
		tops.append(p * Vector3(0.0, 6.7, 0.0))
	for i in range(tops.size() - 1):
		if tops[i] == null or tops[i + 1] == null:
			continue
		var A: Vector3 = tops[i]
		var B: Vector3 = tops[i + 1]
		for off in [-0.6, 0.0, 0.6]:
			var a: Vector3 = A + Vector3(0.0, 0.0, off)
			var b: Vector3 = B + Vector3(0.0, 0.0, off)
			var n: int = 10
			for k in n:
				var s0: float = float(k) / float(n)
				var s1: float = float(k + 1) / float(n)
				var p0: Vector3 = a.lerp(b, s0) - Vector3(0.0, 0.5 * 4.0 * s0 * (1.0 - s0), 0.0)
				var p1: Vector3 = a.lerp(b, s1) - Vector3(0.0, 0.5 * 4.0 * s1 * (1.0 - s1), 0.0)
				lines.set_color(Color(0.12, 0.10, 0.08))
				lines.add_vertex(p0)
				lines.set_color(Color(0.12, 0.10, 0.08))
				lines.add_vertex(p1)
	_commit(st_pole, _mat_vc)
	var mi := MeshInstance3D.new()
	mi.mesh = lines.commit()
	mi.material_override = _mat_lines
	add_child(mi)


func _pines_and_rocks() -> void:
	# pines on the hills and behind the town
	var placed: int = 0
	var tries: int = 0
	while placed < 520 and tries < 5000:
		tries += 1
		var x: float = _rng.randf_range(-240.0, 240.0)
		var d: float = _rng.randf_range(12.0, 900.0)
		if _in_occ(x, d, 1.0):
			continue
		var h: float = _terrain_h(x, d)
		if h < 1.2:
			continue
		var z: float = coast_z(x) - d
		_pine_xf(Vector3(x, h, z), _rng.randf_range(7.0, 14.0) if d > 60.0 else _rng.randf_range(6.0, 10.0))
		placed += 1
	# outcrops on the hills
	for k in 60:
		var x2: float = _rng.randf_range(-240.0, 240.0)
		var d2: float = _rng.randf_range(60.0, 600.0)
		var z2: float = coast_z(x2) - d2
		_rock_xf(Vector3(x2, _terrain_h(x2, d2) + 0.5, z2), _rng.randf_range(2.0, 5.0))
	# shore rocks at the water line, not in front of the quay
	for k in 240:
		var x3: float = _rng.randf_range(-240.0, 240.0)
		if x3 > QUAY_X0 - 6.0 and x3 < QUAY_X1 + 6.0:
			continue
		var d3: float = _rng.randf_range(-2.0, 1.2)
		var z3: float = coast_z(x3) - d3
		var s: float = _rng.randf_range(0.4, 1.6)
		_rock_xf(Vector3(x3, _terrain_h(x3, d3) + s * 0.15, z3), s)
