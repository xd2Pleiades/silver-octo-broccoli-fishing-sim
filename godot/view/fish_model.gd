class_name FishModel
extends RefCounted
## Fish for the five species, lofted from the 2D shapes in fishing_sim/core/game.py (lines 345-452).
## Nose towards +x, centred on the origin. Length (nose to tail tip) is Data.FISH_SIZE[species] * 1.5 m.
## Y is up. Half-girth and fin outlines come from the Python art (px); the side-view placement
## of fins is our own. Meshes are cached and shared between copies; each copy has its own
## materials so set_quality() can dull it.

const STATIONS := 30     # rings along the body
const RINGS_AROUND := 16 # vertices round each ring
const BODY_PX := 150.0   # nose to tail wrist, in the Python art's pixels

static var _cache: Dictionary = {}


static func make(species: String) -> Node3D:
	if not _cache.has(species):
		_cache[species] = _build(species)
	var root := Node3D.new()
	root.name = species.replace(" ", "_")
	for p in _cache[species]:
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = p["vc"]
		m.albedo_color = p["base"]
		m.roughness = 0.6
		m.metallic_specular = 0.25
		m.emission_enabled = true          # lifts the fins that face the sun edge-on, so the yellow reads as yellow
		m.emission = Color(0.14, 0.14, 0.14)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.transform = p["xf"]
		mi.set_meta("base", p["base"])
		root.add_child(mi)
	return root


## Lays a fish on its side on a flat surface at height surf_y, nose along yaw. Keeps its true size:
## the lowest point of the mesh sits on the surface. Used for fish on the planks and the table.
static func lie_on_side(node: Node3D, pos_xz: Vector2, yaw: float, surf_y: float) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
	var min_y := INF
	for c in node.get_children():
		if not (c is MeshInstance3D) or c.mesh == null:
			continue
		var ab: AABB = c.mesh.get_aabb()
		for k in 8:
			var corner := ab.position + ab.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
			var q: Vector3 = basis * (c.transform * corner)
			min_y = minf(min_y, q.y)
	node.transform = Transform3D(basis, Vector3(pos_xz.x, surf_y - min_y, pos_xz.y))


## q: quality 0..1 (1 = fresh). bled: the fish was bled, so it is darker.
static func set_quality(node: Node3D, q: float, bled: bool) -> void:
	var d := clampf(1.0 - q, 0.0, 1.0) * 0.6
	for c in node.get_children():
		if not (c is MeshInstance3D) or not (c.material_override is StandardMaterial3D):
			continue
		var base: Color = c.get_meta("base", Color.WHITE)
		var tint: Color
		if base.is_equal_approx(Color.WHITE):
			tint = Color.WHITE.lerp(Color(0.62, 0.6, 0.52), d)    # vertex colours: scale them down
		else:
			var l := base.get_luminance()
			tint = base.lerp(Color(l, l, l), d)                    # other parts: lose saturation
		if bled:
			tint = tint.darkened(0.2)
		c.material_override.albedo_color = tint


static func _spec(species: String) -> Dictionary:
	match species:
		"albacore":
			return {"back": Color8(30, 58, 96), "belly": Color8(206, 214, 220), "maxw": 15.0, "peak": 0.30,
				"tip": 0.10, "ped": 0.07, "eye": 3.5, "kh": 0.92, "tail": [36.0, 20.0],
				"pect": [64.0, 0.26, 4.0, 0.5], "stripe": Color8(96, 156, 214), "stripe_t": [0.2, 0.9],
				"fins": [[0.2, 0.42, 0.26, 14.0, 1, "fin"], [0.6, 0.7, 0.65, 5.0, 1, "fin"],
					[0.6, 0.74, 0.64, 10.0, -1, "fin"], [0.76, 0.84, 0.8, 4.0, -1, "fin"]]}
		"yellowfin":
			return {"back": Color8(28, 50, 86), "belly": Color8(198, 200, 190), "maxw": 17.0, "peak": 0.36,
				"tip": 0.10, "ped": 0.06, "eye": 3.5, "kh": 0.88, "tail": [38.0, 21.0],
				"pect": [36.0, 0.27, 4.0, 0.7], "stripe": Color8(238, 198, 42), "stripe_t": [0.18, 0.95],
				"sickles": [[[[0.18, 0.0], [0.22, 40.0], [0.3, 28.0], [0.4, 12.0], [0.46, 0.0]], 1, "accent"],
					[[[0.6, 0.0], [0.63, 28.0], [0.7, 16.0], [0.76, 0.0]], -1, "accent"]],
				"fins": [[0.5, 0.53, 0.515, 5.0, 1, "accent"], [0.55, 0.58, 0.565, 5.0, 1, "accent"],
					[0.6, 0.63, 0.615, 5.0, 1, "accent"], [0.8, 0.83, 0.815, 5.0, -1, "accent"],
					[0.85, 0.88, 0.865, 5.0, -1, "accent"], [0.9, 0.93, 0.915, 5.0, -1, "accent"]]}
		"bigeye":
			return {"back": Color8(44, 50, 76), "belly": Color8(212, 205, 190), "maxw": 21.0, "peak": 0.30,
				"tip": 0.14, "ped": 0.07, "eye": 5.5, "kh": 1.05, "tail": [40.0, 24.0],
				"pect": [32.0, 0.25, 5.0, 0.7], "stripe": Color8(86, 120, 170), "stripe_t": [0.2, 0.9],
				"fins": [[0.2, 0.42, 0.25, 14.0, 1, "fin"], [0.6, 0.7, 0.65, 5.0, 1, "fin"],
					[0.55, 0.74, 0.62, 10.0, -1, "fin"], [0.76, 0.84, 0.8, 4.0, -1, "fin"]]}
		"swordfish":
			return {"back": Color8(62, 56, 76), "belly": Color8(170, 166, 172), "maxw": 18.0, "peak": 0.42,
				"tip": 0.06, "ped": 0.05, "eye": 4.5, "kh": 0.9, "tail": [46.0, 32.0],
				"pect": [32.0, 0.30, 3.0, 0.8], "bill": Color8(70, 72, 80),
				"fins": [[0.12, 0.5, 0.2, 24.0, 1, "fin"], [0.7, 0.86, 0.78, 6.0, -1, "fin"]]}
		"blue shark":
			# Pointed snout (nose 1.0 makes the front a cone), tall first dorsal, long pectorals,
			# and an upper tail lobe much longer than the lower.
			return {"back": Color8(44, 100, 176), "belly": Color8(226, 232, 238), "maxw": 13.5, "peak": 0.42,
				"tip": 0.02, "ped": 0.05, "eye": 3.0, "kh": 0.8, "nose": 1.0,
				"tail_poly": [Vector2(144.0, 0.0), Vector2(210.0, -30.0), Vector2(182.0, -4.0),
					Vector2(170.0, 12.0), Vector2(144.0, 0.0)],
				"pect": [90.0, 0.2, 10.0, 0.55],
				"fins": [[0.3, 0.46, 0.34, 28.0, 1, "fin"], [0.74, 0.84, 0.79, 6.0, 1, "fin"],
					[0.72, 0.82, 0.77, 6.0, -1, "fin"]]}
	return _spec("albacore")


## Half-girth at t (0 snout, 1 tail wrist), in px. Same curve as _prof in game.py.
static func _prof(t: float, peak: float, tip: float, ped: float, nose: float = 0.8) -> float:
	if t < peak:
		return tip + (1.0 - tip) * pow(sin(t / peak * PI / 2.0), nose)
	return ped + (1.0 - ped) * pow(cos((t - peak) / (1.0 - peak) * PI / 2.0), 1.25)


static func _hw_px(sp: Dictionary, t: float) -> float:
	return float(sp["maxw"]) * _prof(t, float(sp["peak"]), float(sp["tip"]), float(sp["ped"]), float(sp.get("nose", 0.8)))


static func _build(species: String) -> Array:
	var sp := _spec(species)
	var lm: float = float(Data.FISH_SIZE[species]) * 1.5
	var tail_max := BODY_PX + 0.0
	var tail_pts: Array = []
	var pw := _hw_px(sp, 0.97) + 1.0      # half-height at the tail wrist, as in game.py
	if sp.has("tail_poly"):
		tail_pts = sp["tail_poly"].duplicate()
		tail_pts[0] = Vector2(BODY_PX - 6.0, -pw)
		tail_pts[4] = Vector2(BODY_PX - 6.0, pw)
	else:
		var tl: float = sp["tail"][0]
		var tw: float = sp["tail"][1]
		tail_pts = [Vector2(BODY_PX - 6.0, -pw), Vector2(BODY_PX + tl * 0.45, -tw * 0.7), Vector2(BODY_PX + tl, -tw),
			Vector2(BODY_PX + tl * 0.78, -tw * 0.28), Vector2(BODY_PX + tl * 0.6, 0.0),
			Vector2(BODY_PX + tl * 0.78, tw * 0.28), Vector2(BODY_PX + tl, tw),
			Vector2(BODY_PX + tl * 0.45, tw * 0.7), Vector2(BODY_PX - 6.0, pw)]
	for p in tail_pts:
		tail_max = maxf(tail_max, p.x)
	var k := lm / tail_max         # metres per px
	var kv := k * float(sp["kh"])  # vertical scale: body depth
	var back: Color = sp["back"]
	var belly: Color = sp["belly"]
	var fin_col := back.lerp(Color.WHITE, 0.06)
	var accent := Color8(242, 204, 52)
	var parts: Array = []

	# Body: rings of vertices along x. Vertex colour: pale belly, dark back, optional lateral stripe.
	var pos: Array = []
	var nrm: Array = []
	var col: Array = []
	for i in STATIONS:
		var t := float(i) / float(STATIONS - 1)
		var hw := _hw_px(sp, t) * k
		var hh := hw * float(sp["kh"])
		var X := lm * 0.5 - BODY_PX * t * k
		var rp: Array = []
		var rn: Array = []
		var rc: Array = []
		for j in RINGS_AROUND:
			var a := TAU * float(j) / float(RINGS_AROUND)
			var ca := cos(a)
			var sa := sin(a)
			rp.append(Vector3(X, hh * ca, hw * sa))
			rn.append(Vector3(0.0, ca / hh, sa / hw).normalized())
			var w := (ca + 1.0) * 0.5
			var c: Color = belly.lerp(back, smoothstep(0.45, 0.8, w))
			if sp.has("stripe") and absf(ca) < 0.2 and t >= float(sp["stripe_t"][0]) and t <= float(sp["stripe_t"][1]):
				c = sp["stripe"]
			rc.append(c)
		pos.append(rp)
		nrm.append(rn)
		col.append(rc)
	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STATIONS - 1:
		for j in RINGS_AROUND:
			var j2 := (j + 1) % RINGS_AROUND
			_vtx(body_st, pos[i][j], nrm[i][j], col[i][j])
			_vtx(body_st, pos[i][j2], nrm[i][j2], col[i][j2])
			_vtx(body_st, pos[i + 1][j2], nrm[i + 1][j2], col[i + 1][j2])
			_vtx(body_st, pos[i][j], nrm[i][j], col[i][j])
			_vtx(body_st, pos[i + 1][j2], nrm[i + 1][j2], col[i + 1][j2])
			_vtx(body_st, pos[i + 1][j], nrm[i + 1][j], col[i + 1][j])
	parts.append({"mesh": body_st.commit(), "vc": true, "base": Color.WHITE, "xf": Transform3D.IDENTITY})

	# Fins and tail, all with vertex colours, in one mesh. Vertical fins lie in the XY plane.
	var fin_st := SurfaceTool.new()
	fin_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := Vector3(0, 0, 1)
	var ny := Vector3(0, 1, 0)
	# tail: 2D outline (x from snout, y from centre) to X and Y
	var tp: Array = []
	for p in tail_pts:
		tp.append(Vector3(lm * 0.5 - p.x * k, -p.y * kv, 0.0))
	for i in range(1, tp.size() - 1):
		_tri(fin_st, tp[0], tp[i], tp[i + 1], nz, fin_col)
	# sickle-shaped fins: outline as [t, height px] points, base on the body
	for sk in sp.get("sickles", []):
		var c := accent if sk[2] == "accent" else fin_col
		var side: float = sk[1]
		var pv: Array = []
		for p in sk[0]:
			var t: float = p[0]
			var h: float = p[1]
			pv.append(Vector3(lm * 0.5 - BODY_PX * t * k, side * (_hw_px(sp, t) * k * float(sp["kh"]) * 0.8 + h * kv), 0.0))
		for i in range(1, pv.size() - 1):
			_tri(fin_st, pv[0], pv[i], pv[i + 1], Vector3.UP, c)   # up-facing normal: the sun lights sickles properly
	# dorsal, anal, finlets: [t0, t1, t_apex, h px, side, colour key]
	for f in sp["fins"]:
		var t0: float = f[0]
		var t1: float = f[1]
		var ta: float = f[2]
		var h: float = f[3]
		var side: float = f[4]
		var c := accent if f[5] == "accent" else fin_col
		var b0 := Vector3(lm * 0.5 - BODY_PX * t0 * k, side * _hw_px(sp, t0) * k * float(sp["kh"]) * 0.8, 0.0)
		var b1 := Vector3(lm * 0.5 - BODY_PX * t1 * k, side * _hw_px(sp, t1) * k * float(sp["kh"]) * 0.8, 0.0)
		var apex := Vector3(lm * 0.5 - BODY_PX * ta * k, side * (_hw_px(sp, ta) * k * float(sp["kh"]) * 0.8 + h * kv), 0.0)
		_tri(fin_st, b0, b1, apex, nz, c)
	# pectoral fins: hang from the flank, planes in the XY plane at the side
	var pl: Array = sp["pect"]
	var plen: float = pl[0]
	var pt: float = pl[1]
	var pbase: float = pl[2]
	var pang: float = pl[3]
	for s in [-1.0, 1.0]:
		var zf: float = s * _hw_px(sp, pt) * k * 0.9
		var xb := BODY_PX * pt
		var yb := -_hw_px(sp, pt) * kv * 0.1
		var pf := Vector3(lm * 0.5 - (xb + pbase) * k, yb, zf)
		var pb := Vector3(lm * 0.5 - (xb - pbase) * k, yb, zf)
		var tip := Vector3(lm * 0.5 - (xb + plen * cos(pang)) * k, -plen * sin(pang) * kv, zf)
		_tri(fin_st, pf, pb, tip, Vector3(s * 0.0, 0.0, s), fin_col)
	parts.append({"mesh": fin_st.commit(), "vc": true, "base": Color.WHITE, "xf": Transform3D.IDENTITY})

	# Swordfish bill: a tapered cylinder from inside the snout, pointing forward (+x).
	if sp.has("bill"):
		var bill := CylinderMesh.new()
		bill.top_radius = 0.0
		bill.bottom_radius = 4.5 * k
		bill.height = 64.0 * k
		bill.radial_segments = 12
		var xf := Transform3D(Basis(Vector3(0, 0, 1), -PI / 2.0), Vector3(lm * 0.5 + 24.0 * k, 0.0, 0.0))
		parts.append({"mesh": bill, "vc": false, "base": sp["bill"], "xf": xf})

	# Eyes: white ball, black pupil pushed out from it, on the flank of the head.
	var eye_r: float = float(sp["eye"]) + 1.0
	for s in [-1.0, 1.0]:
		var ep := Vector3(lm * 0.5 - 16.5 * k, 0.12 * _hw_px(sp, 0.11) * k * float(sp["kh"]),
				s * _hw_px(sp, 0.11) * k * 0.74)
		var white := SphereMesh.new()
		white.radius = eye_r * k
		white.height = 2.0 * eye_r * k
		parts.append({"mesh": white, "vc": false, "base": Color8(228, 228, 214), "xf": Transform3D(Basis(), ep)})
		var pupil := SphereMesh.new()
		pupil.radius = float(sp["eye"]) * k
		pupil.height = 2.0 * float(sp["eye"]) * k
		parts.append({"mesh": pupil, "vc": false, "base": Color8(10, 10, 14),
				"xf": Transform3D(Basis(), ep + Vector3(0.0, 0.0, s * eye_r * k * 0.55))})
	return parts


static func _vtx(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.add_vertex(p)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	_vtx(st, a, n, col)
	_vtx(st, b, n, col)
	_vtx(st, c, n, col)
