extends "res://tests/test_base.gd"
## Deck views: room names inside their rooms, the starboard cutaway (checked on the mesh vertices),
## the view levels, the toggle round trip, and crew shown on every level.

const LEN := 33.0                    # 1650 * Data.U
const BEAM := 8.4                    # 420 * Data.U
const KEEL := -3.2                   # ShipModel.KEEL_Y
const RAIL := 0.9                    # Data.RAIL_H
const STARBOARD := ["hull_s", "side_s", "bulwark_s", "wh_s", "front_s", "roof_plate"]
const BELOW_ROOMS := ["aft_stores", "engine_room", "ice_hold", "crew_quarters", "forepeak"]
const MAIN_NAMES := ["Hauler", "Gutting table", "Fish hatch", "Setting table", "Lifeboat"]
const CUT_NAMES := ["Bridge", "Stores", "Engine room", "Ice hold", "Crew quarters", "Forepeak"]


func _model() -> ShipModel:
	var m := ShipModel.new()
	Engine.get_main_loop().root.add_child(m)
	m.build()
	return m


func _free(n: Node) -> void:
	n.get_parent().remove_child(n)
	n.free()


## A LAYOUT rect [x, y, w, h] as metres: x and z.
func _rect(r: Array) -> Rect2:
	return Rect2(LEN * float(r[0]), BEAM * float(r[1]), LEN * float(r[2]), BEAM * float(r[3]))


## Every Node3D under n, depth first.
func _all(n: Node, out: Array = []) -> Array:
	for c in n.get_children():
		if c is Node3D:
			out.append(c)
		_all(c, out)
	return out


func _visibility(m: ShipModel) -> Array:
	var out: Array = []
	for n in _all(m):
		out.append(n.visible)
	return out


func _layer_visible(m: ShipModel, layer: String, want: bool) -> bool:
	for n in m.layer_nodes(layer):
		if n.visible != want:
			return false
	return true


func test_room_labels_sit_inside_their_rooms() -> void:
	var m := _model()
	var by_room := {}
	for r in m.room_labels():
		by_room[r["room"]] = r
	check(m.room_labels().size() == 11, "eleven room names, got %d" % m.room_labels().size())
	for key in BELOW_ROOMS:
		check(by_room.has(key), "%s has a name" % key)
		if not by_room.has(key):
			continue
		var p: Vector3 = by_room[key]["pos"]
		check(int(by_room[key]["lvl"]) == Data.BELOW, "%s is named on the lower deck" % key)
		check(_rect(Data.LAYOUT["below"][key]).has_point(Vector2(p.x, p.z)),
				"%s name is inside its room (%s)" % [key, p])
	check(by_room.has("wheelhouse"), "the bridge has a name")
	if by_room.has("wheelhouse"):
		var b: Vector3 = by_room["wheelhouse"]["pos"]
		check(by_room["wheelhouse"]["text"] == "Bridge", "the bridge name reads Bridge")
		check(_rect(Data.LAYOUT["wheelhouse"]).has_point(Vector2(b.x, b.z)), "the Bridge name is over the wheelhouse")
	var texts := []
	for r in m.room_labels():
		texts.append(r["text"])
	for t in MAIN_NAMES + ["Stores", "Engine room", "Ice hold", "Crew quarters", "Forepeak", "Bridge"]:
		check(texts.has(t), "a name reads '%s'" % t)
	_free(m)


func test_labels_show_only_the_current_level() -> void:
	var m := _model()
	var want_count := {Data.BELOW: 5, Data.MAIN: 5, Data.WHEELHOUSE: 1}
	for lvl in [Data.BELOW, Data.MAIN, Data.WHEELHOUSE]:
		m.set_view_level(lvl)
		var wrong := 0
		var shown := 0
		for r in m.room_labels():
			var lb: Label3D = r["node"]
			var want: bool = int(r["lvl"]) == lvl
			if lb.visible != want:
				wrong += 1
			if lb.visible:
				shown += 1
		check(wrong == 0, "level %d: %d name(s) show on the wrong level" % [lvl, wrong])
		check(shown == want_count[lvl], "level %d shows %d names, want %d" % [lvl, shown, want_count[lvl]])
	m.set_view_level(Data.BELOW)
	check(_layer_visible(m, "lower", true), "the lower deck light is on at level -1")
	m.set_view_level(Data.MAIN)
	check(_layer_visible(m, "lower", false), "the lower deck light is off at level 0")
	m.set_view_level(Data.BELOW)
	m.set_room_labels(false)
	var any_shown := false
	for r in m.room_labels():
		any_shown = any_shown or (r["node"] as Label3D).visible
	check(not any_shown, "no names show when room labels are off")
	m.set_room_labels(true)
	m.set_cutaway(true)
	var cut_wrong := 0
	var cut_shown := 0
	for r in m.room_labels():
		var want: bool = CUT_NAMES.has(r["text"])
		if (r["node"] as Label3D).visible != want:
			cut_wrong += 1
		if want:
			cut_shown += 1
	check(cut_wrong == 0, "the cutaway shows only Bridge and the lower-deck names (%d wrong)" % cut_wrong)
	check(cut_shown == 6, "the cutaway shows six names, got %d" % cut_shown)
	m.set_cutaway(false)
	_free(m)


func test_view_levels_hide_the_right_layers() -> void:
	var m := _model()
	m.set_view_level(Data.BELOW)
	check(_layer_visible(m, "below", true), "level -1: the lower deck shows")
	check(_layer_visible(m, "main", false), "level -1: the main deck is hidden")
	check(_layer_visible(m, "bulwark", false) and _layer_visible(m, "bulwark_s", false), "level -1: no rails show")
	check(_layer_visible(m, "side_s", false), "level -1: no deck-edge pieces show")
	check(_layer_visible(m, "roof", false) and _layer_visible(m, "roof_plate", false), "level -1: no roof")
	check(_layer_visible(m, "wh", false), "level -1: no bridge")
	check(_layer_visible(m, "hull", true) and _layer_visible(m, "hull_s", true), "level -1: the hull shows")
	m.set_view_level(Data.MAIN)
	check(_layer_visible(m, "main", true) and _layer_visible(m, "bulwark", true), "level 0: the main deck shows")
	check(_layer_visible(m, "wh", true) and _layer_visible(m, "roof", true), "level 0: the bridge and roof show")
	check(_layer_visible(m, "lower", false), "level 0: the lower deck light is off")
	m.set_view_level(Data.WHEELHOUSE)
	check(_layer_visible(m, "wh", true), "level 1: the bridge interior shows (helm, throttle, compass, radio)")
	check(_layer_visible(m, "roof", false) and _layer_visible(m, "roof_plate", false), "level 1: the bridge has no roof")
	# the bridge walls stand 0.9 m above the bridge floor at level 1 (see test_cutaway.gd); none rises above 1.05 m
	var wall_top := -INF
	for n in m.layer_nodes("wh_low") + m.layer_nodes("wh_low_s"):
		if not n.visible or not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in verts:
				wall_top = maxf(wall_top, (mi.global_transform * v).y)
	var floor_y: float = Data.LEVEL_Y[Data.WHEELHOUSE]
	check(wall_top > -INF and wall_top - floor_y <= 1.05, "level 1: no bridge wall rises more than 1.05 m above the bridge floor (top %.2f above floor)" % (wall_top - floor_y))
	check(_layer_visible(m, "main", true), "level 1: the deck still shows")
	_free(m)


func test_cutaway_has_no_starboard_hull_or_bulwark() -> void:
	var m := _model()
	m.set_view_level(Data.MAIN)
	m.set_cutaway(true)
	var starboard := 0
	for layer in STARBOARD:
		for n in m.layer_nodes(layer):
			starboard += 1
			check(not n.visible, "%s is hidden in the cutaway" % layer)
	check(starboard > 20, "the starboard layers hold the hull side, bulwark and wheelhouse wall (%d nodes)" % starboard)
	check(_layer_visible(m, "cut", true), "the red cut edge shows in the cutaway")
	check(_layer_visible(m, "backing", true), "the inner port backing shows in the cutaway")
	# Every visible hull or bulwark mesh: no vertex on the starboard side between keel and rail.
	var checked := 0
	var bad := 0
	for n in _all(m):
		if not (n is MeshInstance3D) or not n.visible:
			continue
		var layer: String = str(n.get_meta("layer", ""))
		if not (layer.begins_with("hull") or layer.begins_with("side") or layer.begins_with("bulwark")):
			continue
		checked += 1
		var mi: MeshInstance3D = n
		for v in mi.mesh.get_faces():
			var p: Vector3 = mi.transform * v
			if p.z > 0.3 and p.y >= KEEL and p.y <= RAIL:
				bad += 1
	check(checked > 0, "some hull and bulwark meshes stay visible in the cutaway (%d)" % checked)
	check(bad == 0, "no visible hull or bulwark vertex on the starboard side (%d found)" % bad)
	# The rest of the ship stays: the deck, the bridge interior, the lower deck and its machinery.
	check(_layer_visible(m, "main", true), "the deck stays in the cutaway")
	check(_layer_visible(m, "wh", true), "the bridge interior stays in the cutaway")
	check(_layer_visible(m, "below", true), "the lower deck stays in the cutaway")
	check(_layer_visible(m, "lower", true), "the lower deck light stays in the cutaway")
	_free(m)


func test_cutaway_off_restores_the_earlier_visibility() -> void:
	var m := _model()
	for lvl in [Data.BELOW, Data.MAIN, Data.WHEELHOUSE]:
		m.set_view_level(lvl)
		var before := _visibility(m)
		m.set_cutaway(true)
		m.set_cutaway(false)
		check(_visibility(m) == before, "level %d: visibility is the same once the cutaway is off" % lvl)
	m.set_view_level(Data.MAIN)
	var plain := _visibility(m)
	m.set_cutaway(true)
	m.set_view_level(Data.BELOW)
	m.set_cutaway(false)
	m.set_view_level(Data.MAIN)
	check(_visibility(m) == plain, "a cutaway with another level in between leaves the level view unchanged")
	_free(m)


func test_show_all_levels_shows_a_sailor_below() -> void:
	var g = load("res://sim/game.gd").new()
	var s = g.sailors[0]
	s.mode = Data.ABOARD
	s.level = Data.BELOW
	s.ladder = null
	s.pos = g.ship.crew_quarters.get_center()
	var cv := CrewView.new()
	Engine.get_main_loop().root.add_child(cv)
	cv.setup(g)
	cv.view_level = Data.MAIN
	cv.show_all_levels = false
	cv.sync(0.0, Transform3D.IDENTITY, null)
	var m = cv.model_of(s)
	check(m != null, "the sailor has a model")
	check(m != null and not m.visible, "a sailor below is hidden while the view level is 0")
	cv.show_all_levels = true
	cv.sync(0.0, Transform3D.IDENTITY, null)
	check(m != null and m.visible, "show_all_levels shows the sailor below while the view level is 0")
	_free(cv)


## Nothing furnished stands in a walkable cell: each piece that stands on the floor (base below 0.9 m) has
## every sample point of its footprint outside the lower-deck walkable space (ship.maps[BELOW]).
## The galley pieces (names starting "galley") are on the main deck and are checked in the next test.
func test_furniture_stands_out_of_walkable_cells() -> void:
	var g = load("res://sim/game.gd").new()
	var m := _model()
	var nav = g.ship.maps[Data.BELOW]
	var floor_pieces := 0
	var walkable := 0
	for f in m.furniture:
		if float(f["base"]) >= 0.9 or str(f["name"]).begins_with("galley"):
			continue
		floor_pieces += 1
		var r: Rect2 = f["rect"]
		var bad := 0
		for i in 4:
			for j in 4:
				var p := r.position + Vector2(r.size.x * (0.1 + 0.8 * float(i) / 3.0), r.size.y * (0.1 + 0.8 * float(j) / 3.0))
				if nav.point_safe(p / Data.U):
					bad += 1
		if bad > 0:
			walkable += 1
			check(false, "%s (base %.2f) has %d walkable sample point(s)" % [f["name"], float(f["base"]), bad])
	check(floor_pieces >= 10, "the lower deck has floor-standing pieces to check (%d)" % floor_pieces)
	check(walkable == 0, "no furnished floor piece stands in a walkable cell (%d of %d)" % [walkable, floor_pieces])
	_free(m)


## The galley pieces (names starting "galley") on the main deck: each floor piece has every sample point of its
## footprint outside the main-deck walkable space (ship.maps[MAIN]).
func test_galley_furniture_out_of_walkable_cells() -> void:
	var g = load("res://sim/game.gd").new()
	var m := _model()
	var nav = g.ship.maps[Data.MAIN]
	var galley_pieces := 0
	var walkable := 0
	for f in m.furniture:
		if not str(f["name"]).begins_with("galley") or float(f["base"]) >= 0.9:
			continue
		galley_pieces += 1
		var r: Rect2 = f["rect"]
		var bad := 0
		for i in 4:
			for j in 4:
				var p := r.position + Vector2(r.size.x * (0.1 + 0.8 * float(i) / 3.0), r.size.y * (0.1 + 0.8 * float(j) / 3.0))
				if nav.point_safe(p / Data.U):
					bad += 1
		if bad > 0:
			walkable += 1
			check(false, "%s (base %.2f) has %d walkable sample point(s)" % [f["name"], float(f["base"]), bad])
	check(galley_pieces >= 3, "the galley has floor pieces to check (%d)" % galley_pieces)
	check(walkable == 0, "no galley floor piece stands in a walkable cell (%d of %d)" % [walkable, galley_pieces])
	_free(m)
