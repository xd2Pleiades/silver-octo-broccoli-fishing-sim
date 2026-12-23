class_name DeckView
extends Node3D
## What happens on the deck: loose fish, fish on the cutting table, blood and slime decals, standing
## water, green water over the rail (a thin translucent sheet with a foamy leading edge that drains),
## spray droplets and a mist sheet, blood splats, hatch states, wetness, lamps by daylight, and gulls
## over the hotspots. Reads the simulation only; sets view nodes.

const DECAL_Y := 0.035           # decals sit this far above the planks, metres
const FISH_Y := 0.12             # a loose fish lies with its belly this high
const TABLE_Y := 0.95            # top of the cutting table, metres
const SPRAY_MAX := 300
const SPLAT_MAX := 200
const MIST_MAX := 60
const FOAM_W_M := 0.35           # width of the foamy leading edge, metres
const FOAM_SEG := 6
const GULLS_PER_SPOT := 3
const GULL_RADIUS := 38.0
const GULL_HEIGHT := 26.0
const SLIME_COLOUR := Color(0.62, 0.66, 0.36)
const BLOOD_COLOUR := Color(0.34, 0.02, 0.02)
const WATER_COLOUR := Color(0.55, 0.78, 0.88)
const FOAM_COLOUR := Color(0.96, 0.98, 1.0)

## Set by main before setup(): the ShipModel gets set_hatch, set_wet and set_lamps.
var ship_model = null
var view_level: int = Data.MAIN  # set by main each frame

var _g = null                    # Game, untyped
var _root: Node3D                # ship-local frame, takes the ship transform each sync
var _fish_nodes: Dictionary = {}   # FishItem -> Node3D
var _table_nodes: Dictionary = {}  # Catch -> Node3D
var _patch_nodes: Dictionary = {}  # Patch -> MeshInstance3D
var _water_mi: MeshInstance3D = null
var _water_mat: StandardMaterial3D = null
var _wash_im: ImmediateMesh = ImmediateMesh.new()
var _wash_mat: StandardMaterial3D = StandardMaterial3D.new()
var _spray_mm: MultiMesh = MultiMesh.new()
var _mist_mm: MultiMesh = MultiMesh.new()
var _splat_mm: MultiMesh = MultiMesh.new()
var _gulls: Array = []
var _time := 0.0
static var _soft: ImageTexture = null


func setup(game) -> void:
	_g = game
	_root = Node3D.new()
	add_child(_root)
	_build_water()
	_build_washes()
	_build_spray()
	_build_splats()


func sync(delta: float, ship_xform: Transform3D, sea) -> void:
	_time += delta
	if _g == null:
		return
	_root.transform = ship_xform
	_root.visible = view_level != Data.BELOW     # the deck is hidden when the view is below it
	var ship = _g.ship
	_sync_loose_fish()
	_sync_table_fish()
	_sync_patches()
	_sync_water(ship)
	_sync_washes(ship)
	_sync_spray(ship)
	_sync_splats()
	_sync_ship_state(ship)
	_sync_gulls(sea)


## A soft round falloff, shared by the droplets, the mist and the splats.
static func soft_texture() -> ImageTexture:
	if _soft == null:
		var n := 32
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(float(x) + 0.5, float(y) + 0.5) / float(n) * 2.0 - Vector2.ONE
				var a: float = clampf(1.0 - d.length(), 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_soft = ImageTexture.create_from_image(img)
	return _soft


## Cheap repeatable noise in 0..1 for variation between particles.
static func _hash(x: float) -> float:
	return fposmod(sin(x * 12.9898) * 43758.5453, 1.0)


func _build_water() -> void:
	_water_mat = StandardMaterial3D.new()
	_water_mat.albedo_color = Color(0.25, 0.38, 0.42, 0.5)
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_mat.roughness = 0.1
	_water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hull: PackedVector2Array = _g.ship.hull
	var verts := PackedVector3Array()
	for p in hull:
		verts.append(Vector3(p.x * Data.U, 0.0, p.y * Data.U))
	var idx: PackedInt32Array = Geometry2D.triangulate_polygon(hull)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_water_mi = MeshInstance3D.new()
	_water_mi.mesh = am
	_water_mi.material_override = _water_mat
	_water_mi.visible = false
	_root.add_child(_water_mi)


func _build_washes() -> void:
	_wash_mat.vertex_color_use_as_albedo = true
	_wash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wash_mat.roughness = 0.2
	_wash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = _wash_im
	mi.material_override = _wash_mat
	_root.add_child(mi)


## Droplets: soft billboards of varied size, fading as they fall.
func _build_spray() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = soft_texture()
	mat.albedo_color = Color(0.93, 0.97, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_spray_mm.transform_format = MultiMesh.TRANSFORM_3D
	_spray_mm.use_colors = true
	_spray_mm.mesh = qm
	_spray_mm.instance_count = SPRAY_MAX
	_spray_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _spray_mm
	mmi.material_override = mat
	_root.add_child(mmi)
	# Mist: large, very faint billboards along the front of a wash.
	var mist_mat: StandardMaterial3D = mat.duplicate()
	mist_mat.albedo_color = Color(0.95, 0.97, 1.0)
	_mist_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mist_mm.use_colors = true
	_mist_mm.mesh = qm
	_mist_mm.instance_count = MIST_MAX
	_mist_mm.visible_instance_count = 0
	var mmi2 := MultiMeshInstance3D.new()
	mmi2.multimesh = _mist_mm
	mmi2.material_override = mist_mat
	_root.add_child(mmi2)


## Blood splats: soft flat blobs lying on the planks.
func _build_splats() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = soft_texture()
	mat.albedo_color = Color(1, 1, 1, 1)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_splat_mm.transform_format = MultiMesh.TRANSFORM_3D
	_splat_mm.use_colors = true
	_splat_mm.mesh = qm
	_splat_mm.instance_count = SPLAT_MAX
	_splat_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _splat_mm
	mmi.material_override = mat
	_root.add_child(mmi)


func _sync_loose_fish() -> void:
	var seen := {}
	for it in _g.items:
		seen[it] = true
		var node: Node3D = _fish_nodes.get(it, null)
		if node == null:
			node = FishModel.make(str(it.fish.name))
			FishModel.set_quality(node, float(it.fish.quality), bool(it.fish.bled))
			_root.add_child(node)
			_fish_nodes[it] = node
		var p: Vector2 = it.pos
		FishModel.lie_on_side(node, Vector2(p.x * Data.U, p.y * Data.U), -float(it.angle), DECAL_Y)
	_prune(_fish_nodes, seen)


func _sync_table_fish() -> void:
	var table: Rect2 = _g.ship.table
	var raw: Array = _g.table.raw
	var seen := {}
	for i in raw.size():
		var c = raw[i]
		seen[c] = true
		var node: Node3D = _table_nodes.get(c, null)
		if node == null:
			node = FishModel.make(str(c.name))
			FishModel.set_quality(node, float(c.quality), bool(c.bled))
			_root.add_child(node)
			_table_nodes[c] = node
		# Two columns of fish along the table, nose to the bow.
		var col: int = i % 2
		var row: int = i / 2
		var x: float = table.position.x + (float(row) + 0.5) * table.size.x / 3.0
		var y: float = table.position.y + (float(col) + 0.5) * table.size.y / 2.0
		FishModel.lie_on_side(node, Vector2(x * Data.U, y * Data.U), 0.0, TABLE_Y)
	_prune(_table_nodes, seen)


func _prune(nodes: Dictionary, seen: Dictionary) -> void:
	for k in nodes.keys():
		if not seen.has(k):
			nodes[k].queue_free()
			nodes.erase(k)


func _sync_patches() -> void:
	var seen := {}
	for p in _g.patches:
		seen[p] = true
		var mi: MeshInstance3D = _patch_nodes.get(p, null)
		if mi == null:
			mi = _make_patch(p)
			_root.add_child(mi)
			_patch_nodes[p] = mi
		var base: Color = SLIME_COLOUR if str(p.kind) == "slime" else BLOOD_COLOUR
		var fade: float = clampf(1.0 - float(p.age) / maxf(float(p.life), 1.0), 0.0, 1.0)
		var mat: StandardMaterial3D = mi.material_override
		mat.albedo_color = Color(base.r, base.g, base.b, 0.85 * fade)
	_prune(_patch_nodes, seen)


## A blood or slime patch: a solid core with a ragged edge that fades to nothing outside it.
func _make_patch(p) -> MeshInstance3D:
	var n: int = p.shape.size()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	cols.append(Color(1, 1, 1, 1))
	for v in p.shape:
		verts.append(Vector3(v.x * Data.U, 0.0, v.y * Data.U))
		cols.append(Color(1, 1, 1, 1))
	for i in n:
		var v: Vector2 = p.shape[i]
		var grow: float = 1.2 + 0.35 * _hash(float(i) * 2.7 + p.pos.x * 0.1 + p.pos.y * 0.3)
		var q: Vector2 = v * grow
		verts.append(Vector3(q.x * Data.U, 0.0, q.y * Data.U))
		cols.append(Color(1, 1, 1, 0))
	for i in n:
		var i1: int = (i + 1) % n
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + i1)
		idx.append(1 + i)
		idx.append(1 + n + i1)
		idx.append(1 + i1)
		idx.append(1 + i)
		idx.append(1 + n + i)
		idx.append(1 + n + i1)
		idx.append(1 + i)
		idx.append(1 + n + i1)
		idx.append(1 + i1)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35
	mat.metallic_specular = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.position = Vector3(p.pos.x * Data.U, DECAL_Y, p.pos.y * Data.U)
	return mi


func _sync_water(ship) -> void:
	var flood: float = clampf(float(ship.flood), 0.0, 1.0)
	_water_mi.visible = flood > 0.01
	_water_mi.position.y = DECAL_Y * 0.5 + 0.05 * flood
	_water_mat.albedo_color.a = 0.25 + 0.35 * flood


## Green water on the planks: a thin translucent sheet from the rail to its front, with a foamy
## leading edge split into segments of varying strength. Strength falls as it drains. One
## ImmediateMesh in ship-local metres, rebuilt each frame.
func _sync_washes(ship) -> void:
	var quads: Array = []
	var foam_w: float = FOAM_W_M / Data.U
	for w in ship.washes:
		var st: float = clampf(float(w.strength()), 0.0, 1.0)
		if st <= 0.01:
			continue
		var r: Rect2 = w.rect(ship)
		var y: float = DECAL_Y + 0.03
		quads.append([_corner(r.position.x, r.position.y, y), _corner(r.end.x, r.position.y, y),
				_corner(r.end.x, r.end.y, y), _corner(r.position.x, r.end.y, y),
				Color(WATER_COLOUR.r, WATER_COLOUR.g, WATER_COLOUR.b, 0.32 * st)])
		var fr: Array = w.front(ship)
		var a: Vector2 = fr[0]
		var b: Vector2 = fr[1]
		var dir: Vector2 = w.dir
		var back: Vector2 = -dir * foam_w
		var seed_v: float = float(w.age) * 9.0 + a.x * 0.01 + a.y * 0.02
		for i in FOAM_SEG:
			var p0: Vector2 = a.lerp(b, float(i) / FOAM_SEG)
			var p1: Vector2 = a.lerp(b, float(i + 1) / FOAM_SEG)
			var al: float = st * (0.35 + 0.6 * _hash(seed_v + float(i)))
			quads.append([_corner_p(p0, DECAL_Y + 0.08), _corner_p(p1, DECAL_Y + 0.08),
					_corner_p(p1 + back, DECAL_Y + 0.08), _corner_p(p0 + back, DECAL_Y + 0.08),
					Color(FOAM_COLOUR.r, FOAM_COLOUR.g, FOAM_COLOUR.b, 0.75 * al)])
	for f in ship.deck_foam:
		var life: float = maxf(float(f[3]), 0.01)
		var a2: float = clampf(1.0 - float(f[2]) / life, 0.0, 1.0)
		if a2 <= 0.01:
			continue
		var vel: Vector2 = f[1]
		var fdir: Vector2 = vel.normalized() if vel.length() > 0.01 else Vector2.RIGHT
		var perp: Vector2 = fdir.orthogonal()
		var c: Vector2 = f[0]
		var h: float = float(f[4]) * 0.5
		var hw: float = float(f[5]) * 0.5
		var yf: float = DECAL_Y + 0.1
		# A streak that tapers to nothing at both ends, so it reads as foam and not as a plank.
		var fc := Color(FOAM_COLOUR.r, FOAM_COLOUR.g, FOAM_COLOUR.b, 0.55 * a2)
		var tip: Vector2 = fdir * h * (1.0 + 0.4 * _hash(c.x))
		quads.append([_corner_p(c - tip, yf), _corner_p(c - perp * hw, yf),
				_corner_p(c + tip, yf), _corner_p(c + perp * hw, yf), fc])
	_wash_im.clear_surfaces()
	if quads.is_empty():
		return
	_wash_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _wash_mat)
	for q in quads:
		var col: Color = q[4]
		for vi in [0, 1, 2, 0, 2, 3]:
			_wash_im.surface_set_color(col)
			_wash_im.surface_add_vertex(q[vi])
	_wash_im.surface_end()


func _corner(x: float, y: float, h: float) -> Vector3:
	return Vector3(x * Data.U, h, y * Data.U)


func _corner_p(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x * Data.U, h, p.y * Data.U)


## Droplets from ship.spray: each one rises and falls on its own arc, varies in size and fades.
## A mist puff sits at the front of each wash.
func _sync_spray(ship) -> void:
	var n: int = mini(ship.spray.size(), SPRAY_MAX)
	for i in n:
		var sp: Array = ship.spray[i]
		var p: Vector2 = sp[0]
		var life: float = maxf(float(sp[3]), 0.01)
		var k: float = clampf(float(sp[2]) / life, 0.0, 1.0)
		var hv: float = _hash(float(i) * 3.17 + float(sp[2]) * 1.7)
		var h: float = 0.25 + (0.6 + 1.1 * hv) * sin(PI * k)
		var size: float = (0.09 + 0.12 * _hash(float(i) * 5.3 + 1.1)) * (1.0 - 0.5 * k)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3(p.x * Data.U, h, p.y * Data.U))
		_spray_mm.set_instance_transform(i, xf)
		var alpha: float = (1.0 - k) * (0.55 + 0.35 * hv)
		_spray_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, alpha))
	_spray_mm.visible_instance_count = n

	var m := 0
	for w in ship.washes:
		var st: float = clampf(float(w.strength()), 0.0, 1.0)
		if st <= 0.05 or m >= MIST_MAX:
			continue
		var fr: Array = w.front(ship)
		var a: Vector2 = fr[0]
		var b: Vector2 = fr[1]
		for j in 8:
			if m >= MIST_MAX:
				break
			var t: float = (float(j) + 0.5) / 8.0
			var q: Vector2 = a.lerp(b, t)
			var mv: float = _hash(float(j) * 2.3 + float(w.age) * 4.0)
			var pos := Vector3(q.x * Data.U, 0.9 + 0.6 * mv, q.y * Data.U)
			var sz: float = 1.2 + 1.2 * mv
			_mist_mm.set_instance_transform(m, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sz), pos))
			_mist_mm.set_instance_color(m, Color(1.0, 1.0, 1.0, 0.16 * st))
			m += 1
	_mist_mm.visible_instance_count = m


func _sync_splats() -> void:
	var n: int = 0
	for sp in _g.splats:
		if n >= SPLAT_MAX:
			break
		var p: Vector2 = sp[0]
		if not _g.ship.on_deck(p):
			continue
		var life: float = maxf(float(sp[3]), 0.01)
		var k: float = clampf(float(sp[2]) / life, 0.0, 1.0)
		var base: float = (float(sp[4]) if sp.size() > 4 else 3.0) * Data.U * 6.0
		var size: float = base * (0.7 + 0.6 * _hash(float(n) * 1.9 + p.x))
		var ang: float = _hash(float(n) * 7.1 + p.y) * TAU
		var lie: Basis = Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, -PI * 0.5)
		var xf := Transform3D(lie.scaled(Vector3(size, size, 1.0)), Vector3(p.x * Data.U, DECAL_Y * 0.5, p.y * Data.U))
		_splat_mm.set_instance_transform(n, xf)
		_splat_mm.set_instance_color(n, Color(BLOOD_COLOUR.r, BLOOD_COLOUR.g, BLOOD_COLOUR.b, 0.8 * (1.0 - k)))
		n += 1
	_splat_mm.visible_instance_count = n


func _sync_ship_state(ship) -> void:
	if ship_model == null:
		return
	for key in ship.hatch_states.keys():
		ship_model.set_hatch(str(key), bool(ship.hatch_is_open(str(key))))
	ship_model.set_wet(float(ship.wet))
	ship_model.set_lamps(1.0 - float(_g.world.daylight()))


## Gulls circle over each hotspot, in world metres, and show only in daylight.
func _sync_gulls(sea) -> void:
	var spots: Array = _g.world.hotspots
	var day: float = float(_g.world.daylight())
	var need: int = 0
	for h in spots:
		if float(h.strength_now) > 0.2:
			need += GULLS_PER_SPOT
	while _gulls.size() < need:
		var gl: Node3D = Props.gull()
		add_child(gl)
		_gulls.append(gl)
	var used: int = 0
	for h in spots:
		if float(h.strength_now) <= 0.2:
			continue
		var hp: Vector2 = h.pos()
		var centre := Vector3(hp.x * Data.U, 0.0, hp.y * Data.U)
		for i in GULLS_PER_SPOT:
			var gl: Node3D = _gulls[used]
			used += 1
			var a: float = _time * 0.35 + float(i) * TAU / GULLS_PER_SPOT + float(used) * 0.7
			var pos := centre + Vector3(cos(a) * GULL_RADIUS, GULL_HEIGHT + sin(_time * 0.7 + float(i)) * 2.0, sin(a) * GULL_RADIUS)
			var heading: float = atan2(cos(a), -sin(a))
			gl.transform = Transform3D(Basis(Vector3.UP, -heading), pos)
			gl.visible = day > 0.25
			Props.flap(gl, _time * 9.0 + float(i))
	for k in range(used, _gulls.size()):
		_gulls[k].visible = false
