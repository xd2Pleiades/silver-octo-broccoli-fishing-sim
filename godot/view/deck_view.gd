class_name DeckView
extends Node3D
## What happens on the deck: loose fish, fish on the cutting table, blood and slime decals, standing
## water, green water over the rail with its foam, spray, splats, hatch states, wetness, lamps by
## daylight, and gulls over the hotspots. Reads the simulation only; sets view nodes.

const DECAL_Y := 0.035           # decals sit this far above the planks, metres
const FISH_Y := 0.12             # a loose fish lies with its belly this high
const TABLE_Y := 0.95            # top of the cutting table, metres
const SPRAY_MAX := 300
const SPLAT_MAX := 200
const GULLS_PER_SPOT := 3
const GULL_RADIUS := 38.0
const GULL_HEIGHT := 26.0
const SLIME_COLOUR := Color(0.62, 0.66, 0.36)
const BLOOD_COLOUR := Color(0.5, 0.04, 0.03)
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
var _splat_mm: MultiMesh = MultiMesh.new()
var _gulls: Array = []
var _time := 0.0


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
	_sync_splats(ship)
	_sync_ship_state(ship)
	_sync_gulls(sea)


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
	_root.add_child(mi)


func _build_spray() -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.96, 1.0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_mm.transform_format = MultiMesh.TRANSFORM_3D
	_spray_mm.mesh = sm
	_spray_mm.instance_count = SPRAY_MAX
	_spray_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _spray_mm
	mmi.material_override = mat
	_root.add_child(mmi)


func _build_splats() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.01
	cm.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_splat_mm.transform_format = MultiMesh.TRANSFORM_3D
	_splat_mm.use_colors = true
	_splat_mm.mesh = cm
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
		node.transform = Transform3D(Basis(Vector3.UP, -float(it.angle)), Vector3(p.x * Data.U, FISH_Y, p.y * Data.U))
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
		node.transform = Transform3D(Basis.IDENTITY, Vector3(x * Data.U, TABLE_Y, y * Data.U))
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


func _make_patch(p) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	for v in p.shape:
		verts.append(Vector3(v.x * Data.U, 0.0, v.y * Data.U))
	var n: int = p.shape.size()
	for i in n:
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + (i + 1) % n)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.2
	mat.metallic_specular = 0.6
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


## Green water on the planks (the wash sheets) and the foam streaks behind them, as one
## ImmediateMesh in ship-local metres.
func _sync_washes(ship) -> void:
	var quads: Array = []
	for w in ship.washes:
		var st: float = clampf(float(w.strength()), 0.0, 1.0)
		if st <= 0.01:
			continue
		var r: Rect2 = w.rect(ship)
		var y: float = DECAL_Y + 0.08 * st
		quads.append([_corner(r.position.x, r.position.y, y), _corner(r.end.x, r.position.y, y),
				_corner(r.end.x, r.end.y, y), _corner(r.position.x, r.end.y, y),
				Color(WATER_COLOUR.r, WATER_COLOUR.g, WATER_COLOUR.b, 0.6 * st)])
	for f in ship.deck_foam:
		var life: float = maxf(float(f[3]), 0.01)
		var a: float = clampf(1.0 - float(f[2]) / life, 0.0, 1.0)
		if a <= 0.01:
			continue
		var vel: Vector2 = f[1]
		var dir: Vector2 = vel.normalized() if vel.length() > 0.01 else Vector2.RIGHT
		var perp: Vector2 = dir.orthogonal()
		var c: Vector2 = f[0]
		var h: float = float(f[4]) * 0.5
		var hw: float = float(f[5]) * 0.5
		var y: float = DECAL_Y + 0.1
		quads.append([_corner_p(c - dir * h - perp * hw, y), _corner_p(c + dir * h - perp * hw, y),
				_corner_p(c + dir * h + perp * hw, y), _corner_p(c - dir * h + perp * hw, y),
				Color(FOAM_COLOUR.r, FOAM_COLOUR.g, FOAM_COLOUR.b, 0.8 * a)])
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


func _sync_spray(ship) -> void:
	var n: int = mini(ship.spray.size(), SPRAY_MAX)
	for i in n:
		var sp: Array = ship.spray[i]
		var p: Vector2 = sp[0]
		var life: float = maxf(float(sp[3]), 0.01)
		var k: float = clampf(float(sp[2]) / life, 0.0, 1.0)
		var h: float = 0.3 + 1.2 * sin(PI * k)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.0 - 0.6 * k)), Vector3(p.x * Data.U, h, p.y * Data.U))
		_spray_mm.set_instance_transform(i, xf)
	_spray_mm.visible_instance_count = n


func _sync_splats(ship) -> void:
	var n: int = 0
	for sp in _g.splats:
		if n >= SPLAT_MAX:
			break
		var p: Vector2 = sp[0]
		if not ship.on_deck(p):
			continue
		var life: float = maxf(float(sp[3]), 0.01)
		var k: float = clampf(float(sp[2]) / life, 0.0, 1.0)
		var size: float = (float(sp[4]) if sp.size() > 4 else 3.0) * Data.U * 2.5
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(size, 1.0, size)), Vector3(p.x * Data.U, DECAL_Y * 0.5, p.y * Data.U))
		_splat_mm.set_instance_transform(n, xf)
		_splat_mm.set_instance_color(n, Color(BLOOD_COLOUR.r, BLOOD_COLOUR.g, BLOOD_COLOUR.b, 0.85 * (1.0 - k)))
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
