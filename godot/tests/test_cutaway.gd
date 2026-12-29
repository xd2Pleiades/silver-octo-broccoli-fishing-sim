extends "res://tests/test_base.gd"
## Cutaway checks: at level 1 the bridge has walls 0.9 m above its floor on all four sides and no roof;
## the sea trench in the cutaway is outside the hull; set_cutaway on then off restores the visibility of
## every node of ShipModel and SeaView.

const HULL_HALF_L := 16.5        # ShipModel.LEN / 2
const HULL_BOTTOM := -3.2        # ShipModel.KEEL_Y
const HULL_TOP := 1.2            # the highest point of the hull at the bow


func _model() -> ShipModel:
	var m := ShipModel.new()
	Engine.get_main_loop().root.add_child(m)
	m.build()
	return m


func _sea() -> SeaView:
	var s := SeaView.new()
	Engine.get_main_loop().root.add_child(s)
	return s


func _free(n: Node) -> void:
	n.get_parent().remove_child(n)
	n.free()


## Every Node3D under n, depth first.
func _all(n: Node, out: Array = []) -> Array:
	for c in n.get_children():
		if c is Node3D:
			out.append(c)
		_all(c, out)
	return out


func _visible_map(nodes: Array) -> Dictionary:
	var d := {}
	for n in nodes:
		d[n.get_instance_id()] = (n as Node3D).visible
	return d


func test_bridge_walls_level_1() -> void:
	var m := _model()
	m.set_view_level(Data.WHEELHOUSE)
	var floor_y: float = Data.LEVEL_Y[Data.WHEELHOUSE]
	var top := {"aft": -INF, "fore": -INF, "port": -INF, "starboard": -INF}
	var walls := 0
	# the walls are merged into one mesh per layer and material, so the vertices are sorted by side
	for n in m.layer_nodes("wh_low") + m.layer_nodes("wh_low_s"):
		if not n.visible or not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p: Vector3 = mi.global_transform * v
				# a vertex counts for every wall plane it lies on (the corners lie on two)
				var hit := false
				if absf(p.z - ShipModel.WH_ZN) < 0.2:
					top["port"] = maxf(float(top["port"]), p.y)
					hit = true
				if absf(p.z - ShipModel.WH_ZP) < 0.2:
					top["starboard"] = maxf(float(top["starboard"]), p.y)
					hit = true
				if absf(p.x - ShipModel.WH_X0) < 0.2:
					top["aft"] = maxf(float(top["aft"]), p.y)
					hit = true
				if absf(p.x - ShipModel.WH_X1) < 0.2:
					top["fore"] = maxf(float(top["fore"]), p.y)
					hit = true
				if hit:
					walls += 1
	check(walls >= 4, "level 1 has wall vertices on the bridge (%d)" % walls)
	for side in top:
		near(float(top[side]) - floor_y, 0.9, 0.1, "level 1 %s wall reaches 0.9 m above the bridge floor" % side)
	for n in m.layer_nodes("roof") + m.layer_nodes("roof_plate"):
		check(not n.visible, "level 1: roof piece %s is hidden" % n.name)
	_free(m)


func test_cutaway_sea_outside_hull() -> void:
	var m := _model()
	var sea := _sea()
	m.set_cutaway(true)
	sea.set_cutaway(true)
	var hw: float = ShipModel.BEAM * 0.5
	var box := AABB(Vector3(-HULL_HALF_L, HULL_BOTTOM, -hw), Vector3(2.0 * HULL_HALF_L, HULL_TOP - HULL_BOTTOM, 2.0 * hw))
	var checked := 0
	for c in _all(sea):
		if not (c is MeshInstance3D) or not c.visible:
			continue
		var mi := c as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			continue   # the sea surface: the hull's water is cut out in sea.gdshader, not by geometry
		checked += 1
		var b: AABB = mi.global_transform * mi.get_aabb()
		check(not b.intersects(box), "visible trench mesh %s is outside the hull" % mi.name)
	check(checked > 0, "the cutaway trench has visible meshes (%d)" % checked)
	_free(sea)
	_free(m)


func test_cutaway_toggle_restores_visibility() -> void:
	var m := _model()
	var sea := _sea()
	for lvl in [Data.WHEELHOUSE, Data.MAIN, Data.BELOW]:
		m.set_view_level(lvl)
		sea.set_cutaway(true)     # builds the trench once, so the snapshot below includes it
		sea.set_cutaway(false)
		m.set_cutaway(false)
		var before := _visible_map(_all(m) + _all(sea))
		m.set_cutaway(true)
		sea.set_cutaway(true)
		m.set_cutaway(false)
		sea.set_cutaway(false)
		var after := _visible_map(_all(m) + _all(sea))
		check(before.size() > 0, "level %d: nodes are counted" % lvl)
		check(before == after, "level %d: set_cutaway on then off restores the visibility of every node" % lvl)
	_free(sea)
	_free(m)
