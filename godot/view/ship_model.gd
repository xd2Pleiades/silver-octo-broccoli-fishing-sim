class_name ShipModel
extends Node3D
## 3D model of the 1962 wooden longliner, built from code in local metres.
## Sim (x, y) becomes local (x, z). Bow is +x, starboard is +z, deck planks at y = 0.
## Layout numbers come from Data.LAYOUT. Rects in LAYOUT are fractions of the ship
## length (x, w) and beam (y, h), measured from the ship centre.
## Layers (node groups by name, used by set_view_level and set_cutaway):
##   hull, below: always shown. main: deck, fittings, hatches, port rail pieces (above y 0).
##   hull_s: starboard hull sides below the deck line, keel, transom starboard half (cut away).
##   side_s: starboard hull pieces above the deck line: sheer band, strakes, scuppers, name (cut away).
##   bulwark / bulwark_s: port and starboard bulwarks and gangway. bulwark_s is cut away.
##   wh: wheelhouse walls, floor and interior, aft half. front: fore half of wheelhouse walls.
##   wh_s / front_s: starboard wheelhouse wall, window and buoy (cut away).
##   roof: bridge roof, masts, aerials and mast lamps. roof_plate: the roof slab (cut away).
##   lower: warm light for the lower deck. cut: red cut edge, backing: inner port wall (cutaway only).

const LEN := 33.0            # 1650 * Data.U
const BEAM := 8.4            # 420 * Data.U
const KEEL_Y := -3.2
const N_STA := 40
const DECK_Z := 8            # deck cells across the beam (for stains)
## Hull segments between the 14 ring points: P0 top, P1 deck, P2 boot-top top, P3 boot-top bottom,
## P4 black line, P5 lower side, P6 keel, then the same on starboard in reverse.
const SEG := ["white", "white", "red", "black", "red", "dark", "dark", "dark", "red", "black", "red", "white", "white"]
const HATCH_OPEN := 1.9
const LABEL_PX := 0.0009         # Label3D pixel size: names keep a constant size on screen
const MAIN_LABEL_M := 45.0       # main-deck names show only within this distance of the camera
const BULK_TOP := -1.3           # top of the lower-deck bulkheads (metres): 1.1 m above the floor

var MATS := {
	"white": [Color("#d8d2c4"), 0.75, 0.0],
	"red": [Color("#a63d2f"), 0.8, 0.0],
	"cut_red": [Color("#4e1310"), 0.95, 0.0],
	"switch": [Color("#2a3137"), 0.5, 0.3],
	"timber_dark": [Color("#3b2c20"), 0.9, 0.0],
	"sheer": [Color("#1f3b2c"), 0.7, 0.0],
	"dark": [Color("#2b2118"), 0.9, 0.0],
	"black": [Color("#1a1a1a"), 0.6, 0.2],
	"cap": [Color("#4a3a2a"), 0.7, 0.0],
	"steel": [Color("#8d9399"), 0.45, 0.6],
	"coaming": [Color("#6f757b"), 0.6, 0.4],
	"orange": [Color("#d9732b"), 0.6, 0.0],
	"glass": [Color("#2a3d4a"), 0.15, 0.3],
	"roof": [Color("#3a3f44"), 0.8, 0.1],
	"rope": [Color("#9a8a62"), 0.95, 0.0],
	"wood": [Color("#6b5640"), 0.85, 0.0],
	"rubbing": [Color("#6e5840"), 0.8, 0.0],
	"bunk": [Color("#5b4a38"), 0.9, 0.0],
	"blanket": [Color("#3d5a80"), 0.95, 0.0],
	"blanket2": [Color("#7a3b32"), 0.95, 0.0],
	"blanket3": [Color("#4c6b4a"), 0.95, 0.0],
	"blanket4": [Color("#8a6b3a"), 0.95, 0.0],
	"floor": [Color("#5c5448"), 0.9, 0.0],
	"engine": [Color("#33383d"), 0.5, 0.5],
	"ice": [Color("#a9d4e8"), 0.25, 0.0],
	"boat": [Color("#e4e0d6"), 0.6, 0.0],
	"canvas": [Color("#c8bfa8"), 0.95, 0.0],
	"float": [Color("#e07a2a"), 0.5, 0.0],
	"wire": [Color("#222222"), 0.5, 0.0],
	"rust": [Color("#6d3f22"), 0.9, 0.0],
	"lamp_warm": [Color("#ffc46a"), 1.0, 0.0],
	"lamp_white": [Color("#fff6e0"), 1.0, 0.0],
	"lamp_red": [Color("#ff2a1a"), 1.0, 0.0],
	"lamp_green": [Color("#22ff44"), 1.0, 0.0],
}

var _sts: Dictionary = {}       # "layer|mat" -> SurfaceTool
var _layers: Dictionary = {}    # layer -> Array of Node3D
var _mats: Dictionary = {}      # key -> StandardMaterial3D
var _wood: ShaderMaterial = null
var _lamp_mats: Array = []      # emissive materials switched by set_lamps
var _lights: Array = []         # OmniLight3D nodes that follow set_lamps
var _hatch_nodes: Dictionary = {}
var _built := false
var furniture: Array = []       # [{name, rect (metres x, z), base (metres above the floor)}] for the nav check
var _level: int = 0             # view level from set_view_level
var _cut := false               # starboard cutaway on (set_cutaway)
var _labels_on := true          # room names on (set_room_labels)
var _room_labels: Array = []    # [{room, text, lvl, pos, node}] of Label3D room names

## Layers hidden by each view level, when the cutaway is off. The lower deck is under the closed main deck
## on levels 0 and 1, so it is not drawn there (saves its draw calls; the cutaway shows it).
const LEVEL_HIDE := {
	1: ["roof", "roof_plate", "wh_top", "wh_top_s", "below"],
	0: ["wh_low", "wh_low_s", "below"],
	-1: ["main", "bulwark", "bulwark_s", "side_s", "wh", "wh_s", "front", "front_s", "roof", "roof_plate",
		"wh_top", "wh_top_s", "wh_low", "wh_low_s"],
}
## Starboard layers hidden by the cutaway (they hide the view from starboard).
const CUT_HIDE := ["hull_s", "side_s", "bulwark_s", "wh_s", "front_s", "roof_plate", "wh_top_s", "wh_low", "wh_low_s"]
## Layers shown only in the cutaway.
const CUT_ONLY := ["cut", "backing"]


# ---------- public API ----------

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for r in _room_labels:
		if int(r["lvl"]) != Data.MAIN or not _label_on(r):
			continue
		var near := cam.global_position.distance_to((r["node"] as Label3D).global_position) <= MAIN_LABEL_M
		(r["node"] as Label3D).visible = near
		(r["plate"] as Sprite3D).visible = near


func build() -> void:
	if _built:
		return
	_built = true
	set_process(true)
	for k in ["hull", "hull_s", "main", "side_s", "bulwark", "bulwark_s", "wh", "wh_s", "front", "front_s",
			"roof", "roof_plate", "below", "lower", "cut", "backing"]:
		_layers[k] = []
	_build_hull()
	_build_deck()
	_build_bulwarks()
	_build_wheelhouse()
	_build_fittings()
	_build_masts()
	_build_below()
	_build_lights()
	ShipInterior.new().build(self)
	_build_cut()
	_build_backing()
	_build_room_labels()
	_commit()
	set_view_level(0)
	set_lamps(0.0)


func get_hatch(key: String) -> Node3D:
	return _hatch_nodes.get(key, null)


func set_hatch(key: String, open: bool) -> void:
	var n: Node3D = _hatch_nodes.get(key, null)
	if n:
		n.rotation.z = HATCH_OPEN if open else 0.0


func set_view_level(level: int) -> void:
	_level = level
	_apply()


## Starboard cutaway: hides the starboard hull, bulwark, wheelhouse wall and window and the roof slab,
## so bridge, deck and every room below show together from starboard. Cutaway wins over set_view_level:
## while it is on, all levels show, and the red cut edge and the inner port backing show too.
func set_cutaway(on: bool) -> void:
	_cut = on
	_apply()


## Room names on or off. Only the current level's names show; in the cutaway all of them show.
func set_room_labels(on: bool) -> void:
	_labels_on = on
	_apply()


## Room names as [{room, text, lvl, pos, node}], for checks and for the view.
func room_labels() -> Array:
	return _room_labels


## Node groups by layer name, e.g. "hull_s". Read-only copy for checks.
func layer_nodes(layer: String) -> Array:
	return (_layers.get(layer, []) as Array).duplicate()


## For ShipInterior: a node added under a layer, and a furnished piece for the nav check.
func add_part(layer: String, node: Node3D) -> void:
	_add(layer, node)


func add_furniture(name: String, rect: Rect2, base: float) -> void:
	furniture.append({"name": name, "rect": rect, "base": base})


## Half width of the hull at metres x: the same curve as the hull (for placing things on the walls).
func half_width_at(x: float) -> float:
	return _hw((x + LEN * 0.5) / LEN)


func _apply() -> void:
	var hide := {}
	if _cut:
		for k in CUT_HIDE:
			hide[k] = true
	else:
		for k in LEVEL_HIDE.get(_level, []):
			hide[k] = true
		if _level != -1:
			hide["lower"] = true
	for k in _layers:
		var vis: bool = _cut if CUT_ONLY.has(k) else not hide.has(k)
		if k == "cut" and _level == -1:
			vis = true   # the red rim and bulkhead caps show from above on the lower deck
		for n in _layers[k]:
			n.visible = vis
	for r in _room_labels:
		var on := _label_on(r)
		(r["node"] as Label3D).visible = on
		(r["plate"] as Sprite3D).visible = on


func set_lamps(on: float) -> void:
	var e := clampf(on, 0.0, 1.0)
	for m in _lamp_mats:
		m.emission_energy_multiplier = e
	for l in _lights:
		l.light_energy = l.get_meta("base") * e


func set_wet(v: float) -> void:
	if _wood:
		_wood.set_shader_parameter("wet", clampf(v, 0.0, 1.0))


# ---------- materials ----------

func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var spec: Array = MATS[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = spec[0]
	m.roughness = spec[1]
	m.metallic = spec[2]
	if key == "cut_red":
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if key.begins_with("lamp"):
		m.emission_enabled = true
		m.emission = spec[0]
		m.emission_energy_multiplier = 1.0
		m.albedo_color = spec[0] * 0.5
		if key != "lamp_warm":
			_lamp_mats.append(m)
	_mats[key] = m
	return m


## Planked deck and hatch-cover wood. COLOR.r is 1 minus the wet-stain amount (1 = clean).
func _wood_mat() -> ShaderMaterial:
	if _wood:
		return _wood
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 base_col : source_color = vec3(0.42, 0.33, 0.25);
varying vec3 lp;
float hash(float n) { return fract(sin(n) * 43758.5453); }
void vertex() { lp = VERTEX; }
void fragment() {
	float pw = 0.36;
	float fi = floor(lp.z / pw);
	float t = fract(lp.z / pw);
	float h1 = hash(fi * 13.1 + 1.7);
	float h2 = hash(fi * 7.3 + 4.1);
	float plen = 4.0 + 3.0 * h2;
	float off = hash(fi * 3.7) * 10.0;
	float xs = lp.x + off;
	float seg = floor(xs / plen);
	float bt = fract(xs / plen);
	float h3 = hash(fi * 5.1 + seg * 1.7);
	vec3 col = base_col * (0.6 + 0.6 * h1);
	col = mix(col, col * vec3(1.25, 1.1, 0.85), h3 * 0.6);
	float g = 0.5 + 0.5 * sin(lp.x * 0.9 + h2 * 30.0 + sin(lp.z * 2.0 + fi) * 2.0);
	col *= 0.9 + 0.12 * g;
	float dz = min(t, 1.0 - t) * pw;
	float caulk = smoothstep(0.0, 0.012, dz);
	// Seams thinner than about 1.5 px (grazing angles) fade to a slightly darker plank tone, not dark dashes.
	float seam_px = 0.012 / max(fwidth(lp.z), 1e-6);
	col *= mix(0.84, mix(0.25, 1.0, caulk), smoothstep(0.8, 1.5, seam_px));
	float butt = smoothstep(0.0, 0.05, min(bt, 1.0 - bt) * plen);
	float butt_px = 0.05 / max(fwidth(lp.x), 1e-6);
	col *= mix(0.9, mix(0.45, 1.0, butt), smoothstep(0.8, 1.5, butt_px));
	col *= mix(0.45, 1.0, COLOR.r);
	col *= mix(1.0, 0.7, wet);
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.3, wet);
	SPECULAR = mix(0.4, 0.7, wet);
}
"""
	_wood = ShaderMaterial.new()
	_wood.shader = sh
	_wood.set_shader_parameter("wet", 0.0)
	return _wood


func _mat_any(key: String) -> Material:
	if key == "deck":
		return _wood_mat()
	return _mat(key)


# ---------- geometry buckets ----------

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
		var st: SurfaceTool = _sts[key]
		var mesh := st.commit()
		mesh.surface_set_material(0, _mat_any(parts[1]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if parts[1] == "timber_dark":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # no saw-tooth shadow on the inner hull skin
		_add(parts[0], mi)


func _add(layer: String, node: Node3D) -> void:
	add_child(node)
	node.set_meta("layer", layer)
	if not _layers.has(layer):
		_layers[layer] = []
	_layers[layer].append(node)


## Layer for a deck-level hull piece on side s (s < 0 port, s > 0 starboard).
func _sl(s: float) -> String:
	return "main" if s < 0.0 else "side_s"


## Layer for a bulwark or gangway piece on side s.
func _bl(s: float) -> String:
	return "bulwark" if s < 0.0 else "bulwark_s"


## Triangle with normal pointing away from the solid's interior point `inside`.
## Godot front faces are clockwise, so the cross product (b-a)x(c-a) must point inward.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3,
		ca := Color(1, 1, 1, 1), cb := Color(1, 1, 1, 1), cc := Color(1, 1, 1, 1)) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var p1 := b
	var p2 := c
	var c1 := cb
	var c2 := cc
	if g.dot((a + b + c) / 3.0 - inside) > 0.0:
		g = -g
		p1 = c
		p2 = b
		c1 = cc
		c2 = cb
	var n := -g.normalized()
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(c1)
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_color(c2)
	st.add_vertex(p2)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3,
		ca := Color(1, 1, 1, 1), cb := Color(1, 1, 1, 1), cc := Color(1, 1, 1, 1), cd := Color(1, 1, 1, 1)) -> void:
	_tri(st, a, b, c, inside, ca, cb, cc)
	_tri(st, a, c, d, inside, ca, cc, cd)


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


## Separate round primitive (cylinder), rot in radians.
func _cyl(layer: String, mat: String, pos: Vector3, r: float, h: float, rot := Vector3.ZERO, top_r := -1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r if top_r < 0.0 else top_r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 12
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat_any(mat)
	mi.position = pos
	mi.rotation = rot
	_add(layer, mi)
	return mi


## Thin round pole between two points.
func _pole(layer: String, mat: String, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = d.length()
	m.radial_segments = 6
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat_any(mat)
	mi.position = (a + b) * 0.5
	var y := d.normalized()
	var ref := Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	mi.basis = Basis(x, y, z)
	_add(layer, mi)


func _sphere(layer: String, mat: String, pos: Vector3, r: float) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat_any(mat)
	mi.position = pos
	_add(layer, mi)
	return mi


func _label(layer: String, text: String, pos: Vector3, rot_y: float, size: int) -> void:
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = size
	lb.pixel_size = 0.005
	lb.modulate = Color("#1b2a4a")
	lb.position = pos
	lb.rotation = Vector3(0.0, rot_y, 0.0)
	_add(layer, lb)


# ---------- hull ----------

## Half width in metres at station u (0 = stern, 1 = bow). Same curve as game.py _half_width.
func _hw(u: float) -> float:
	var w := 1.0
	if u < 0.15:
		w = lerpf(0.82, 1.0, Data.smooth(0.0, 0.15, u))
	elif u > 0.6:
		w = 1.0 - pow((u - 0.6) / 0.4, 1.8)
	return w * BEAM * 0.5


## Bow rises up to 1.2 m over the forward 25 percent, and a little at the stern.
func _rise(u: float) -> float:
	return 1.2 * Data.smooth(0.75, 1.0, u) + 0.12 * (1.0 - Data.smooth(0.0, 0.15, u))


func _x_of(u: float) -> float:
	return -LEN * 0.5 + u * LEN


## Ring of 14 points for the cross-section at station u. Port P0..P6 (top to keel), then starboard S6..S0.
func _ring(u: float) -> Array:
	var x := _x_of(u)
	var h := _hw(u)
	var top := _rise(u)
	var out := []
	for s in [-1.0, 1.0]:
		var zf: float = s
		var side := [
			Vector3(x, top, zf * h),
			Vector3(x, 0.0, zf * h),
			Vector3(x, -1.15, zf * h * 0.99),
			Vector3(x, -1.35, zf * h * 0.985),
			Vector3(x, -1.45, zf * h * 0.98),
			Vector3(x, -2.9, zf * h * 0.6),
			Vector3(x, KEEL_Y, zf * h * 0.3),
		]
		if s < 0.0:
			out.append_array(side)
		else:
			side.reverse()
			out.append_array(side)
	return out


func _build_hull() -> void:
	var r0 := _ring(0.0)
	var prev := r0
	for i in range(1, N_STA + 1):
		var cur := _ring(float(i) / N_STA)
		for k in range(13):
			# 0 is the port sheer band (main), 12 the starboard one (side_s); keel and 6..11 are hull_s
			var layer := "main" if k == 0 else ("side_s" if k == 12 else ("hull_s" if k >= 6 else "hull"))
			var st := _st(layer, SEG[k])
			var inside := Vector3(0.5 * (prev[k].x + cur[k].x), -1.0, 0.0)
			_quad(st, prev[k], prev[k + 1], cur[k + 1], cur[k], inside)
		prev = cur
	# closed transom: fan from the centre of the stern ring
	var cen := Vector3.ZERO
	for p in r0:
		cen += p
	cen /= float(r0.size())
	var inside_t := Vector3(_x_of(0.0) + 1.0, -1.0, 0.0)
	var n := r0.size()
	for k in range(n):
		# port half of the transom stays in hull; the keel and starboard triangles go to hull_s
		var a: Vector3 = r0[k]
		var b: Vector3 = r0[(k + 1) % n]
		# the starboard half is the cut edge's closing face: cut red, so the stern outline closes
		var st2 := _st("hull" if (a.z < 0.0 and b.z < 0.0) else "hull_s", "white" if (a.z < 0.0 and b.z < 0.0) else "cut_red")
		_tri(st2, cen, a, b, inside_t)
	_hull_details()


## Rubbing strakes, scuppers, rust streaks, hawse pipe, anchor and painted names.
func _hull_details() -> void:
	for s in [-1.0, 1.0]:
		_strake(-0.5, -0.38, s)
		_strake(-0.85, -0.73, s)
		for x in [-12.0, -5.0, 2.0, 9.0]:
			var h := _hw((x + LEN * 0.5) / LEN)
			var zin: float = s * (h - 0.14)
			var zout: float = s * (h + 0.02)
			_box(_sl(s), "black", x - 0.22, x + 0.22, 0.0, 0.1, minf(zin, zout), maxf(zin, zout))
			var zr0: float = s * h * 0.99
			var zr1: float = s * (h + 0.006)
			_box(_sl(s), "rust", x - 0.05, x + 0.05, -1.1, -0.35, minf(zr0, zr1), maxf(zr0, zr1))
	# hawse pipe at the stem with a rust streak below it
	_cyl("main", "black", Vector3(16.2, 0.4, 0.0), 0.09, 0.3, Vector3(0.0, 0.0, PI * 0.5))
	_box("main", "rust", 16.1, 16.3, -1.4, 0.2, -0.06, 0.06)
	# hanging anchor at the bow
	_pole("main", "steel", Vector3(16.7, 1.5, 0.0), Vector3(16.7, -0.3, 0.0), 0.05)
	_box("main", "steel", 16.5, 16.9, 1.45, 1.55, -0.04, 0.04)
	_box("main", "steel", 16.5, 16.9, -0.42, -0.32, -0.2, -0.14)
	_box("main", "steel", 16.5, 16.9, -0.42, -0.32, 0.14, 0.2)
	# painted name and hull number at the bow, both sides; number on the stern
	var hz := _hw((8.0 + LEN * 0.5) / LEN) + 0.02
	_label("side_s", "HOKUYO MARU No.8", Vector3(8.0, -0.6, hz), 0.0, 48)
	_label("main", "HOKUYO MARU No.8", Vector3(8.0, -0.6, -hz), PI, 48)
	_label("side_s", "HK2-1962", Vector3(8.0, -0.98, hz), 0.0, 40)
	_label("main", "HK2-1962", Vector3(8.0, -0.98, -hz), PI, 40)
	_label("main", "HK2-1962", Vector3(-LEN * 0.5 - 0.03, 0.3, 0.0), -PI * 0.5, 40)


## Raised wooden rubbing strake along one side, y0..y1, standing 7 cm proud of the hull.
func _strake(y0: float, y1: float, s: float) -> void:
	var st := _st(_sl(s), "rubbing")
	for i in range(1, N_STA + 1):
		var u0 := float(i - 1) / N_STA
		var u1 := float(i) / N_STA
		var x0 := _x_of(u0)
		var x1 := _x_of(u1)
		var h0: float = _hw(u0) + 0.07
		var h1: float = _hw(u1) + 0.07
		var inside := Vector3(0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.0)
		var zs: float = s
		_quad(st, Vector3(x0, y0, zs * h0), Vector3(x0, y1, zs * h0), Vector3(x1, y1, zs * h1), Vector3(x1, y0, zs * h1), inside)
		_quad(st, Vector3(x0, y1, zs * (h0 - 0.07)), Vector3(x0, y1, zs * h0), Vector3(x1, y1, zs * h1), Vector3(x1, y1, zs * (h1 - 0.07)), inside)


func _build_deck() -> void:
	var st := _st("main", "deck")
	for i in range(1, N_STA + 1):
		var u0 := float(i - 1) / N_STA
		var u1 := float(i) / N_STA
		var x0 := _x_of(u0)
		var x1 := _x_of(u1)
		var h0 := _hw(u0)
		var h1 := _hw(u1)
		for j in range(DECK_Z):
			var f0 := float(j) / DECK_Z
			var f1 := float(j + 1) / DECK_Z
			var za0 := lerpf(-h0, h0, f0)
			var za1 := lerpf(-h0, h0, f1)
			var zb0 := lerpf(-h1, h1, f0)
			var zb1 := lerpf(-h1, h1, f1)
			var a := Vector3(x0, 0.0, za0)
			var b := Vector3(x0, 0.0, za1)
			var c := Vector3(x1, 0.0, zb1)
			var d := Vector3(x1, 0.0, zb0)
			var ca := _stain_col(a)
			var cb := _stain_col(b)
			var cc := _stain_col(c)
			var cd := _stain_col(d)
			_quad(st, a, b, c, d, Vector3(0.5 * (x0 + x1), -1.0, 0.0), ca, cb, cc, cd)


## Vertex colour for the deck: red channel is 1 - wet stain.
func _stain_col(p: Vector3) -> Color:
	var rects := [[-3.05, 0.0, 0.95, 0.95], [-0.91, 0.0, 0.95, 0.95], [-8.25, 0.0, 1.0, 0.9], [-3.96, -2.52, 1.0, 0.45]]
	var best := 0.0
	for r in rects:
		var dx: float = absf(p.x - r[0]) - r[2]
		var dz: float = absf(p.z - r[1]) - r[3]
		var d: float = maxf(maxf(dx, dz), 0.0)
		best = maxf(best, 1.0 - Data.smooth(0.0, 1.0, d))
	return Color(1.0 - best, 1.0, 1.0, 1.0)


# ---------- bulwarks ----------

func _build_bulwarks() -> void:
	var o: Array = Data.LAYOUT["openings"][0]
	var ox0: float = o[0] * LEN
	var ox1: float = (o[0] + o[2]) * LEN
	for s in [-1.0, 1.0]:
		var keep := []
		for i in N_STA:
			var xm := _x_of((float(i) + 0.5) / N_STA)
			keep.append(not (s > 0.0 and xm >= ox0 and xm <= ox1))
		for i in N_STA:
			if not keep[i]:
				continue
			_bulwark_seg(float(i) / N_STA, float(i + 1) / N_STA, s)
			# close the run where it stops at the gangway
			if i > 0 and not keep[i - 1]:
				_bulwark_cap(float(i) / N_STA, s, 1.0)
			if i < N_STA - 1 and not keep[i + 1]:
				_bulwark_cap(float(i + 1) / N_STA, s, -1.0)
		if s > 0.0:
			_gangway(s, ox0, ox1)
	# stern rail across the transom, open at the roller (|z| < 1.2)
	var hs := _hw(0.0)
	var t0 := Data.RAIL_H + _rise(0.0)
	var xs := _x_of(0.0)
	_box("bulwark", "white", xs, xs + 0.12, 0.0, t0, -hs, -1.2)
	_box("bulwark_s", "white", xs, xs + 0.12, 0.0, t0, 1.2, hs)
	_box("bulwark", "cap", xs, xs + 0.16, t0, t0 + 0.12, -hs, -1.2)
	_box("bulwark_s", "cap", xs, xs + 0.16, t0, t0 + 0.12, 1.2, hs)
	# stern roller: sturdy cheek plates either side, roller top level with the cap rail
	var rr := 0.25
	_cyl("main", "steel", Vector3(-16.3, t0 - rr, 0.0), rr, 0.6, Vector3(PI * 0.5, 0.0, 0.0))
	_box("main", "steel", -16.6, -16.2, 0.0, t0, -0.42, -0.32)
	_box("main", "steel", -16.6, -16.2, 0.0, t0, 0.32, 0.42)
	_box("main", "steel", -16.6, -16.2, t0 - 0.06, t0, -0.42, 0.42)


func _bulwark_seg(u0: float, u1: float, s: float) -> void:
	var x0 := _x_of(u0)
	var x1 := _x_of(u1)
	var xm := 0.5 * (x0 + x1)
	var h0 := _hw(u0)
	var h1 := _hw(u1)
	var t0 := Data.RAIL_H + _rise(u0)
	var t1 := Data.RAIL_H + _rise(u1)
	var zo0 := s * h0
	var zo1 := s * h1
	var zi0 := s * (h0 - 0.12)
	var zi1 := s * (h1 - 0.12)
	var hm := 0.5 * (h0 + h1)
	var interior := Vector3(xm, 0.4, s * (hm - 0.06))
	var lay := _bl(s)
	var st := _st(lay, "white")
	# outer face: white below, deep green sheer strake along the top 0.25 m
	_quad(st, Vector3(x0, 0.0, zo0), Vector3(x0, t0 - 0.25, zo0), Vector3(x1, t1 - 0.25, zo1), Vector3(x1, 0.0, zo1), interior)
	# The strake stands 3 cm proud of the hull's own sheer surface, so the two never share a plane.
	var so0 := s * (h0 + 0.03)
	var so1 := s * (h1 + 0.03)
	_quad(_st(lay, "sheer"),Vector3(x0, t0 - 0.25, so0), Vector3(x0, t0, so0), Vector3(x1, t1, so1), Vector3(x1, t1 - 0.25, so1), interior)
	# inner face
	_quad(st, Vector3(x0, 0.0, zi0), Vector3(x1, 0.0, zi1), Vector3(x1, t1, zi1), Vector3(x0, t0, zi0), interior)
	# cap rail on top
	_quad(_st(lay, "cap"),Vector3(x0, t0, zi0), Vector3(x0, t0, zo0), Vector3(x1, t1, zo1), Vector3(x1, t1, zi1),
		Vector3(xm, t0 - 0.3, s * (hm - 0.06)))


## End face of a bulwark run where it stops at the gangway. dir +1 closes the run's start, -1 its end.
func _bulwark_cap(u: float, s: float, dir: float) -> void:
	var x := _x_of(u)
	var h := _hw(u)
	var t := Data.RAIL_H + _rise(u)
	var zi := s * (h - 0.12)
	var zo := s * h
	var inside := Vector3(x + dir * 0.3, 0.4, s * (h - 0.06))
	_quad(_st(_bl(s), "white"), Vector3(x, 0.0, zi), Vector3(x, 0.0, zo), Vector3(x, t, zo), Vector3(x, t, zi), inside)


## Gangway on the starboard side: a post at each end of the opening and a rope across at two heights.
func _gangway(s: float, ox0: float, ox1: float) -> void:
	for x in [ox0, ox1]:
		var u: float = x / LEN + 0.5
		var h := _hw(u)
		var t := Data.RAIL_H + _rise(u)
		var za: float = s * (h - 0.14)
		var zb: float = s * (h + 0.02)
		_box(_bl(s), "wood", x - 0.09, x + 0.09, 0.0, t + 0.08, minf(za, zb), maxf(za, zb))
	var z0: float = s * (_hw(ox0 / LEN + 0.5) - 0.06)
	var z1: float = s * (_hw(ox1 / LEN + 0.5) - 0.06)
	_pole(_bl(s), "rope", Vector3(ox0, 0.72, z0), Vector3(ox1, 0.72, z1), 0.025)
	_pole(_bl(s), "rope", Vector3(ox0, 0.42, z0), Vector3(ox1, 0.42, z1), 0.025)


# ---------- wheelhouse ----------
## Wheelhouse rect from LAYOUT: x 3.3..7.92 m, z -1.26..1.26 m.

const WH_X0 := 3.3
const WH_X1 := 7.92
const WH_MID := 5.61
const WH_ZN := -1.26
const WH_ZP := 1.26


func _build_wheelhouse() -> void:
	# lower block, white walls y 0..2.3 (aft half in wh, fore half in front)
	_box("wh", "white", WH_X0, WH_X0 + 0.12, 0.0, 2.3, WH_ZN, WH_ZP)
	_box("wh", "white", WH_X0, WH_MID, 0.0, 2.3, WH_ZN, WH_ZN + 0.12)
	_box("wh_s", "white", WH_X0, WH_MID, 0.0, 2.3, WH_ZP - 0.12, WH_ZP)
	_box("front", "white", WH_MID, WH_X1, 0.0, 2.3, WH_ZN, WH_ZN + 0.12)
	_box("front_s", "white", WH_MID, WH_X1, 0.0, 2.3, WH_ZP - 0.12, WH_ZP)
	_box("front", "white", WH_X1 - 0.12, WH_X1, 0.0, 2.3, WH_ZN, WH_ZP)
	# floor of the bridge
	_box("wh", "floor", WH_X0, WH_X1, 2.3, 2.4, WH_ZN, WH_ZP)
	# bridge walls y 2.4..4.6 are in wh_top / wh_top_s: hidden on level 1, where _build_bridge_low
	# gives the walls only 0.9 m above the floor. White sill and head, glass panes with white posts.
	_wall_frame("wh_top", WH_X0, WH_MID, WH_ZN, WH_ZN + 0.12)
	_wall_frame("wh_top", WH_MID, WH_X1, WH_ZN, WH_ZN + 0.12)
	_wall_frame("wh_top_s", WH_X0, WH_MID, WH_ZP - 0.12, WH_ZP)
	_wall_frame("wh_top_s", WH_MID, WH_X1, WH_ZP - 0.12, WH_ZP)
	_wall_frame("wh_top", WH_X1 - 0.12, WH_X1, WH_ZN, WH_ZP)
	_pane_row(WH_X0, WH_X1, WH_ZN, WH_ZN + 0.12, 3, false, WH_MID, "wh_top", "wh_top")
	_pane_row(WH_X0, WH_X1, WH_ZP - 0.12, WH_ZP, 3, false, WH_MID, "wh_top_s", "wh_top_s")
	# fore window: the panes on the starboard half are wh_top_s, the port half wh_top
	_pane_row(WH_X1 - 0.12, WH_X1, WH_ZN, WH_ZP, 5, true, 0.0, "wh_top_s", "wh_top")
	# aft wall: two pane runs either side of the door
	_wall_frame("wh_top", WH_X0, WH_X0 + 0.12, WH_ZN, -0.35)
	_wall_frame("wh_top_s", WH_X0, WH_X0 + 0.12, 0.35, WH_ZP)
	_pane_row(WH_X0, WH_X0 + 0.12, WH_ZN, -0.35, 2, true, 100.0, "wh_top", "wh_top")
	_pane_row(WH_X0, WH_X0 + 0.12, 0.35, WH_ZP, 2, true, 100.0, "wh_top_s", "wh_top_s")
	_box("wh_top", "wood", WH_X0 - 0.04, WH_X0 + 0.12, 2.4, 4.0, -0.35, 0.35)   # aft door
	_box("wh_top", "steel", WH_X0 - 0.12, WH_X0 - 0.04, 3.0, 3.1, 0.22, 0.28)   # door handle
	_build_bridge_low()   # door handle
	# roof with overhang, and a handrail round its edge
	_box("roof_plate", "roof", 3.1, 8.2, 4.6, 4.8, -1.46, 1.46)
	_box("roof_plate", "dark", 3.2, 8.1, 4.45, 4.6, -1.36, 1.36)
	for p in [Vector3(3.15, 4.8, -1.41), Vector3(8.15, 4.8, -1.41), Vector3(3.15, 4.8, 1.41), Vector3(8.15, 4.8, 1.41)]:
		_pole("roof", "steel", p, p + Vector3(0.0, 0.8, 0.0), 0.03)
	for hgt in [5.2, 5.6]:
		_pole("roof", "steel", Vector3(3.15, hgt, -1.41), Vector3(8.15, hgt, -1.41), 0.025)
		_pole("roof", "steel", Vector3(3.15, hgt, 1.41), Vector3(8.15, hgt, 1.41), 0.025)
		_pole("roof", "steel", Vector3(3.15, hgt, -1.41), Vector3(3.15, hgt, 1.41), 0.025)
		_pole("roof", "steel", Vector3(8.15, hgt, -1.41), Vector3(8.15, hgt, 1.41), 0.025)
	# searchlight on the roof forward
	_cyl("roof", "steel", Vector3(7.0, 4.95, -0.9), 0.05, 0.3)
	_cyl("roof", "black", Vector3(7.0, 5.15, -0.9), 0.18, 0.4, Vector3(0.0, 0.0, PI * 0.5))
	# lifebuoys on the walls
	_ring_buoy("wh", Vector3(4.8, 1.5, -1.34), Vector3(PI * 0.5, 0.0, 0.0))
	_ring_buoy("wh_s", Vector3(4.8, 1.5, 1.34), Vector3(PI * 0.5, 0.0, 0.0))
	_ring_buoy("wh", Vector3(3.2, 1.9, -0.9), Vector3(0.0, 0.0, PI * 0.5))
	# outside ladder on starboard side (LAYOUT links "wheelhouse ladder")
	_ladder("main", Vector3(3.96, 0.0, 1.8), Vector3(3.96, 2.3, 1.3))
	# bridge interior: wheel at helm (7.26, 0), its column, compass, telegraph, radio, seat
	var tm := TorusMesh.new()
	tm.inner_radius = 0.28
	tm.outer_radius = 0.34
	var wn := MeshInstance3D.new()
	wn.mesh = tm
	wn.material_override = _mat("wood")
	wn.position = Vector3(7.26, 3.1, 0.0)
	wn.rotation = Vector3(0.0, 0.0, PI * 0.5)
	_add("wh", wn)
	_cyl("wh", "steel", Vector3(7.26, 2.7, 0.0), 0.05, 0.6)
	_cyl("wh", "steel", Vector3(5.87, 2.85, -0.63), 0.14, 0.9)
	_cyl("wh", "black", Vector3(5.87, 3.35, -0.63), 0.17, 0.06)
	_box("wh", "steel", 5.77, 5.97, 2.4, 2.9, 0.53, 0.73)
	_box("wh", "black", 5.7, 6.04, 2.9, 3.0, 0.5, 0.76)
	_box("wh", "black", 4.29, 4.69, 2.4, 2.9, -0.78, -0.48)
	_box("wh", "lamp_warm", 4.35, 4.63, 2.6, 2.7, -0.79, -0.77)
	_box("wh", "bunk", 4.9, 5.4, 2.4, 2.8, -0.2, 0.2)
	# funnel just aft of the wheelhouse, orange body and black top
	_cyl("main", "orange", Vector3(2.9, 1.4, 0.0), 0.4, 2.8)
	_cyl("main", "black", Vector3(2.9, 3.1, 0.0), 0.42, 0.6)
	# nav lamps on the bridge front corners
	_sphere("wh_top", "lamp_red", Vector3(7.98, 4.45, -1.3), 0.07)
	_sphere("wh_top_s", "lamp_green", Vector3(7.98, 4.45, 1.3), 0.07)


## Bridge walls cut 0.9 m above the bridge floor (level 1): white walls on all four sides with a 0.12 m red cut
## top, and the room open above. The walls are wh_low (port, aft, fore) and wh_low_s (starboard).
func _build_bridge_low() -> void:
	var y0 := 2.4
	var y1: float = y0 + Data.RAIL_H          # 3.3 m: the top of the cut walls
	var cap := 0.12
	_wall_box("wh_low", "wh_low", WH_X0, WH_X1, y0, y1, WH_ZN, WH_ZN + 0.12, cap)
	_wall_box("wh_low_s", "wh_low_s", WH_X0, WH_X1, y0, y1, WH_ZP - 0.12, WH_ZP, cap)
	_wall_box("wh_low", "wh_low", WH_X0, WH_X0 + 0.12, y0, y1, WH_ZN, WH_ZP, cap)
	_wall_box("wh_low", "wh_low", WH_X1 - 0.12, WH_X1, y0, y1, WH_ZN, WH_ZP, cap)


## One cut wall: white up to y1 - cap, then the red cut top.
func _wall_box(layer: String, cut_layer: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, cap: float) -> void:
	_box(layer, "white", x0, x1, y0, y1 - cap, z0, z1)
	_box(cut_layer, "cut_red", x0, x1, y1 - cap, y1, z0, z1)


## Sill and head of a bridge wall run, white, between y 2.4 and 4.6.
func _wall_frame(layer: String, x0: float, x1: float, z0: float, z1: float) -> void:
	_box(layer, "white", x0, x1, 2.4, 2.75, z0, z1)
	_box(layer, "white", x0, x1, 4.0, 4.6, z0, z1)


## Glass panes with white posts between them along one wall run.
## along_z: the wall is thin in x and the panes run along z. Panes and posts go to hi when their
## centre is beyond split, otherwise to lo.
func _pane_row(x0: float, x1: float, z0: float, z1: float, n: int, along_z: bool, split: float, hi: String, lo: String) -> void:
	var a0 := z0 if along_z else x0
	var a1 := z1 if along_z else x1
	var post := 0.08
	var pw := (a1 - a0 - post * (n + 1)) / float(n)
	for j in range(n + 1):
		var p: float = a0 + j * (pw + post)
		var lay := hi if (p + 0.5 * post) > split else lo
		if along_z:
			_box(lay, "white", x0, x1, 2.4, 4.6, p, p + post)
		else:
			_box(lay, "white", p, p + post, 2.4, 4.6, z0, z1)
	for i in range(n):
		var p0: float = a0 + i * (pw + post) + post
		var p1: float = p0 + pw
		var lay := hi if (0.5 * (p0 + p1)) > split else lo
		if along_z:
			_box(lay, "glass", x0 + 0.03, x1 - 0.03, 2.75, 4.0, p0, p1)
		else:
			_box(lay, "glass", p0, p1, 2.75, 4.0, z0 + 0.03, z1 - 0.03)


## Orange ring buoy. rot picks the plane it hangs in.
func _ring_buoy(layer: String, pos: Vector3, rot: Vector3) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.24
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = _mat("orange")
	mi.position = pos
	mi.rotation = rot
	_add(layer, mi)


## Simple rail ladder; a and b are the bottom and top, rails offset along x.
func _ladder(layer: String, a: Vector3, b: Vector3) -> void:
	var off := Vector3(0.2, 0.0, 0.0)
	_pole(layer, "steel", a - off, b - off, 0.025)
	_pole(layer, "steel", a + off, b + off, 0.025)
	var n := 9
	for i in range(n + 1):
		var p := a.lerp(b, float(i) / n)
		_pole(layer, "steel", p - off, p + off, 0.02)


# ---------- deck fittings (layer main) ----------

func _build_fittings() -> void:
	# line hauler on the starboard quarter: LAYOUT hauler (-11.2..-10.0, z 3.1..4.1)
	_box("main", "steel", -10.9, -10.3, 0.0, 0.6, 3.45, 3.75)
	_cyl("main", "steel", Vector3(-10.6, 1.0, 3.6), 0.35, 1.0, Vector3(PI * 0.5, 0.0, 0.0))
	_cyl("main", "black", Vector3(-10.6, 1.0, 3.6), 0.12, 1.05, Vector3(PI * 0.5, 0.0, 0.0))
	# bait boxes (LAYOUT bait_boxes), port and starboard
	_box("main", "wood", -15.18, -13.2, 0.0, 0.9, -3.36, -1.68)
	_box("main", "bunk", -15.18, -13.2, 0.9, 0.95, -3.36, -1.68)
	_box("main", "wood", -15.18, -13.2, 0.0, 0.9, 1.68, 3.36)
	_box("main", "bunk", -15.18, -13.2, 0.9, 0.95, 1.68, 3.36)
	# hold and engine hatches with raised coamings and hinged covers
	_hatch("hold_1", -3.05, 0.0, 0.95, 0.95, 0.35)
	_hatch("hold_2", -0.91, 0.0, 0.95, 0.95, 0.35)
	_hatch("engine", -8.25, 0.0, 1.0, 0.9, 0.4)
	# crew companionway housing (LAYOUT companionway, hatch link at x 1.55)
	_box("main", "wood", 1.05, 2.05, 0.0, 1.0, -0.6, 0.6)
	_box("main", "dark", 1.0, 2.1, 1.0, 1.06, -0.65, 0.65)
	# ventilator cowl on a stand, forward of the companionway
	_cyl("main", "steel", Vector3(0.5, 0.45, 1.9), 0.04, 0.9)
	_cyl("main", "black", Vector3(0.5, 0.95, 1.9), 0.24, 0.2, Vector3.ZERO, 0.06)
	# cutting table (LAYOUT table) on port side
	_box("main", "steel", -4.95, -2.97, 0.85, 0.95, -2.94, -2.1)
	for p in [[-4.9, -2.9], [-3.0, -2.9], [-4.9, -2.15], [-3.0, -2.15]]:
		_box("main", "steel", p[0] - 0.04, p[0] + 0.04, 0.0, 0.85, p[1] - 0.04, p[1] + 0.04)
	# white clinker lifeboat on chocks, port side (LAYOUT lifeboat)
	_box("main", "wood", 0.4, 0.8, 0.0, 0.6, -3.6, -3.3)
	_box("main", "wood", 3.0, 3.4, 0.0, 0.6, -3.6, -3.3)
	_lifeboat()
	# mooring bitts at the forepeak (LAYOUT forepeak bitts)
	for z in [-0.92, 0.92]:
		_box("main", "steel", 13.4, 13.6, 0.0, 0.6, z - 0.1, z + 0.1)
	# windlass and anchor on deck at the bow (LAYOUT forepeak anchor)
	_box("main", "steel", 14.0, 14.4, 0.0, 0.5, -0.4, 0.4)
	_pole("main", "steel", Vector3(14.7, 0.25, 0.0), Vector3(15.2, 0.25, 0.0), 0.05)
	_box("main", "steel", 14.9, 15.2, 0.25, 0.32, -0.2, 0.2)
	# coils of rope on deck
	for p in [Vector3(-6.0, 0.07, 2.8), Vector3(-2.5, 0.07, -2.6), Vector3(10.5, 0.07, -1.6), Vector3(-13.0, 0.07, 2.8), Vector3(7.5, 0.07, -2.8)]:
		_coil(p)
	# floats in a heap by the port bait boxes
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	mm.instance_count = 12
	var frng := RandomNumberGenerator.new()
	frng.seed = 11
	for i in 12:
		var t := Transform3D(Basis(), Vector3(-12.6 + frng.randf_range(-0.8, 0.8), 0.2, -2.9 + frng.randf_range(-0.5, 0.5)))
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat("float")
	_add("main", mmi)
	# fish crates on the deck aft of the engine hatch
	for p in [Vector2(-7.0, 2.6), Vector2(-6.2, 2.6), Vector2(-7.0, 3.2)]:
		_box("main", "wood", p.x, p.x + 0.7, 0.0, 0.4, p.y, p.y + 0.5)


## Clinker-built lifeboat, pointed at both ends, white with an orange stripe, thwarts and a half canvas.
## Sits on the chocks with its keel at y 0.6. Centre line z -3.445, length 3.96 along x.
func _lifeboat() -> void:
	var cz := -3.445
	var W := 0.5
	var L := 3.96
	var n := 14
	var st := _st("main", "boat")
	var sti := _st("main", "boat")
	var sto := _st("main", "orange")
	var stc := _st("main", "canvas")
	var px := 0.0
	var pw := 0.0
	for i in range(1, n + 1):
		var t := float(i) / n
		var x := t * L
		var w: float = W * pow(sin(PI * t), 0.6)
		var a := _boat_pts(px, pw, cz)
		var b := _boat_pts(x, w, cz)
		var xm := 0.5 * (px + x)
		for s in [-1.0, 1.0]:
			var k0: int = 1 if s < 0.0 else 5
			var k1: int = 2 if s < 0.0 else 6
			var ik0: int = 3 if s < 0.0 else 7
			var ik1: int = 4 if s < 0.0 else 8
			var ctr := Vector3(xm, 0.9, cz)
			_quad(st, a[0], a[k0], b[k0], b[0], ctr)
			_quad(st, a[k0], a[k1], b[k1], b[k0], ctr)
			var outside := Vector3(xm, 0.9, cz + s * 10.0)
			_quad(sti, a[ik0], a[ik1], b[ik1], b[ik0], outside)
			# orange stripe on the outside of the side, y 0.82..0.92
			var za0 := _boat_z(pw, 0.82) + 0.012
			var zb0 := _boat_z(w, 0.82) + 0.012
			var za1 := _boat_z(pw, 0.92) + 0.012
			var zb1 := _boat_z(w, 0.92) + 0.012
			_quad(sto, Vector3(px, 0.82, cz + s * za0), Vector3(px, 0.92, cz + s * za1), Vector3(x, 0.92, cz + s * zb1), Vector3(x, 0.82, cz + s * zb0), ctr)
		# floor and gunwale rim
		_quad(sti, a[3], a[7], b[7], b[3], Vector3(xm, -5.0, cz))
		_quad(st, a[2], a[4], b[4], b[2], Vector3(xm, 0.5, cz))
		_quad(st, a[6], a[8], b[8], b[6], Vector3(xm, 0.5, cz))
		px = x
		pw = w
	# thwarts across the boat
	for tx in [1.0, 2.0, 3.0]:
		_box("main", "wood", tx - 0.05, tx + 0.05, 0.9, 0.98, cz - 0.3, cz + 0.3)
	# half canvas cover over the aft part
	var cx0 := 2.1
	var cprev := _boat_half(cx0, cz)
	var cpx := cx0
	for j in range(1, 7):
		var cx := cx0 + (L - 0.06 - cx0) * j / 6.0
		var cur := _boat_half(cx, cz)
		var ctr2 := Vector3(0.5 * (cpx + cx), 0.6, cz)
		for s in [-1.0, 1.0]:
			var pe: Vector3 = cprev[0 if s < 0.0 else 1]
			var ce: Vector3 = cur[0 if s < 0.0 else 1]
			_quad(stc, Vector3(cpx, 1.32, cz), Vector3(cx, 1.32, cz), ce, pe, ctr2)
		cprev = cur
		cpx = cx


## Points of the lifeboat section at x with half width w: keel, port bilge, port gunwale,
## port inner bilge, port inner gunwale, starboard bilge, gunwale, inner bilge, inner gunwale.
func _boat_pts(x: float, w: float, cz: float) -> Array:
	return [
		Vector3(x, 0.6, cz),
		Vector3(x, 0.7, cz - 0.72 * w), Vector3(x, 1.12, cz - w),
		Vector3(x, 0.68, cz - 0.66 * w), Vector3(x, 1.12, cz - (w - 0.05)),
		Vector3(x, 0.7, cz + 0.72 * w), Vector3(x, 1.12, cz + w),
		Vector3(x, 0.68, cz + 0.66 * w), Vector3(x, 1.12, cz + (w - 0.05)),
	]


## Outward half-width of the outer side at height y, given the gunwale half width w.
func _boat_z(w: float, y: float) -> float:
	return 0.72 * w + clampf((y - 0.7) / 0.42, 0.0, 1.0) * 0.28 * w


## Canvas cover edge points at x: port then starboard, at gunwale minus 0.05.
func _boat_half(x: float, cz: float) -> Array:
	var t := clampf(x / 3.96, 0.0, 1.0)
	var w: float = 0.5 * pow(sin(PI * t), 0.6)
	return [Vector3(x, 1.12, cz - 0.95 * w), Vector3(x, 1.12, cz + 0.95 * w)]


## Hatch with a raised coaming and a hinged cover. Pivot is at the aft edge of the cover.
func _hatch(key: String, cx: float, cz: float, lx: float, lz: float, coam_h: float) -> void:
	var t := 0.12
	_box("main", "coaming", cx - lx - t, cx - lx, 0.0, coam_h, cz - lz - t, cz + lz + t)
	_box("main", "coaming", cx + lx, cx + lx + t, 0.0, coam_h, cz - lz - t, cz + lz + t)
	_box("main", "coaming", cx - lx, cx + lx, 0.0, coam_h, cz + lz, cz + lz + t)
	_box("main", "coaming", cx - lx, cx + lx, 0.0, coam_h, cz - lz - t, cz - lz)
	var piv := Node3D.new()
	piv.position = Vector3(cx - lx, coam_h, cz)
	_add("main", piv)
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0 * lx, 0.1, 2.0 * lz)
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = _wood_mat()
	mi.position = Vector3(lx, 0.05, 0.0)
	piv.add_child(mi)
	_hatch_nodes[key] = piv


func _coil(p: Vector3) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.28
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = _mat("rope")
	mi.position = p
	_add("main", mi)


func _build_masts() -> void:
	# main mast on the bridge roof, cross-tree and masthead lamp
	_pole("roof", "wood", Vector3(5.6, 4.8, 0.0), Vector3(5.6, 10.5, 0.0), 0.07)
	_pole("roof", "wood", Vector3(5.6, 9.0, -0.9), Vector3(5.6, 9.0, 0.9), 0.04)
	_sphere("roof", "lamp_white", Vector3(5.6, 10.6, 0.0), 0.1)
	# foremast at LAYOUT post (9.9, 0) with a derrick boom out to starboard
	_pole("roof", "wood", Vector3(9.9, 0.0, 0.0), Vector3(9.9, 8.0, 0.0), 0.08)
	_pole("roof", "wood", Vector3(9.9, 6.0, -0.6), Vector3(9.9, 6.0, 0.6), 0.04)
	_pole("roof", "wood", Vector3(9.9, 7.4, 0.0), Vector3(10.0, 1.2, 4.6), 0.06)
	# aft aerial pole and radio aerial wires
	_pole("roof", "wood", Vector3(-1.0, 0.0, -3.4), Vector3(-1.0, 6.2, -3.4), 0.05)
	_pole("roof", "wire", Vector3(5.6, 10.5, 0.0), Vector3(-1.0, 6.2, -3.4), 0.01)
	_pole("roof", "wire", Vector3(5.6, 10.5, 0.0), Vector3(9.9, 8.0, 0.0), 0.01)


# ---------- lower deck, y -2.4 (layer below) ----------

func _build_below() -> void:
	var fy: float = Data.LEVEL_Y[-1]
	for i in range(1, N_STA + 1):
		var u := float(i) / N_STA
		var st := _st("below", "floor")
		var xm := _x_of(u - 0.5 / N_STA)
		var a := Vector3(_x_of(float(i - 1) / N_STA), fy, -0.95 * _hw(float(i - 1) / N_STA))
		var b := Vector3(_x_of(float(i - 1) / N_STA), fy, 0.95 * _hw(float(i - 1) / N_STA))
		var c := Vector3(_x_of(u), fy, 0.95 * _hw(u))
		var d := Vector3(_x_of(u), fy, -0.95 * _hw(u))
		_quad(st, a, b, c, d, Vector3(xm, fy - 1.0, 0.0))
	# bulkheads: [x fraction, door centre (sim y) or null, door width in sim units]
	var bulk: Array = Data.LAYOUT["below"]["bulkheads"]
	for bh in bulk:
		var xf: float = bh[0]
		var xm: float = xf * LEN
		var zw: float = 0.95 * _hw(xf + 0.5)
		var door_w: float = bh[2]
		var t := 0.08
		if door_w > 0.0:
			var g0: float = -door_w * Data.U * 0.5
			var g1: float = door_w * Data.U * 0.5
			_box("below", "wood", xm - t * 0.5, xm + t * 0.5, fy, BULK_TOP, -zw, g0)
			_box("below", "wood", xm - t * 0.5, xm + t * 0.5, fy, BULK_TOP, g1, zw)
			_bulk_cap(xm, -zw, g0)
			_bulk_cap(xm, g1, zw)
		else:
			_box("below", "wood", xm - t * 0.5, xm + t * 0.5, fy, BULK_TOP, -zw, zw)
			_bulk_cap(xm, -zw, zw)
	# engine room: casing, cylinders, flywheel, generator, switchboard
	_box("below", "engine", -11.7, -10.1, fy, -1.75, 1.45, 2.6)
	# generator: cooling fins on the face toward starboard, and a cable run to the switchboard
	for fx in [-11.45, -11.2, -10.95, -10.7, -10.45, -10.2]:
		_box("below", "steel", fx, fx + 0.06, fy, -1.75, 2.6, 2.74)
	# switchboard: a 0.5 m deep panel on the engine-room side, its lamps on the face toward the diesel
	_box("below", "switch", -8.3, -7.8, fy, -0.6, 1.0, 2.85)
	# ice pens: wooden pens filled with lumpy pale-blue ice
	for z0 in [-3.53, 1.6]:
		var x0 := -6.1
		var x1 := 0.17
		var z1: float = z0 + 1.93
		_box("below", "wood", x0, x1, fy, -1.0, z0, z0 + 0.08)
		_box("below", "wood", x0, x1, fy, -1.0, z1 - 0.08, z1)
		_box("below", "wood", x0, x0 + 0.08, fy, -1.0, z0, z1)
		_box("below", "wood", x1 - 0.08, x1, fy, -1.0, z0, z1)
		_ice_pen(x0 + 0.1, x1 - 0.1, z0 + 0.1, z1 - 0.1, z0 * 13.0)
	# six bunks (LAYOUT below bunks) with muted blankets in four colours
	var bi := 0
	for bk in Data.LAYOUT["below"]["bunks"]:
		var bx0: float = bk[0] * LEN
		var bx1: float = (bk[0] + bk[2]) * LEN
		var bz0: float = bk[1] * BEAM
		var bz1: float = (bk[1] + bk[3]) * BEAM
		_box("below", "bunk", bx0, bx1, -2.0, -1.85, bz0, bz1)
		_box("below", ["blanket", "blanket2", "blanket3", "blanket4"][bi % 4], bx0 + 0.1, bx1 - 0.1, -1.85, -1.75, bz0 + 0.1, bz1 - 0.1)
		bi += 1
	for sd in Data.LAYOUT["below"]["bunk_stands"]:
		var sx: float = sd[0] * LEN
		var sz: float = sd[1] * BEAM
		_box("below", "wood", sx - 0.05, sx + 0.05, fy, -2.0, sz - 0.05, sz + 0.05)
	# stores racks: three shelves each
	for rk in Data.LAYOUT["below"]["stores_racks"]:
		var rx0: float = rk[0] * LEN
		var rx1: float = (rk[0] + rk[2]) * LEN
		var rz0: float = rk[1] * BEAM
		var rz1: float = (rk[1] + rk[3]) * BEAM
		for h in [-2.0, -1.6, -1.2]:
			_box("below", "wood", rx0, rx1, h, h + 0.04, rz0, rz1)
			_box("below", "bunk", rx0 + 0.2, rx0 + 0.9, h + 0.04, h + 0.28, rz0 + 0.1, rz0 + 0.5)
	_hull_frames()
	# warm lamps on the lower deck ceiling (emissive only, no light nodes)
	for p in [Vector3(-9.5, -0.25, 0.0), Vector3(-2.5, -0.25, 0.0), Vector3(4.0, -0.25, 0.0), Vector3(8.5, -0.25, 0.0)]:
		_box("below", "lamp_warm", p.x - 0.15, p.x + 0.15, p.y - 0.05, p.y + 0.05, p.z - 0.1, p.z + 0.1)


## Dark timber frames and a bilge stringer on the inside of the port hull, below the floor, so the hull
## between the floor and the keel reads as a ship's frame instead of a flat white wall.
func _hull_frames() -> void:
	var fy: float = Data.LEVEL_Y[-1]
	# inner skin: the port hull is single-sided, so from inside it is culled and the sky shows through.
	# A dark timber skin set just inboard of the plating (points 2..6 of the ring, keel up) fills that gap.
	var prev := _ring(0.0)
	for i in range(1, N_STA + 1):
		var cur := _ring(float(i) / N_STA)
		for k in range(2, 7):   # port P2..P6 and the keel plate P6..S6: the inside of the hull from the port side and below
			var a: Vector3 = prev[k]
			var b: Vector3 = prev[k + 1]
			var c: Vector3 = cur[k + 1]
			var d: Vector3 = cur[k]
			a.z *= 0.94
			b.z *= 0.94
			c.z *= 0.94
			d.z *= 0.94
			var st := _st("below", "timber_dark")
			_quad(st, a, b, c, d, Vector3(0.5 * (a.x + c.x), -1.8, -10.0))   # normal faces starboard, into the ship
			_quad(st, a, b, c, d, Vector3(0.5 * (a.x + c.x), -1.8, 10.0))   # the same skin from the other side, so it shows from inside too
		prev = cur
	# starboard bilge boards: dark timber from the floor's outer edge down to the keel plate, so the cut
	# shows dark wood under the floor instead of the lit floor edge and the open bottom
	var fst := _st("below", "timber_dark")
	for i in range(1, N_STA + 1):
		var u0 := float(i - 1) / N_STA
		var u1 := float(i) / N_STA
		var a := Vector3(_x_of(u0), fy, 0.95 * _hw(u0))
		var b := Vector3(_x_of(u1), fy, 0.95 * _hw(u1))
		var c := Vector3(_x_of(u1), KEEL_Y, 0.3 * _hw(u1))
		var d := Vector3(_x_of(u0), KEEL_Y, 0.3 * _hw(u0))
		var xm := 0.5 * (a.x + b.x)
		_quad(fst, a, b, c, d, Vector3(xm, -1.8, -10.0))
		_quad(fst, a, b, c, d, Vector3(xm, -1.8, 10.0))
	for i in range(1, N_STA + 1, 2):
		var u := float(i) / N_STA
		var x := _x_of(u)
		var hz := _hw(u)
		_box("below", "wood", x - 0.07, x + 0.07, KEEL_Y + 0.06, fy + 0.02, -0.97 * hz, -0.88 * hz)
	# stringer along the bilge and a red line on the keel, port side
	for i in range(1, N_STA + 1):
		var u0 := float(i - 1) / N_STA
		var u1 := float(i) / N_STA
		var x0 := _x_of(u0)
		var x1 := _x_of(u1)
		_box("below", "wood", x0, x1, KEEL_Y + 0.06, KEEL_Y + 0.26, -0.97 * _hw(u0), -0.9 * _hw(u0))
		_box("below", "red", x0, x1, KEEL_Y - 0.06, KEEL_Y + 0.06, -0.97 * _hw(u0), -0.9 * _hw(u0))


## Lumpy ice in one pen: a grid of blocks with jittered heights and footprints (seeded, so it is the same each run).
func _ice_pen(x0: float, x1: float, z0: float, z1: float, seed_v: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(seed_v)) + 101
	var nx := 4
	var nz := 4
	var cw := (x1 - x0) / nx
	var cd := (z1 - z0) / nz
	for a in nx:
		for b in nz:
			var jx := rng.randf_range(0.02, 0.08)
			var jz := rng.randf_range(0.02, 0.08)
			var top := -1.1 + rng.randf_range(-0.2, 0.35)   # heaped: some lumps rise above the pen rim at -1.0
			_box("below", "ice", x0 + a * cw + jx, x0 + (a + 1) * cw - jx, -2.3, top,
				z0 + b * cd + jz, z0 + (b + 1) * cd - jz)


# ---------- cutaway: cut edge and backing ----------

## Red cut edge, 0.12 m thick, swept along the hull: the starboard sheer line (deck edge), the keel line,
## and the stem and stern up from the keel to the deck. Shown in the cutaway, and on level -1 from above.
func _build_cut() -> void:
	var deck: Array = []
	var keel: Array = []
	for i in range(0, N_STA + 1):
		var u := float(i) / N_STA
		var x := _x_of(u)
		var h := _hw(u)
		deck.append([Vector3(x, 0.06, h - 0.06), Vector3(x, 0.06, h + 0.06), Vector3(x, -0.06, h + 0.06), Vector3(x, -0.06, h - 0.06)])
		keel.append([Vector3(x, KEEL_Y + 0.06, -0.3 * h), Vector3(x, KEEL_Y + 0.06, 0.3 * h),
			Vector3(x, KEEL_Y - 0.06, 0.3 * h), Vector3(x, KEEL_Y - 0.06, -0.3 * h)])
	_sweep("cut", "cut_red", deck)
	_sweep("cut", "cut_red", keel)
	# stem and transom: the starboard ring from the keel (S6) up to the deck (S1), 0.12 m square section
	for u in [0.0, 1.0]:
		var ring := _ring(u)
		var secs: Array = []
		for k in range(7, 13):
			var p: Vector3 = ring[k]
			var dir: Vector3 = ring[mini(k + 1, 12)] - ring[maxi(k - 1, 7)]
			var perp := Vector3(0.0, -dir.z, dir.y).normalized() * 0.06
			var ax := Vector3(0.06, 0.0, 0.0)
			secs.append([p + ax + perp, p + ax - perp, p - ax - perp, p - ax + perp])
		_sweep("cut", "cut_red", secs)


## A tube through a list of cross sections (each 4 points in the same order): quads between neighbours
## and a cap at each end, all in one surface bucket.
func _sweep(layer: String, mat: String, secs: Array) -> void:
	var st := _st(layer, mat)
	var n := secs.size()
	for i in range(n - 1):
		var A: Array = secs[i]
		var B: Array = secs[i + 1]
		var cen := Vector3.ZERO
		for j in 4:
			cen += A[j] + B[j]
		cen /= 8.0
		for j in 4:
			var j2 := (j + 1) % 4
			_quad(st, A[j], A[j2], B[j2], B[j], cen)
	for end in [0, n - 1]:
		var S: Array = secs[end]
		var c := Vector3.ZERO
		for p in S:
			c += p
		c /= 4.0
		_quad(st, S[0], S[1], S[2], S[3], c)


## Flat inner wall on the port side of the lower deck, facing starboard. The port hull's inside is
## back-faced, so without it the cut would show the sky through the far wall. Shown only in the cutaway.
func _build_backing() -> void:
	var st := _st("backing", "wood")
	var fy: float = Data.LEVEL_Y[-1]
	for i in range(1, N_STA + 1):
		var u0 := float(i - 1) / N_STA
		var u1 := float(i) / N_STA
		var x0 := _x_of(u0)
		var x1 := _x_of(u1)
		var z0 := -0.95 * _hw(u0)
		var z1 := -0.95 * _hw(u1)
		_quad(st, Vector3(x0, fy, z0), Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x1, fy, z1),
			Vector3(0.5 * (x0 + x1), -1.2, -10.0))


## Deep red cap on the cut top of a lower-deck bulkhead, 0.12 m thick, so the cut reads from above.
func _bulk_cap(xm: float, z0: float, z1: float) -> void:
	_box("below", "cut_red", xm - 0.06, xm + 0.06, BULK_TOP - 0.12, BULK_TOP, z0, z1)


# ---------- room names ----------

## A rect from a LAYOUT entry [x, y, w, h] (fractions of length and beam) in metres: x and z.
func _rect_m(r: Array) -> Rect2:
	return Rect2(LEN * float(r[0]), BEAM * float(r[1]), LEN * float(r[2]), BEAM * float(r[3]))


## Room names: Label3D signs over each room, billboarded, fixed screen size, dark outline.
## Positions come from Data.LAYOUT (the Ship rectangles) and the stern_set marker.
func _build_room_labels() -> void:
	var lay: Dictionary = Data.LAYOUT
	var bl: Dictionary = lay["below"]
	var wh := _rect_m(lay["wheelhouse"])
	_room_label("wheelhouse", "Bridge", Data.WHEELHOUSE, Vector3(wh.position.x + 0.9, 6.2, wh.get_center().y))
	var ha := _rect_m(lay["hauler"]).get_center()
	_room_label("hauler", "Hauler", Data.MAIN, Vector3(ha.x, 1.6, ha.y))
	var ta := _rect_m(lay["table"]).get_center()
	_room_label("table", "Gutting table", Data.MAIN, Vector3(ta.x, 1.1, ta.y - 1.0))   # on the port side, clear of the hatch name
	var hr := _rect_m(lay["hatches"][0]).merge(_rect_m(lay["hatches"][1])).get_center()
	_room_label("hatches", "Fish hatch", Data.MAIN, Vector3(hr.x, 3.4, hr.y))
	var sm: Array = lay["markers"]["stern_set"]
	_room_label("stern_set", "Setting table", Data.MAIN,
			Vector3(LEN * float(sm[0]) + float(sm[2]) * Data.U, 2.9, BEAM * float(sm[1]) + float(sm[3]) * Data.U))
	var lb := _rect_m(lay["lifeboat"]).get_center()
	_room_label("lifeboat", "Lifeboat", Data.MAIN, Vector3(lb.x, 1.2, lb.y))
	# below names alternate between two heights so neighbours do not overlap in the cutaway
	var below := [["aft_stores", "Stores", -0.5], ["engine_room", "Engine room", -1.1], ["ice_hold", "Ice hold", -0.5],
			["crew_quarters", "Crew quarters", -1.1], ["forepeak", "Forepeak", -0.5]]
	for row in below:
		var c := _rect_m(bl[row[0]]).get_center()
		if row[0] == "crew_quarters":
			# forward end, clear of the man at the wall table
			_room_label(row[0], row[1], Data.BELOW, Vector3(2.2, -0.5, 0.0))
			continue
		if row[0] == "engine_room":
			# forward end of the engine room, clear of the diesel and its heads
			c = Vector2(-7.2, 0.0)
			_room_label(row[0], row[1], Data.BELOW, Vector3(c.x, -0.35, c.y))
			continue
		_room_label(row[0], row[1], Data.BELOW, Vector3(c.x, row[2], c.y))


func _room_label(room: String, text: String, lvl: int, pos: Vector3) -> void:
	# the plate: a dark rounded sign with a thin brass edge, behind the cream text
	var plate := Sprite3D.new()
	plate.texture = _plate_tex(text)
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.fixed_size = true
	plate.pixel_size = LABEL_PX
	plate.no_depth_test = true
	plate.render_priority = -1     # the text is drawn over its plate
	plate.position = pos
	add_child(plate)
	var lb := Label3D.new()
	lb.text = text
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.fixed_size = true
	lb.pixel_size = LABEL_PX
	lb.font_size = 18
	lb.no_depth_test = true          # names are not hidden by the deck, funnel or wheelhouse
	lb.render_priority = 1
	lb.modulate = Color("#f3ead2")
	lb.outline_size = 0
	lb.position = pos
	add_child(lb)
	_room_labels.append({"room": room, "text": text, "lvl": lvl, "pos": pos, "node": lb, "plate": plate})


## Rounded dark plate with a brass edge, sized to the name (about 8.4 px a character, 26 px high).
func _plate_tex(text: String) -> ImageTexture:
	var w := int(ceil(float(text.length()) * 9.0 + 16.0))
	var h := 26
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := 8.0
	for y in h:
		for x in w:
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			var q := Vector2(clampf(px, r, float(w) - r), clampf(py, r, float(h) - r))
			var d := Vector2(px, py).distance_to(q) - r
			if d > 0.5:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			elif d > -1.5:
				img.set_pixel(x, y, Color("#c9a062"))
			else:
				img.set_pixel(x, y, Color(0.04, 0.06, 0.09, 0.82))
	return ImageTexture.create_from_image(img)


## Whether a name shows now: in the cutaway only Bridge and the lower-deck names; otherwise the names of
## the current level. Main-deck names also need the camera within MAIN_LABEL_M (checked in _process).
func _label_on(r: Dictionary) -> bool:
	if not _labels_on:
		return false
	if _cut:
		return int(r["lvl"]) == Data.BELOW or str(r["room"]) == "wheelhouse"
	return int(r["lvl"]) == _level


# ---------- lights (5 wheelhouse/mast lights, plus one warm lower-deck light) ----------

func _light(layer: String, pos: Vector3, col: Color, rng_m: float, base: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.omni_range = rng_m
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.set_meta("base", base)
	_lights.append(l)
	_add(layer, l)


func _build_lights() -> void:
	_light("roof", Vector3(5.6, 9.6, 0.0), Color("#fff4dc"), 14.0, 1.6)     # mast deck lamp
	_light("wh", Vector3(3.0, 2.2, 0.0), Color("#ffd08a"), 8.0, 1.0)       # wheelhouse deck lamp
	_light("wh", Vector3(5.6, 3.6, 0.0), Color("#ffe6b0"), 4.0, 1.0)       # bridge interior
	_light("front", Vector3(8.1, 4.45, -1.3), Color("#ff3322"), 5.0, 0.6)  # port nav lamp
	_light("front_s", Vector3(8.1, 4.45, 1.3), Color("#33ff55"), 5.0, 0.6)   # starboard nav lamp
	# warm light for the lower deck, shown only in the cutaway view (not part of set_lamps)
	var warm := OmniLight3D.new()
	warm.position = Vector3(-3.0, -1.0, 0.0)
	warm.light_color = Color("#ffcf8a")
	warm.omni_range = 16.0
	warm.light_energy = 1.4
	warm.shadow_enabled = false
	_add("lower", warm)
