class_name Props
extends RefCounted
## Deck and sea props, built from code. Metres, Y up. Each static function returns a new Node3D.


static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO,
		scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	m.radial_segments = 24
	m.rings = 12
	return _add(parent, m, pos, mat, Vector3.ZERO, scl)


static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = 16
	return _add(parent, m, pos, mat)


## A round tube along a polyline, radius r, parallel-transport frames. Used for hooks and handles.
static func tube(points: PackedVector3Array, r: float, col: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var side := 8
	var prev_nrm := Vector3.ZERO
	var rings: Array = []
	for i in n:
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, n - 1)]
		var tang := (b - a).normalized()
		var nrm: Vector3
		if prev_nrm == Vector3.ZERO:
			nrm = tang.cross(Vector3.UP)
			if nrm.length() < 0.01:
				nrm = tang.cross(Vector3.RIGHT)
			nrm = nrm.normalized()
		else:
			nrm = (prev_nrm - tang * prev_nrm.dot(tang)).normalized()
		prev_nrm = nrm
		var bin := tang.cross(nrm).normalized()
		var ring: Array = []
		for j in side:
			var ang := TAU * float(j) / float(side)
			var dir := nrm * cos(ang) + bin * sin(ang)
			ring.append([points[i] + dir * r, dir])
		rings.append(ring)
	for i in n - 1:
		for j in side:
			var j2 := (j + 1) % side
			var r0: Array = rings[i][j]
			var r1: Array = rings[i][j2]
			var s0: Array = rings[i + 1][j]
			var s1: Array = rings[i + 1][j2]
			for v in [r0, r1, s1, r0, s1, s0]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(col, 0.4)
	return mi


static func float_buoy() -> Node3D:
	## Orange float ball at the waterline, a pole to 1.4 m with a red flag on top.
	var root := Node3D.new()
	root.name = "FloatBuoy"
	_ball(root, 0.3, Vector3(0.0, 0.3, 0.0), _mat(Color(0.95, 0.42, 0.1), 0.6))
	_cyl(root, 0.025, 0.025, 1.1, Vector3(0.0, 0.85, 0.0), _mat(Color(0.9, 0.9, 0.88), 0.5))
	_add(root, BoxMesh.new(), Vector3(0.0, 1.25, 0.16), _mat(Color(0.85, 0.15, 0.1), 0.7), Vector3.ZERO, Vector3(0.02, 0.22, 0.32))
	return root


static func glass_float() -> Node3D:
	## Green glass float ball, translucent.
	var root := Node3D.new()
	root.name = "GlassFloat"
	var m := _mat(Color(0.3, 0.72, 0.55, 0.7), 0.1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ball(root, 0.2, Vector3(0.0, 0.2, 0.0), m)
	return root


static func hook() -> Node3D:
	## A fish hook: shank, bend and point, about 0.12 m.
	var root := Node3D.new()
	root.name = "Hook"
	var steel := Color(0.55, 0.56, 0.58)
	var pts := PackedVector3Array([
		Vector3(0.0, 0.12, 0.0), Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.0, 0.0),
		Vector3(0.01, -0.02, 0.0), Vector3(0.03, -0.03, 0.0), Vector3(0.05, -0.02, 0.0),
		Vector3(0.055, 0.01, 0.0), Vector3(0.05, 0.035, 0.0), Vector3(0.04, 0.045, 0.0)])
	root.add_child(tube(pts, 0.003, steel))
	return root


static func gull() -> Node3D:
	## A white gull, nose +x. Wings hang from joints named WingR (z+) and WingL (z-); see flap().
	var root := Node3D.new()
	root.name = "Gull"
	var white := _mat(Color(0.95, 0.95, 0.93), 0.7)
	var grey := _mat(Color(0.62, 0.66, 0.7), 0.7)
	var dark := _mat(Color(0.12, 0.13, 0.15), 0.7)
	var beak := _mat(Color(0.95, 0.75, 0.2), 0.5)
	_ball(root, 0.1, Vector3(0.0, 0.0, 0.0), white, Vector3(2.2, 0.8, 0.7))
	_ball(root, 0.05, Vector3(0.14, 0.04, 0.0), white)
	_ball(root, 0.035, Vector3(-0.2, 0.0, 0.0), grey, Vector3(0.6, 0.25, 0.7))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.012
	cone.height = 0.05
	cone.radial_segments = 10
	_add(root, cone, Vector3(0.2, 0.035, 0.0), beak, Vector3(0.0, 0.0, -PI / 2.0))
	for s in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.name = "WingR" if s > 0.0 else "WingL"
		pivot.position = Vector3(0.0, 0.03, 0.05 * s)
		root.add_child(pivot)
		_ball(pivot, 0.2, Vector3(0.0, 0.0, 0.2 * s), white, Vector3(0.7, 0.07, 1.0))
		_ball(pivot, 0.1, Vector3(0.0, -0.005, 0.36 * s), dark, Vector3(0.7, 0.06, 0.6))
	return root


## Set both wings for time t (seconds). Flaps about 2.5 times a second.
static func flap(gull: Node3D, t: float) -> void:
	var u := sin(t * TAU * 2.5) * 0.6
	var r := gull.find_child("WingR", true, false)
	var l := gull.find_child("WingL", true, false)
	if r != null:
		r.rotation = Vector3(-u, 0.0, 0.0)
	if l != null:
		l.rotation = Vector3(u, 0.0, 0.0)


static func lifeline_ring() -> Node3D:
	## Life ring standing on its edge, about 0.68 m across, facing +x.
	var root := Node3D.new()
	root.name = "LifelineRing"
	var tor := TorusMesh.new()
	tor.inner_radius = 0.22
	tor.outer_radius = 0.34
	_add(root, tor, Vector3(0.0, 0.34, 0.0), _mat(Color(0.9, 0.3, 0.12), 0.6), Vector3(PI / 2.0, 0.0, 0.0))
	return root


static func bucket() -> Node3D:
	## Plastic bucket, 0.3 m tall, with a wire handle.
	var root := Node3D.new()
	root.name = "Bucket"
	var blue := _mat(Color(0.2, 0.42, 0.7), 0.5)
	var inside := _mat(Color(0.1, 0.1, 0.12), 0.9)
	var m := CylinderMesh.new()
	m.top_radius = 0.17
	m.bottom_radius = 0.14
	m.height = 0.3
	m.radial_segments = 20
	_add(root, m, Vector3(0.0, 0.15, 0.0), blue)
	_cyl(root, 0.165, 0.165, 0.005, Vector3(0.0, 0.298, 0.0), inside)
	var handle := PackedVector3Array()
	for i in 13:
		var a := PI * float(i) / 12.0
		handle.append(Vector3(-cos(a) * 0.17, 0.15 + sin(a) * 0.2, 0.0))
	root.add_child(tube(handle, 0.008, Color(0.5, 0.5, 0.52)))
	return root


static func gaff_pole() -> Node3D:
	## Gaff: a 2 m wooden pole, upright, with a steel hook at the top.
	var root := Node3D.new()
	root.name = "GaffPole"
	_cyl(root, 0.018, 0.018, 2.0, Vector3(0.0, 1.0, 0.0), _mat(Color(0.6, 0.45, 0.28), 0.8))
	var hook_pts := PackedVector3Array([
		Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.02, 0.0), Vector3(0.04, 2.04, 0.0),
		Vector3(0.09, 2.02, 0.0), Vector3(0.11, 1.98, 0.0), Vector3(0.09, 1.94, 0.0),
		Vector3(0.06, 1.93, 0.0)])
	root.add_child(tube(hook_pts, 0.008, Color(0.55, 0.56, 0.58)))
	return root
