class_name ShipInterior
extends RefCounted
## Furniture, wall skins, floors and room lamps for the lower deck, the galley on the main deck (in the
## bridge's lower block) and the bridge fittings. Built once by ShipModel.build().
## Merged per layer and material like the rest of the ship. A floor piece (base below 0.9 m) either sits in
## a nav solid or hugs a wall within the 0.34 m nav clearance, so it never blocks a walkable cell. The decks
## test checks this against ship.maps: lower-deck names on BELOW, names starting "galley" on MAIN.
## Wall skins go on "backing" (cutaway only) or "lower"; room lamps go on "lower" (lower deck or cutaway only),
## except the galley lamp, which goes on "wh" with the galley.

const LEN := 33.0
const BEAM := 8.4
const FY := -2.4                 # lower deck floor (Data.LEVEL_Y[-1])
const BULK_TOP := -1.3           # bulkhead top, from ShipModel.BULK_TOP
const WALL_K := 0.985            # skins sit at 0.985 of the half beam, just inside the nav wall (the full half beam)

## key -> [colour, roughness, metallic]
const COLS := {
	"pale_green": [Color("#a9c9a4"), 0.8, 0.0],
	"pale_green_d": [Color("#7f9e86"), 0.8, 0.0],
	"pale_green_s": [Color("#6f8a77"), 0.8, 0.0],
	"chk_a": [Color("#3a4046"), 0.55, 0.3],
	"chk_b": [Color("#6b737b"), 0.55, 0.3],
	"green": [Color("#2e6b3f"), 0.55, 0.2],
	"green_l": [Color("#3f8a52"), 0.5, 0.2],
	"brass": [Color("#b8893a"), 0.35, 0.6],
	"red_pipe": [Color("#a63d2f"), 0.6, 0.0],
	"red_bright": [Color("#c8281e"), 0.5, 0.0],
	"red_cloth": [Color("#a8252a"), 0.9, 0.0],
	"dark": [Color("#1f2326"), 0.5, 0.3],
	"steel2": [Color("#8d9399"), 0.45, 0.6],
	"white_wall": [Color("#ece8dc"), 0.8, 0.0],
	"white_board": [Color("#a7b2b4"), 0.7, 0.0],
	"ice_wall": [Color("#cfd6d4"), 0.8, 0.0],
	"ice_fl_a": [Color("#3a2f25"), 0.85, 0.0],
	"ice_fl_b": [Color("#473a2d"), 0.85, 0.0],
	"ice_mound": [Color("#7fb3cc"), 0.3, 0.0],
	"white_frame": [Color("#aeb9bd"), 0.6, 0.0],
	"ice_wall_low": [Color("#aeb9bd"), 0.8, 0.0],
	"honey": [Color("#c9a46a"), 0.7, 0.0],
	"honey_d": [Color("#a88352"), 0.8, 0.0],
	"honey_s": [Color("#b8945c"), 0.8, 0.0],
	"cream": [Color("#efe6cf"), 0.8, 0.0],
	"fish_belly": [Color("#d8e0e6"), 0.3, 0.4],
	"fish_back": [Color("#23466e"), 0.35, 0.2],
	"chain": [Color("#8a9298"), 0.45, 0.6],
	"chain_base": [Color("#3b4248"), 0.8, 0.2],
	"iron": [Color("#2b2b2b"), 0.5, 0.3],
	"chest": [Color("#5b4a38"), 0.9, 0.0],
	"pillow": [Color("#f2efe6"), 0.95, 0.0],
	"yellow": [Color("#d8b13a"), 0.8, 0.0],
	"teacup": [Color("#f4f1ea"), 0.5, 0.0],
	"wood": [Color("#6b5640"), 0.85, 0.0],
	"wood2": [Color("#5f4a36"), 0.85, 0.0],
	"wood_a": [Color("#94704a"), 0.8, 0.0],
	"wood_b": [Color("#876441"), 0.8, 0.0],
	"wood_c": [Color("#9c7752"), 0.8, 0.0],
	"wood_dk": [Color("#4b3b2b"), 0.85, 0.0],
	"wood_grey": [Color("#7a6a55"), 0.8, 0.0],
	"wood_dark": [Color("#4e4032"), 0.8, 0.0],
	"rope2": [Color("#9a8a62"), 0.95, 0.0],
	"glass2": [Color("#6fb3a4"), 0.2, 0.0],
	"glass_green": [Color("#3fb38a"), 0.15, 0.0],
	"tin": [Color("#7a2e2e"), 0.5, 0.2],
	"blue_tin": [Color("#2a5d9b"), 0.5, 0.2],
	"tin2": [Color("#d9c9a0"), 0.5, 0.2],
	"shrine": [Color("#8a5a2a"), 0.7, 0.0],
	"paper": [Color("#f7f3e8"), 0.9, 0.0],
	"sun_red": [Color("#d62a1e"), 0.6, 0.0],
	"orange": [Color("#d9732b"), 0.6, 0.0],
	"black": [Color("#16181a"), 0.6, 0.1],
	"skirt": [Color("#5a4a3a"), 0.85, 0.0],
	"seam_w": [Color("#d9d4c6"), 0.8, 0.0],
	"blanket_r": [Color("#9c2f2f"), 0.95, 0.0],
	"blanket_b": [Color("#2f4f7a"), 0.95, 0.0],
	"curt": [Color("#3e6e7a"), 0.95, 0.0],
	"sack": [Color("#c9b98e"), 0.95, 0.0],
	"ice_w": [Color("#b9dcec"), 0.3, 0.0],
	"ice_b": [Color("#7fb3cc"), 0.3, 0.0],
	"lamp_warm": [Color("#ffc46a"), 0.6, 0.0],
	"lamp_g": [Color("#3ddc6a"), 0.4, 0.0],
	"lamp_a": [Color("#ffb13b"), 0.4, 0.0],
	"lamp_r": [Color("#ff3b2f"), 0.4, 0.0],
	"galley_low": [Color("#cfc6b0"), 0.8, 0.0],
	"bowl_blue": [Color("#2f5f9e"), 0.5, 0.0],
	"fish": [Color("#9fb4c0"), 0.4, 0.2],
}

var _m = null                    # ShipModel, untyped: add_part, add_furniture, half_width_at
var _sts: Dictionary = {}        # "layer|mat" -> SurfaceTool
var _mats: Dictionary = {}


func build(model) -> void:
	_m = model
	_engine_room()
	_ice_hold()
	_crew_quarters()
	_stores()
	_forepeak()
	_galley()
	_bridge()
	_commit()


# ---------- helpers ----------

func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var spec: Array = COLS[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = spec[0]
	m.roughness = spec[1]
	m.metallic = spec[2]
	_mats[key] = m
	return m


func _st(layer: String, mat: String) -> SurfaceTool:
	var key := layer + "|" + mat
	if not _sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = st
	return _sts[key]


func _commit() -> void:
	for key in _sts:
		var parts: PackedStringArray = key.split("|")
		var mesh: ArrayMesh = _sts[key].commit()
		mesh.surface_set_material(0, _mat(parts[1]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if ["white_board", "white_frame", "ice_wall_low", "skirt", "seam_w"].has(parts[1]):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_m.add_part(parts[0], mi)


## Triangle with its normal pointing away from the solid's interior point `inside`.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var p1 := b
	var p2 := c
	if g.dot((a + b + c) / 3.0 - inside) > 0.0:
		g = -g
		p1 = c
		p2 = b
	var n := -g.normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(p1)
	st.set_normal(n)
	st.add_vertex(p2)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	_tri(st, a, b, c, inside)
	_tri(st, a, c, d, inside)


func _box(layer: String, mat: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var st := _st(layer, mat)
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var v := [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)]
	_quad(st, v[0], v[3], v[2], v[1], c)
	_quad(st, v[4], v[5], v[6], v[7], c)
	_quad(st, v[0], v[4], v[7], v[3], c)
	_quad(st, v[1], v[2], v[6], v[5], c)
	_quad(st, v[0], v[1], v[5], v[4], c)
	_quad(st, v[3], v[7], v[6], v[2], c)


## A box turned by basis b, half sizes h, centred on c. Corner index bits: 1 = x, 2 = y, 4 = z.
func _obox(layer: String, mat: String, c: Vector3, h: Vector3, b: Basis) -> void:
	var st := _st(layer, mat)
	var v: Array = []
	for i in 8:
		var sx := -1.0 if (i & 1) == 0 else 1.0
		var sy := -1.0 if (i & 2) == 0 else 1.0
		var sz := -1.0 if (i & 4) == 0 else 1.0
		v.append(c + b * Vector3(sx * h.x, sy * h.y, sz * h.z))
	_quad(st, v[0], v[2], v[6], v[4], c)
	_quad(st, v[1], v[5], v[7], v[3], c)
	_quad(st, v[0], v[4], v[5], v[1], c)
	_quad(st, v[2], v[3], v[7], v[6], c)
	_quad(st, v[0], v[1], v[3], v[2], c)
	_quad(st, v[4], v[6], v[7], v[5], c)


## One cylinder node, along y unless rot turns it; r_top and r_bot differ for a cone.
func _cone(layer: String, mat: String, pos: Vector3, r_top: float, r_bot: float, h: float, rot := Vector3.ZERO) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	_st(layer, mat).append_from(m, 0, Transform3D(Basis.from_euler(rot), pos))


func _cyl(layer: String, mat: String, pos: Vector3, r: float, h: float, rot := Vector3.ZERO) -> void:
	_cone(layer, mat, pos, r, r, h, rot)


## A pipe or rod between two points.
func _rod(layer: String, mat: String, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = d.length()
	m.radial_segments = 8
	m.rings = 1
	var y := d.normalized()
	var ref := Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	_st(layer, mat).append_from(m, 0, Transform3D(Basis(x, y, z), (a + b) * 0.5))


func _sphere(layer: String, mat: String, pos: Vector3, r: float) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	_st(layer, mat).append_from(m, 0, Transform3D(Basis(), pos))


func _ring(layer: String, mat: String, pos: Vector3, rot: Vector3, r_in: float, r_out: float) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	_st(layer, mat).append_from(tm, 0, Transform3D(Basis.from_euler(rot), pos))


func _light(layer: String, pos: Vector3, col: Color, rng_m: float, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.omni_range = rng_m
	l.light_energy = energy
	l.shadow_enabled = false
	_m.add_part(layer, l)


## Rect of a LAYOUT entry [x, y, w, h] in metres (x, z).
func _rect(r: Array) -> Rect2:
	return Rect2(LEN * float(r[0]), BEAM * float(r[1]), LEN * float(r[2]), BEAM * float(r[3]))


func _furn(name: String, r: Rect2, base: float) -> void:
	_m.add_furniture(name, r, base)


## Port (side -1) or starboard (+1) skin at metres x: 0.985 of the half beam.
func _wall_z(x: float, side: float) -> float:
	return side * WALL_K * _m.half_width_at(x)


## A piece hung on the port wall (oilskins, calendar, shelf): it stands out from the skin, facing starboard.
## Hung pieces sit above the floor, so they are registered as floor furniture only for the nav check.
func _hang(x0: float, x1: float, layer: String, mat: String, y0: float, y1: float, depth := 0.08) -> void:
	var xm := 0.5 * (x0 + x1)
	var z0 := _wall_z(xm, -1.0) + 0.03
	_box(layer, mat, x0, x1, y0, y1, z0, z0 + depth)
	_furn("hung " + mat, Rect2(x0, z0, x1 - x0, depth), y0 - FY)


## Wall panel on the port wall (the backing plane), one quad per 0.5 m, facing starboard.
func _wall_panel(x0: float, x1: float, y0: float, y1: float, mat: String) -> void:
	var st := _st("backing", mat)
	var x := x0
	while x < x1 - 0.001:
		var xn := minf(x + 0.5, x1)
		var z0 := _wall_z(x, -1.0) + 0.012
		var z1 := _wall_z(xn, -1.0) + 0.012
		_quad(st, Vector3(x, y0, z0), Vector3(x, y1, z0), Vector3(xn, y1, z1), Vector3(xn, y0, z1),
			Vector3(0.5 * (x + xn), 0.0, -10.0))
		x = xn


## A band or a shelf against the port wall: from the skin out `depth` metres, sliced every 0.5 m so it follows the hull.
func _wall_band(x0: float, x1: float, y0: float, y1: float, depth: float, mat: String, layer := "backing") -> void:
	var x := x0
	while x < x1 - 0.001:
		var xn := minf(x + 0.5, x1)
		var z := _wall_z(0.5 * (x + xn), -1.0) + 0.012
		_box(layer, mat, x, xn, y0, y1, z, z + depth)
		x = xn


## Vertical board joints on the port wall, every `step` metres.
func _seams(x0: float, x1: float, y0: float, y1: float, step: float, mat: String) -> void:
	var x := x0 + step
	while x < x1 - 0.2:
		var z := _wall_z(x, -1.0) + 0.012
		_box("backing", mat, x - 0.008, x + 0.008, y0, y1, z, z + 0.012)
		x += step


## Floor over x0..x1 at height y, out to the hull skins. mode "tile": squares of dz in two colours (cols 0, 1);
## mode "plank": strips of width dz along x, colours changing every 1.5 m so the boards look like different lengths.
func _floor(layer: String, x0: float, x1: float, y: float, mode: String, dz: float, cols: Array) -> void:
	var step := dz if mode == "tile" else 0.5
	var x := x0
	var i := 0
	while x < x1 - 0.001:
		var xn := minf(x + step, x1)
		var xc := 0.5 * (x + xn)
		var la := _wall_z(x, 1.0) - 0.005
		var lb := _wall_z(xn, 1.0) - 0.005
		var lc := _wall_z(xc, 1.0) - 0.005
		var nj := int(ceil(2.0 * lc / dz)) + 1
		for j in nj:
			var z0 := -lc + float(j) * dz
			var z1 := z0 + dz
			var k := 0
			if mode == "tile":
				k = (i + j) % 2
			else:
				k = (j + int(floor(xc / 3.0))) % cols.size()
			_quad(_st(layer, cols[k]), Vector3(x, y, clampf(z0, -la, la)), Vector3(x, y, clampf(z1, -la, la)),
				Vector3(xn, y, clampf(z1, -lb, lb)), Vector3(xn, y, clampf(z0, -lb, lb)), Vector3(xc, y - 1.0, 0.0))
		x = xn
		i += 1


## Square tiles over a plain rectangle, alternating two colours.
func _tiles_rect(layer: String, x0: float, x1: float, z0: float, z1: float, y: float, step: float, mats: Array) -> void:
	var i := 0
	var x := x0
	while x < x1 - 0.001:
		var xn := minf(x + step, x1)
		var j := 0
		var z := z0
		while z < z1 - 0.001:
			var zn := minf(z + step, z1)
			var k := (i + j) % 2
			_quad(_st(layer, mats[k]), Vector3(x, y, z), Vector3(x, y, zn), Vector3(xn, y, zn), Vector3(xn, y, z),
				Vector3(0.5 * (x + xn), y - 1.0, 0.5 * (z + zn)))
			z = zn
			j += 1
		x = xn
		i += 1


# ---------- rooms ----------

func _engine_room() -> void:
	var r := _rect(Data.LAYOUT["below"]["engine_room"])
	var x0 := r.position.x
	var x1 := r.end.x
	_floor("lower", x0 + 0.1, x1 - 0.1, FY + 0.012, "tile", 0.5, ["chk_a", "chk_b"])
	_wall_panel(x0, x1, FY, FY + 0.9, "pale_green_d")
	_wall_panel(x0, x1, FY + 0.9, -0.5, "pale_green")
	_wall_band(x0, x1, FY, FY + 0.12, 0.035, "skirt")
	_seams(x0, x1, FY, -0.5, 0.8, "pale_green_s")
	_light("lower", Vector3(-9.5, -0.9, 0.0), Color("#ffd49a"), 8.0, 4.5)

	# diesel: a stepped block, the crankcase wide and low, the cylinder block narrower on top
	_box("lower", "green", -11.6, -8.0, FY, -1.45, -2.45, -1.0)
	_box("lower", "green_l", -11.3, -8.3, -1.45, -1.0, -2.25, -1.2)
	_furn("diesel", Rect2(-11.6, -2.45, 3.6, 1.45), 0.0)
	# four cylinder heads, each with a brass cap, and a pipe rail along the tops of the caps
	for i in 4:
		var hx := -10.95 + 0.75 * float(i)
		_cyl("lower", "iron", Vector3(hx, -0.85, -1.72), 0.2, 0.3)
		_cyl("lower", "brass", Vector3(hx, -0.65, -1.72), 0.17, 0.1)
	_rod("lower", "steel2", Vector3(-11.2, -0.56, -1.72), Vector3(-8.5, -0.56, -1.72), 0.035)
	# round inspection covers on the starboard face of the crankcase
	for ix in [-10.6, -9.4, -8.6]:
		_cyl("lower", "brass", Vector3(ix, -1.22, -0.99), 0.19, 0.02, Vector3(PI * 0.5, 0.0, 0.0))
		_cyl("lower", "steel2", Vector3(ix, -1.22, -0.97), 0.15, 0.03, Vector3(PI * 0.5, 0.0, 0.0))
	# big red spoked flywheel at the aft end, its axis along x, with a short shaft towards the bulkhead
	var fw := Vector3(-11.95, -1.3, -1.72)
	_ring("lower", "red_bright", fw, Vector3(0.0, 0.0, PI * 0.5), 0.42, 0.56)
	_cyl("lower", "iron", fw, 0.12, 0.24, Vector3(0.0, 0.0, PI * 0.5))
	for k in 6:
		var a := TAU * float(k) / 6.0
		_rod("lower", "red_bright", fw, fw + Vector3(0.0, 0.5 * cos(a), 0.5 * sin(a)), 0.035)
	_rod("lower", "steel2", Vector3(-12.6, -1.3, -1.72), Vector3(-12.0, -1.3, -1.72), 0.08)
	_furn("flywheel", Rect2(-12.05, -2.28, 0.2, 1.12), 0.54)
	# fat black exhaust: a manifold on the port side, a riser, a silencer, and a pipe to the bulkhead
	_rod("lower", "black", Vector3(-11.0, -0.92, -2.1), Vector3(-8.2, -0.92, -2.1), 0.14)
	_rod("lower", "black", Vector3(-8.2, -0.92, -2.1), Vector3(-8.2, -0.62, -2.1), 0.14)
	_cyl("lower", "black", Vector3(-7.3, -0.62, -2.1), 0.24, 1.0, Vector3(0.0, 0.0, PI * 0.5))
	_rod("lower", "black", Vector3(-6.8, -0.62, -2.1), Vector3(-6.45, -0.62, -2.1), 0.14)

	# port wall: a red and a brass pipe run along the wall, valve wheels on them, three round gauges
	var pz := -3.82
	_rod("lower", "red_pipe", Vector3(-12.6, -0.9, pz), Vector3(-6.6, -0.9, pz), 0.06)
	_rod("lower", "brass", Vector3(-12.6, -0.74, pz), Vector3(-6.6, -0.74, pz), 0.05)
	for vx in [-12.2, -11.2, -7.2]:
		_rod("lower", "brass", Vector3(vx, -0.82, pz), Vector3(vx, -0.82, pz + 0.22), 0.03)
		_ring("lower", "red_bright", Vector3(vx, -0.82, pz + 0.3), Vector3(PI * 0.5, 0.0, 0.0), 0.09, 0.13)
	for gx in [-10.4, -9.4, -8.4]:
		var gz := _wall_z(gx, -1.0) + 0.07
		var gp := Vector3(gx, -1.75, gz)
		_cyl("lower", "cream", gp, 0.16, 0.04, Vector3(PI * 0.5, 0.0, 0.0))
		_ring("lower", "brass", gp + Vector3(0.0, 0.0, 0.02), Vector3(PI * 0.5, 0.0, 0.0), 0.15, 0.18)
		_rod("lower", "black", gp + Vector3(0.0, 0.0, 0.03), gp + Vector3(0.07, 0.07, 0.03), 0.012)
	# three red fire buckets on the port wall, on hooks above the floor
	for bx in [-12.4, -11.9, -11.4]:
		var bz := _wall_z(bx, -1.0) + 0.17
		_cone("lower", "red_bright", Vector3(bx, -1.3, bz), 0.15, 0.12, 0.3)
		_ring("lower", "dark", Vector3(bx, -1.15, bz), Vector3.ZERO, 0.12, 0.155)

	# switchboard: a dark panel on the face toward the diesel (x -7.8), two rows of round dials and a row of lamps
	_box("lower", "dark", -7.8, -7.74, -2.3, -0.7, 1.05, 2.8)
	for row in 2:
		var dy := -0.98 - 0.42 * float(row)
		for k in 5:
			var dz := 1.25 + 0.36 * float(k)
			_cyl("lower", "cream", Vector3(-7.72, dy, dz), 0.11, 0.03, Vector3(0.0, 0.0, PI * 0.5))
			_ring("lower", "brass", Vector3(-7.7, dy, dz), Vector3(0.0, 0.0, PI * 0.5), 0.1, 0.13)
			_box("lower", "black", -7.71, -7.68, dy, dy + 0.07, dz - 0.01, dz + 0.01)
	# plain starboard side of the switchboard: a door with a handle and a dark edge
	_box("lower", "steel2", -8.25, -7.85, -2.2, -0.8, 2.85, 2.87)
	_box("lower", "black", -8.31, -8.25, -2.3, -0.7, 2.85, 2.9)
	_box("lower", "black", -7.85, -7.79, -2.3, -0.7, 2.85, 2.9)
	_box("lower", "black", -8.25, -7.85, -2.3, -2.2, 2.85, 2.9)
	_sphere("lower", "brass", Vector3(-8.1, -1.5, 2.9), 0.035)
	var lamp_mats := ["lamp_g", "lamp_a", "lamp_r", "lamp_g", "lamp_a"]
	for k in 5:
		_sphere("lower", lamp_mats[k], Vector3(-7.74, -1.82, 1.25 + 0.36 * float(k)), 0.05)

	# tool rack on the bulkhead, with tools on its shelves
	_box("lower", "wood2", -6.62, -6.46, FY, -1.9, 0.3, 2.5)
	for sy in [-2.0, -1.6, -1.2]:
		_box("lower", "wood2", -6.7, -6.44, sy, sy + 0.04, 0.3, 2.5)
		_box("lower", "steel2", -6.6, -6.5, sy + 0.04, sy + 0.2, 0.5 + float(sy + 2.0) * 0.5, 0.6 + float(sy + 2.0) * 0.5)
	_furn("tool rack", Rect2(-6.7, 0.3, 0.26, 2.2), 0.4)
	# a blue oil drum hugging the aft bulkhead
	_cyl("lower", "blue_tin", Vector3(-12.53, FY + 0.3, -3.0), 0.13, 0.6)
	_furn("oil drum", Rect2(-12.66, -3.13, 0.26, 0.26), 0.0)


func _ice_hold() -> void:
	var r := _rect(Data.LAYOUT["below"]["ice_hold"])
	var x0 := r.position.x
	var x1 := r.end.x
	_floor("lower", x0 + 0.1, x1 - 0.1, FY + 0.012, "plank", 0.3, ["ice_fl_a", "ice_fl_b", "ice_fl_a"])
	_wall_panel(x0, x1, FY, FY + 0.9, "ice_wall_low")
	_wall_panel(x0, x1, FY + 0.9, -0.5, "ice_wall")
	_wall_band(x0, x1, FY, FY + 0.12, 0.035, "skirt")
	_wall_band(x0, x1, FY + 0.9, FY + 0.95, 0.03, "white_frame")
	_seams(x0, x1, FY, -0.5, 0.5, "seam_w")
	# white board frames: an upright every 1.6 m on the port wall
	var fx := x0 + 0.8
	while fx < x1 - 0.2:
		var fz := _wall_z(fx, -1.0) + 0.012
		_box("backing", "white_frame", fx - 0.05, fx + 0.05, FY, -0.5, fz, fz + 0.04)
		fx += 1.6
	_light("lower", Vector3(-3.0, -1.2, 0.0), Color("#bfe6ff"), 9.0, 2.0)

	# white boards on the forward and aft bulkheads of the hold
	var bz := _wall_z(-6.4, 1.0)
	_box("lower", "white_board", -6.36, -6.335, FY, BULK_TOP, -bz, bz)
	var bz2 := _wall_z(0.7, 1.0)
	_box("lower", "white_board", 0.595, 0.62, FY, BULK_TOP, -bz2, bz2)

	# ice pens: cladding boards just outside each face, a white cap rail round the top, ice heaped above the rim
	var bins: Array = Data.LAYOUT["below"]["ice_bins"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731
	for bn in bins:
		var pr := _rect(bn)
		var px0 := pr.position.x
		var px1 := pr.end.x
		var za := pr.position.y
		var zb := pr.end.y
		_box("lower", "white_board", px0, px1, FY, -1.0, za - 0.03, za)
		_box("lower", "white_board", px0, px1, FY, -1.0, zb, zb + 0.03)
		_box("lower", "white_board", px0 - 0.03, px0, FY, -1.0, za, zb)
		_box("lower", "white_board", px1, px1 + 0.03, FY, -1.0, za, zb)
		_box("lower", "white_frame", px0 - 0.03, px1 + 0.03, -1.04, -0.96, za - 0.06, za - 0.03)
		_box("lower", "white_frame", px0 - 0.03, px1 + 0.03, -1.04, -0.96, zb + 0.03, zb + 0.06)
		_box("lower", "white_frame", px0 - 0.06, px0 - 0.03, -1.04, -0.96, za - 0.03, zb + 0.03)
		_box("lower", "white_frame", px1 + 0.03, px1 + 0.06, -1.04, -0.96, za - 0.03, zb + 0.03)
		var gx := px0 + 0.6
		while gx < px1 - 0.3:
			_box("lower", "wood_dk", gx - 0.006, gx + 0.006, FY + 0.1, -1.02, za - 0.036, za - 0.031)
			_box("lower", "wood_dk", gx - 0.006, gx + 0.006, FY + 0.1, -1.02, zb + 0.031, zb + 0.036)
			gx += 0.6
		# solid mound of ice under the chunks, so no gaps show between them
		_box("lower", "ice_mound", px0 + 0.12, px1 - 0.12, FY + 0.05, -0.78, za + 0.12, zb - 0.12)
		# ice: 56 irregular chunks per pen, rotated, heaped to about 0.45 m above the rim at the middle
		var cx := 0.5 * (px0 + px1)
		var cz := 0.5 * (za + zb)
		var hx := 0.5 * (px1 - px0) * 0.9
		var hz := 0.5 * (zb - za) * 0.9
		for n in 56:
			var ix := cx + rng.randf_range(-hx, hx)
			var iz := cz + rng.randf_range(-hz, hz)
			var u := (ix - cx) / hx
			var v := (iz - cz) / hz
			var rr := clampf(sqrt(u * u + v * v) / 1.41, 0.0, 1.0)
			var iy := -0.84 + 0.3 * (1.0 - rr)
			var h := Vector3(rng.randf_range(0.1, 0.18), rng.randf_range(0.07, 0.12), rng.randf_range(0.09, 0.16))
			var b := Basis.from_euler(Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU)))
			var mat := "ice_w" if rng.randf() < 0.6 else "ice_b"
			_obox("lower", mat, Vector3(ix, iy, iz), h, b)
		# three big fish on the top of each heap
		var spots := [[cx - 2.2, cz - 0.4, 0.25], [cx + 0.2, cz + 0.25, -0.4], [cx + 2.0, cz - 0.3, 0.9]]
		for sp in spots:
			_fish(Vector3(float(sp[0]), -0.3, float(sp[1])), float(sp[2]))

	# wooden ladder hung on the ice side of the aft bulkhead, up to the deck
	var lx0 := -6.36
	var lx1 := -6.18
	var lz0 := 0.2
	var lz1 := 0.8
	_box("lower", "wood2", lx0, lx1, FY, -0.3, lz0, lz0 + 0.04)
	_box("lower", "wood2", lx0, lx1, FY, -0.3, lz1 - 0.04, lz1)
	var ry := FY + 0.35
	while ry < -0.3:
		_box("lower", "wood", lx0, lx1, ry - 0.02, ry + 0.02, lz0, lz1)
		ry += 0.3
	_furn("ladder", Rect2(lx0, lz0, lx1 - lx0, lz1 - lz0), 0.0)


## One fish, about 1 m long, head to +x before the yaw: a tapered silver body, a dark blue back and a tail fin.
func _fish(pos: Vector3, yaw: float) -> void:
	var rb := Basis(Vector3.UP, yaw)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.13
	cm.height = 1.0
	cm.radial_segments = 10
	cm.rings = 1
	_st("lower", "fish_belly").append_from(cm, 0, Transform3D(rb * Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5)), pos))
	var bm := BoxMesh.new()
	bm.size = Vector3(0.84, 0.07, 0.14)
	_st("lower", "fish_back").append_from(bm, 0, Transform3D(rb, pos + rb * Vector3(0.0, 0.1, 0.0)))
	var fm := BoxMesh.new()
	fm.size = Vector3(0.18, 0.22, 0.02)
	_st("lower", "fish_back").append_from(fm, 0, Transform3D(rb, pos + rb * Vector3(-0.56, 0.02, 0.0)))


func _crew_quarters() -> void:
	var r := _rect(Data.LAYOUT["below"]["crew_quarters"])
	var x0 := r.position.x
	var x1 := r.end.x
	_floor("lower", x0 + 0.05, x1 - 0.05, FY + 0.012, "plank", 0.25, ["wood_a", "wood_b", "wood_c"])
	_wall_panel(x0, x1, FY, FY + 0.9, "honey_d")
	_wall_panel(x0, x1, FY + 0.9, -0.5, "honey")
	_wall_band(x0, x1, FY, FY + 0.12, 0.035, "skirt")
	_wall_band(x0, x1, FY + 0.9, FY + 0.93, 0.03, "wood2")
	_seams(x0, x1, FY, -0.5, 0.6, "honey_s")
	_light("lower", Vector3(6.0, -0.95, 0.0), Color("#ffcf8a"), 9.0, 4.4)

	# bunks: the pillow at the head end, a sea chest under each bunk (inside the bunk's footprint)
	for bk in Data.LAYOUT["below"]["bunks"]:
		var bx0: float = bk[0] * LEN
		var bx1: float = (bk[0] + bk[2]) * LEN
		var bz0: float = bk[1] * BEAM
		var bz1: float = (bk[1] + bk[3]) * BEAM
		_box("lower", "pillow", bx0 + 0.15, bx0 + 0.55, -1.75, -1.66, bz0 + 0.3, bz1 - 0.3)
		_box("lower", "chest", bx0 + 0.2, bx1 - 0.2, FY, -2.05, bz0 + 0.2, bz1 - 0.2)
		_furn("sea chest", Rect2(bx0 + 0.2, bz0 + 0.2, bx1 - bx0 - 0.4, bz1 - bz0 - 0.4), 0.0)

	# upper bunks cantilevered from the port wall over the two aft bunk spaces, with curtains hanging from their fronts
	var ubunks := [[5.28, 7.59, "blanket_r"], [7.92, 10.23, "blanket_b"]]
	for ub in ubunks:
		var ax0: float = ub[0]
		var ax1: float = ub[1]
		var zw := _wall_z(0.5 * (ax0 + ax1), -1.0)
		_wall_band(ax0, ax1, -1.25, -1.19, 0.85, "wood2", "lower")
		_wall_band(ax0 + 0.05, ax1 - 0.05, -1.19, -1.12, 0.7, String(ub[2]), "lower")
		_box("lower", "wood2", ax0 + 0.03, ax0 + 0.09, -1.31, -1.25, zw + 0.02, zw + 0.85)
		_box("lower", "wood2", ax1 - 0.09, ax1 - 0.03, -1.31, -1.25, zw + 0.02, zw + 0.85)
		_box("lower", "curt", ax0 + 0.05, ax1 - 0.05, -1.46, -1.25, zw + 0.83, zw + 0.85)
		_furn("upper bunk curtain", Rect2(ax0 + 0.05, zw + 0.83, ax1 - ax0 - 0.1, 0.02), 0.94)

	# iron stove in front of the wall panel, in the corner by the forward bulkhead, its pipe up to the deck
	var sx0 := 0.82
	var sx1 := 1.42
	var sz0 := _wall_z(1.1, -1.0) + 0.03
	var sz1 := sz0 + 0.25
	_box("lower", "iron", sx0, sx1, FY, FY + 0.6, sz0, sz1)
	_box("lower", "dark", sx0 - 0.02, sx1 + 0.02, FY + 0.6, FY + 0.64, sz0 - 0.01, sz1 + 0.01)
	_box("lower", "dark", sx0 + 0.15, sx1 - 0.15, FY + 0.12, FY + 0.36, sz1, sz1 + 0.02)
	_rod("lower", "steel2", Vector3(1.12, FY + 0.64, sz0 + 0.12), Vector3(1.12, -0.25, sz0 + 0.12), 0.05)
	_furn("iron stove", Rect2(sx0, sz0, sx1 - sx0, sz1 - sz0), 0.0)

	# round wall clock, a calendar with a red sun, a shrine shelf with paper streamers, yellow oilskins
	var cz := _wall_z(1.75, -1.0) + 0.04
	_cyl("lower", "cream", Vector3(1.75, -1.4, cz), 0.2, 0.03, Vector3(PI * 0.5, 0.0, 0.0))
	_ring("lower", "dark", Vector3(1.75, -1.4, cz + 0.01), Vector3(PI * 0.5, 0.0, 0.0), 0.19, 0.23)
	_box("lower", "black", 1.74, 1.76, -1.4, -1.28, cz + 0.03, cz + 0.04)
	_box("lower", "black", 1.75, 1.9, -1.41, -1.39, cz + 0.03, cz + 0.04)
	_furn("hung clock", Rect2(1.52, cz - 0.02, 0.46, 0.06), 0.8)
	_hang(2.1, 2.75, "lower", "wood2", -1.75, -1.1, 0.02)
	_hang(2.13, 2.72, "lower", "paper", -1.72, -1.13, 0.03)
	_cyl("lower", "sun_red", Vector3(2.42, -1.42, _wall_z(2.42, -1.0) + 0.07), 0.14, 0.02, Vector3(PI * 0.5, 0.0, 0.0))
	_hang(4.25, 4.7, "lower", "yellow", -1.7, -1.0, 0.1)
	_hang(4.25, 4.7, "lower", "dark", -1.05, -0.95, 0.1)
	_hang(4.78, 5.22, "lower", "yellow", -1.7, -1.0, 0.1)
	_hang(4.78, 5.22, "lower", "dark", -1.05, -0.95, 0.1)
	_hang(3.25, 3.9, "lower", "shrine", -1.32, -1.28, 0.15)
	_hang(3.4, 3.65, "lower", "shrine", -1.28, -1.1, 0.1)
	for sx in [3.3, 3.45, 3.6]:
		var zs := _wall_z(sx, -1.0) + 0.2
		_box("lower", "paper", sx, sx + 0.03, -1.3, -0.98, zs, zs + 0.01)

	# wall table with a red cloth, a kettle and cups big enough to see, on wall brackets
	var tx0 := 2.95
	var tx1 := 4.15
	var tzw := _wall_z(3.55, -1.0)
	_box("lower", "wood2", tx0, tx1, -1.7, -1.66, tzw + 0.02, tzw + 0.25)
	_box("lower", "red_cloth", tx0 - 0.02, tx1 + 0.02, -1.66, -1.64, tzw + 0.02, tzw + 0.27)
	_box("lower", "red_cloth", tx0 - 0.02, tx1 + 0.02, -1.9, -1.64, tzw + 0.25, tzw + 0.27)
	_box("lower", "dark", tx0 + 0.12, tx0 + 0.16, -1.8, -1.7, tzw + 0.01, tzw + 0.2)
	_box("lower", "dark", tx1 - 0.16, tx1 - 0.12, -1.8, -1.7, tzw + 0.01, tzw + 0.2)
	_furn("wall table", Rect2(tx0, tzw + 0.02, tx1 - tx0, 0.23), 0.72)
	_cyl("lower", "steel2", Vector3(3.25, -1.54, tzw + 0.14), 0.11, 0.22)
	_rod("lower", "steel2", Vector3(3.36, -1.58, tzw + 0.14), Vector3(3.46, -1.48, tzw + 0.14), 0.025)
	for cx in [3.5, 3.66, 3.82]:
		_cyl("lower", "teacup", Vector3(cx, -1.6, tzw + 0.14), 0.065, 0.12)

	# hanging lamp over the aisle: a rod from the deckhead, a brass shade and a warm bulb
	_rod("lower", "steel2", Vector3(6.0, -0.02, 0.0), Vector3(6.0, -0.6, 0.0), 0.012)
	_cone("lower", "brass", Vector3(6.0, -0.72, 0.0), 0.1, 0.22, 0.2)
	_sphere("lower", "lamp_warm", Vector3(6.0, -0.9, 0.0), 0.07)


func _stores() -> void:
	var r := _rect(Data.LAYOUT["below"]["aft_stores"])
	var x0 := r.position.x
	var x1 := r.end.x
	_floor("lower", x0 + 0.05, x1 - 0.05, FY + 0.012, "plank", 0.3, ["wood_a", "wood_b", "wood_c"])
	_wall_panel(x0, x1, FY, FY + 0.9, "wood_dark")
	_wall_panel(x0, x1, FY + 0.9, -0.5, "wood_grey")
	_wall_band(x0, x1, FY, FY + 0.12, 0.035, "skirt")
	_seams(x0, x1, FY, -0.5, 0.7, "wood_dk")
	_light("lower", Vector3(-14.1, -0.9, 0.0), Color("#ffd49a"), 7.0, 3.6)

	var racks: Array = Data.LAYOUT["below"]["stores_racks"]
	for rk in racks:
		var rx0: float = rk[0] * LEN
		var rx1: float = (rk[0] + rk[2]) * LEN
		var rz0: float = rk[1] * BEAM
		var rz1: float = (rk[1] + rk[3]) * BEAM
		# shelving: four posts and three shelves, each shelf 0.06 thick so it covers the model's own boards
		for px in [rx0 + 0.05, rx1 - 0.05]:
			for pz in [rz0 + 0.05, rz1 - 0.05]:
				_box("lower", "wood2", px - 0.04, px + 0.04, FY, -1.1, pz - 0.04, pz + 0.04)
		for h in [-2.0, -1.6, -1.2]:
			_box("lower", "wood", rx0, rx1, h - 0.005, h + 0.055, rz0, rz1)
		var zc := rz0 + 0.85
		# top shelf: two rope coils, one on the other
		_ring("lower", "rope2", Vector3(rx0 + 0.5, -1.085, zc), Vector3.ZERO, 0.07, 0.13)
		_ring("lower", "rope2", Vector3(rx0 + 0.5, -1.015, zc), Vector3.ZERO, 0.07, 0.13)
		_ring("lower", "rope2", Vector3(rx0 + 1.2, -1.085, zc), Vector3.ZERO, 0.07, 0.13)
		# middle shelf: three green glass floats, each in a net of two rope rings
		for fx in [rx0 + 0.4, rx0 + 0.85, rx0 + 1.3]:
			var fy := -1.545 + 0.13
			_sphere("lower", "glass_green", Vector3(fx, fy, zc), 0.13)
			_ring("lower", "rope2", Vector3(fx, fy, zc), Vector3(PI * 0.5, 0.0, 0.0), 0.13, 0.15)
			_ring("lower", "rope2", Vector3(fx, fy, zc), Vector3(0.0, 0.0, PI * 0.5), 0.13, 0.15)
		# lower shelf: red and blue paint tins
		_cyl("lower", "tin", Vector3(rx0 + 0.4, -1.845, zc), 0.1, 0.2)
		_cyl("lower", "tin", Vector3(rx0 + 0.7, -1.845, zc), 0.1, 0.2)
		_cyl("lower", "blue_tin", Vector3(rx0 + 1.0, -1.845, zc), 0.1, 0.2)
		_cyl("lower", "blue_tin", Vector3(rx0 + 1.3, -1.845, zc), 0.1, 0.2)
	for rk in racks:
		_furn("rack", Rect2(rk[0] * LEN, rk[1] * BEAM, rk[2] * LEN, rk[3] * BEAM), 0.0)

	# floor stores in the 0.3 m column between the stern and the racks (outside the walkable cells):
	# a crate stack and a tin at z -3.3..-2.1, a sack and two tins at z 2.0..3.2
	_box("lower", "wood2", -15.3, -15.02, FY, FY + 0.4, -3.3, -2.5)
	_box("lower", "wood2", -15.29, -15.03, FY + 0.4, FY + 0.8, -3.29, -2.51)
	_box("lower", "wood_dk", -15.25, -15.07, FY + 0.06, FY + 0.34, -2.51, -2.49)
	_box("lower", "wood_dk", -15.25, -15.07, FY + 0.46, FY + 0.74, -2.51, -2.49)
	_furn("stores crate", Rect2(-15.3, -3.3, 0.28, 0.8), 0.0)
	_furn("stores crate", Rect2(-15.29, -3.29, 0.26, 0.78), 0.4)
	_cyl("lower", "tin", Vector3(-15.18, FY + 0.1, -2.2), 0.1, 0.2)
	_furn("stores tin", Rect2(-15.28, -2.3, 0.2, 0.2), 0.0)
	_box("lower", "sack", -15.3, -15.05, FY, FY + 0.38, 2.0, 2.5)
	_furn("stores sack", Rect2(-15.3, 2.0, 0.25, 0.5), 0.0)
	_cyl("lower", "tin", Vector3(-15.18, FY + 0.1, 2.75), 0.1, 0.2)
	_furn("stores tin", Rect2(-15.28, 2.65, 0.2, 0.2), 0.0)
	_cyl("lower", "blue_tin", Vector3(-15.18, FY + 0.1, 3.05), 0.1, 0.2)
	_furn("stores tin", Rect2(-15.28, 2.95, 0.2, 0.2), 0.0)


func _forepeak() -> void:
	var r := _rect(Data.LAYOUT["below"]["forepeak"])
	var x0 := r.position.x
	var x1 := r.end.x
	_floor("lower", x0 + 0.05, x1 - 0.05, FY + 0.012, "plank", 0.25, ["wood2", "wood_b", "wood_c"])
	_wall_panel(x0, x1, FY, FY + 0.9, "wood_dark")
	_wall_panel(x0, x1, FY + 0.9, -0.5, "wood2")
	_wall_band(x0, x1, FY, FY + 0.12, 0.035, "skirt")
	_light("lower", Vector3(12.9, -0.9, 0.0), Color("#ffd49a"), 6.0, 3.0)

	# chain heap against the port hull: a dark base sloping up to 0.6 m at x 12.3, 60 rings of 0.28 m (tube 0.05)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	var cx0 := 11.7
	var cx1 := 12.9
	var peakx := 12.3
	var sx := cx0
	while sx < cx1 - 0.001:
		var sxn := minf(sx + 0.2, cx1)
		var sc := 0.5 * (sx + sxn)
		var hgt := 0.6 * (1.0 - absf(sc - peakx) / 0.6)
		var zw := _wall_z(sc, -1.0)
		_box("lower", "chain_base", sx, sxn, FY, FY + maxf(0.8 * hgt, 0.05), zw + 0.01, zw + 0.25)
		_furn("chain heap", Rect2(sx, zw + 0.01, sxn - sx, 0.24), 0.0)
		sx = sxn
	for k in 60:
		var cx := rng.randf_range(cx0, cx1)
		var hmax := 0.6 * (1.0 - absf(cx - peakx) / 0.6)
		var cy := FY + 0.06 + rng.randf_range(0.0, maxf(hmax, 0.05))
		var cz := _wall_z(cx, -1.0) + rng.randf_range(0.15, 0.16)
		_ring("lower", "chain", Vector3(cx, cy, cz),
			Vector3(rng.randf_range(0.0, PI), rng.randf_range(0.0, PI), rng.randf_range(0.0, PI)), 0.04, 0.14)
	# rope coil hung on the port wall, its plane parallel to the hull
	_ring("lower", "rope2", Vector3(13.1, -1.2, _wall_z(13.1, -1.0) + 0.12), Vector3(PI * 0.5, 0.0, 0.0), 0.1, 0.2)
	# rust-red chain pipe from the deck down into the heap
	var zp := _wall_z(14.0, -1.0) + 0.12
	_rod("lower", "red_pipe", Vector3(14.0, -0.02, zp), Vector3(14.0, FY + 0.25, zp), 0.1)
	_furn("chain pipe", Rect2(13.9, _wall_z(14.0, -1.0) + 0.02, 0.2, 0.2), 0.0)

	# spare anchor hung on the forward face of the aft bulkhead, its shank up
	var ax := 11.16
	var az := -1.6
	_rod("lower", "steel2", Vector3(ax, -2.2, az), Vector3(ax, -0.9, az), 0.045)
	_ring("lower", "steel2", Vector3(ax, -0.84, az), Vector3(0.0, 0.0, PI * 0.5), 0.07, 0.11)
	_rod("lower", "steel2", Vector3(ax, -1.2, az - 0.3), Vector3(ax, -1.2, az + 0.3), 0.04)
	_rod("lower", "steel2", Vector3(ax, -2.2, az), Vector3(ax, -2.05, az - 0.25), 0.04)
	_rod("lower", "steel2", Vector3(ax, -2.2, az), Vector3(ax, -2.05, az + 0.25), 0.04)
	_box("lower", "steel2", ax, ax + 0.02, -2.1, -2.0, az - 0.3, az - 0.2)
	_box("lower", "steel2", ax, ax + 0.02, -2.1, -2.0, az + 0.2, az + 0.3)
	_furn("spare anchor", Rect2(11.1, az - 0.3, 0.2, 0.6), 0.2)


## The empty white room under the bridge, at main deck level: the bridge's lower block (x 3.3 to 7.92, z +-1.26).
## Its pieces are on the "wh" layer like the lower block, so they show on the main deck and in the cutaway.
func _galley() -> void:
	var gx0 := 3.42
	var gx1 := 7.8
	var gz0 := -1.14
	var gz1 := 1.14
	_tiles_rect("wh", gx0, gx1, gz0, gz1, 0.012, 0.3, ["chk_a", "chk_b"])
	# walls: a darker lower half and a skirting on the port wall, and on the aft wall
	_box("wh", "galley_low", gx0, gx1, 0.12, 0.9, gz0, gz0 + 0.02)
	_box("wh", "chk_b", gx0, gx1, 0.0, 0.12, gz0, gz0 + 0.03)
	_box("wh", "galley_low", gx0, gx0 + 0.02, 0.12, 0.9, gz0, gz1)
	# door frame on the port wall, with a door leaf in it and a handle
	_box("wh", "wood2", 4.05, 4.13, 0.0, 2.1, gz0, gz0 + 0.04)
	_box("wh", "wood2", 4.67, 4.75, 0.0, 2.1, gz0, gz0 + 0.04)
	_box("wh", "wood2", 4.05, 4.75, 2.02, 2.1, gz0, gz0 + 0.04)
	_box("wh", "honey", 4.13, 4.67, 0.0, 2.02, gz0, gz0 + 0.02)
	_sphere("wh", "brass", Vector3(4.6, 1.0, gz0 + 0.04), 0.03)
	# round window on the port wall: a brass ring and a green glass disc
	_ring("wh", "brass", Vector3(6.4, 1.5, gz0 + 0.02), Vector3(PI * 0.5, 0.0, 0.0), 0.19, 0.23)
	_cyl("wh", "glass2", Vector3(6.4, 1.5, gz0 + 0.02), 0.2, 0.02, Vector3(PI * 0.5, 0.0, 0.0))

	# shelf with bowls on the aft wall: cream and blue bowls
	_box("wh", "wood2", gx0, 3.72, 1.4, 1.44, -1.0, -0.2)
	for bz in [-0.85, -0.6, -0.35]:
		_cyl("wh", "cream", Vector3(3.56, 1.5, bz), 0.08, 0.07)
	_cyl("wh", "bowl_blue", Vector3(3.56, 1.5, -0.47), 0.08, 0.07)
	_cyl("wh", "bowl_blue", Vector3(3.56, 1.5, -0.22), 0.08, 0.07)

	# stove on the port side: an iron range with a big pot, a rice kettle (a wooden tub with a lid) and a pipe up
	_box("wh", "iron", 6.9, 7.7, 0.0, 0.85, -1.12, -0.68)
	_box("wh", "dark", 6.88, 7.72, 0.85, 0.88, -1.14, -0.66)
	_box("wh", "dark", 7.0, 7.6, 0.2, 0.5, -0.68, -0.66)
	_cyl("wh", "steel2", Vector3(7.2, 1.01, -0.84), 0.16, 0.26)
	_cyl("wh", "dark", Vector3(7.2, 1.16, -0.84), 0.17, 0.03)
	_cyl("wh", "honey", Vector3(7.55, 1.0, -0.9), 0.12, 0.22)
	_cyl("wh", "cream", Vector3(7.55, 1.13, -0.9), 0.13, 0.03)
	_rod("wh", "steel2", Vector3(6.98, 0.88, -1.0), Vector3(6.98, 2.28, -1.0), 0.06)
	_furn("galley stove", Rect2(6.9, -1.12, 0.8, 0.44), 0.0)

	# bench and sink along the starboard side, with a red bucket on the work top
	_box("wh", "wood", 4.6, 6.0, 0.84, 0.9, 0.45, 0.95)
	for lx in [4.65, 5.9]:
		for lz in [0.5, 0.9]:
			_box("wh", "wood2", lx, lx + 0.06, 0.0, 0.84, lz, lz + 0.06)
	_box("wh", "steel2", 5.05, 5.45, 0.9, 0.93, 0.55, 0.85)
	_rod("wh", "brass", Vector3(5.25, 0.93, 0.5), Vector3(5.25, 1.15, 0.5), 0.025)
	_rod("wh", "brass", Vector3(5.25, 1.15, 0.5), Vector3(5.25, 1.15, 0.6), 0.025)
	_cyl("wh", "red_bright", Vector3(5.8, 0.99, 0.7), 0.1, 0.14)
	_furn("galley bench", Rect2(4.6, 0.45, 1.4, 0.5), 0.0)

	# small table with two cups
	_box("wh", "wood", 6.0, 6.6, 0.72, 0.76, -0.35, 0.25)
	for tx in [6.02, 6.54]:
		for tz in [-0.33, 0.2]:
			_box("wh", "wood2", tx, tx + 0.05, 0.0, 0.72, tz, tz + 0.05)
	_cyl("wh", "teacup", Vector3(6.2, 0.8, -0.1), 0.06, 0.1)
	_cyl("wh", "teacup", Vector3(6.4, 0.8, 0.05), 0.06, 0.1)
	_furn("galley table", Rect2(6.0, -0.35, 0.6, 0.6), 0.0)

	_light("wh", Vector3(5.6, 1.9, 0.0), Color("#ffd49a"), 6.0, 3.0)


# ---------- bridge ----------

func _bridge() -> void:
	# wall radio set with dials on the port wall, at 1.0 m above the bridge floor (the floor is 2.4)
	_box("wh", "dark", 4.5, 5.2, 3.4, 3.9, -1.14, -1.0)
	_sphere("wh", "brass", Vector3(4.7, 3.7, -1.05), 0.05)
	_sphere("wh", "brass", Vector3(5.0, 3.7, -1.05), 0.05)
	_furn("wall radio", Rect2(4.5, -1.14, 0.7, 0.14), 1.0)
	# chart table on a wall bracket at 0.92 m, a chart on it, and a brass binnacle on top
	_box("wh", "wood", 5.5, 6.5, 3.32, 3.36, -1.14, -0.95)
	_box("wh", "cream", 5.6, 6.4, 3.36, 3.37, -1.12, -1.0)
	_cyl("wh", "brass", Vector3(5.9, 3.62, -1.07), 0.12, 0.5)
	_sphere("wh", "brass", Vector3(5.9, 3.95, -1.07), 0.13)
	_furn("chart table", Rect2(5.5, -1.14, 1.0, 0.19), 0.92)
	# engine telegraph on the starboard wall, a bracket at 0.95 m
	_box("wh_s", "brass", 6.3, 6.7, 3.35, 3.6, 1.0, 1.14)
	_cyl("wh_s", "black", Vector3(6.5, 3.62, 1.07), 0.04, 0.2)
	_furn("telegraph", Rect2(6.3, 1.0, 0.4, 0.14), 0.95)
