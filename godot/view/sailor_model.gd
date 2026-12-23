class_name SailorModel
extends Node3D
## One crew member, built from primitive meshes. Feet at y 0, facing +x, about 1.75 m tall.
## Joints are nested Node3Ds; animate() blends them towards the target angles of a pose.
## Positive "bend" leans the torso forward (+x), positive arm swing swings the arm forward,
## positive elbow and hip flex moves the limb forward, positive knee flex bends the shin back.

const BLEND_T := 0.06     # blend time constant; about 0.2 s to settle
const JOINTS := ["bend", "twist", "nod", "sh0", "sh1", "spl0", "spl1", "el0", "el1",
		"hip0", "hip1", "kn0", "kn1", "lie", "lie_y"]

var role := 0
var _built := false
var _body: Node3D
var _torso: Node3D
var _head: Node3D
var _sh: Array = []      # shoulder pivots: index 0 starboard (z+), 1 port (z-)
var _el: Array = []      # elbow pivots
var _hand: Array = []    # wrist pivots
var _hip: Array = []     # hip pivots
var _kn: Array = []      # knee pivots
var _cur := {}           # blended joint values
var _time := 0.0
var _phase := 0.0        # walk cycle, radians
var _lean := 0.0
var _carry: Node3D = null
var _harness: Node3D
var _ring: Node3D


func setup(p_role: int, jacket: Color, hair: Color, skin: Color) -> void:
	var keep: Node3D = null
	if _carry != null and _carry.get_parent() == self:
		keep = _carry
	for c in get_children():
		if c != keep:
			c.queue_free()
	role = p_role
	_built = false
	_sh = []
	_el = []
	_hand = []
	_hip = []
	_kn = []
	_cur = {}
	for k in JOINTS:
		_cur[k] = 0.0

	var m_jacket := _mat(jacket, 0.85)
	var m_skin := _mat(skin, 0.55)
	var m_hair := _mat(hair, 0.8)
	var m_rubber := _mat(Color(0.05, 0.05, 0.055), 0.4)
	var trouser_col := Color(0.2, 0.24, 0.32)       # captain: navy
	if role == Data.DECKHAND:
		trouser_col = Color(0.28, 0.3, 0.2)         # olive work trousers
	elif role == Data.VETERAN:
		trouser_col = Color(0.42, 0.36, 0.26)       # khaki
	var m_trouser := _mat(trouser_col, 0.7)
	var m_white := _mat(Color(0.93, 0.92, 0.88), 0.8)
	var m_eye := _mat(Color(0.02, 0.02, 0.02), 0.3)
	var m_cap := _mat(Color(0.08, 0.1, 0.16), 0.7)
	var m_band := _mat(Color(0.9, 0.2, 0.15), 0.6)
	var m_harness := _mat(Color(1.0, 0.55, 0.1), 0.6)

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	var pelvis := Node3D.new()
	pelvis.name = "Pelvis"
	pelvis.position = Vector3(0.0, 0.95, 0.0)
	_body.add_child(pelvis)
	_ball(pelvis, 0.15, Vector3(0.0, -0.02, 0.0), m_trouser, Vector3(1.0, 0.7, 1.1))

	# Torso: a pivot at the hips, so the bend turns the whole upper body.
	_torso = Node3D.new()
	_torso.name = "Torso"
	pelvis.add_child(_torso)
	_capsule(_torso, 0.14, 0.62, Vector3(0.0, 0.27, 0.0), m_jacket, Vector3.ZERO, Vector3(0.9, 1.0, 1.25))
	_cyl(_torso, 0.05, 0.05, 0.12, Vector3(0.0, 0.5, 0.0), m_skin)
	_ball(_torso, 0.08, Vector3(0.0, 0.44, 0.19), m_jacket)
	_ball(_torso, 0.08, Vector3(0.0, 0.44, -0.19), m_jacket)
	if role == Data.DECKHAND:
		_apron(_torso)

	# Harness straps, hidden until set_harness(true).
	_harness = Node3D.new()
	_harness.name = "Harness"
	_harness.visible = false
	_torso.add_child(_harness)
	_box(_harness, Vector3(0.025, 0.62, 0.012), Vector3(0.14, 0.3, 0.07), m_harness, Vector3(0.0, 0.0, 0.45))
	_box(_harness, Vector3(0.025, 0.62, 0.012), Vector3(0.14, 0.3, -0.07), m_harness, Vector3(0.0, 0.0, -0.45))

	# Head: pivot at the top of the neck. The skull centre sits 0.12 above the pivot.
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 0.52, 0.0)
	_torso.add_child(_head)
	var hc := Vector3(0.0, 0.12, 0.0)
	_ball(_head, 0.115, hc, m_skin)
	_ball(_head, 0.02, hc + Vector3(0.115, -0.01, 0.0), m_skin)
	_ball(_head, 0.012, hc + Vector3(0.105, 0.02, 0.043), m_eye)
	_ball(_head, 0.012, hc + Vector3(0.105, 0.02, -0.043), m_eye)
	if role == Data.CAPTAIN:
		_ball(_head, 0.12, hc + Vector3(0.0, 0.075, 0.0), m_cap, Vector3(1.0, 0.55, 1.0))
		_box(_head, Vector3(0.14, 0.012, 0.17), hc + Vector3(0.1, 0.05, 0.0), m_cap, Vector3(0.0, 0.0, -0.12))
	else:
		_ball(_head, 0.118, hc + Vector3(-0.02, 0.025, 0.0), m_hair, Vector3(1.0, 0.92, 1.0))
	if role == Data.DECKHAND:
		# Hachimaki: a white towel band round the forehead, knot and tails at the back.
		_cyl(_head, 0.12, 0.12, 0.035, hc + Vector3(0.0, 0.045, 0.0), m_white)
		_box(_head, Vector3(0.03, 0.09, 0.09), hc + Vector3(-0.12, -0.01, 0.03), m_white)

	# Arms: shoulder, elbow and wrist pivots, nested.
	for s in 2:
		var sg := 1.0 if s == 0 else -1.0
		var sh := Node3D.new()
		sh.name = "Shoulder%d" % s
		sh.position = Vector3(0.0, 0.44, 0.19 * sg)
		_torso.add_child(sh)
		_ball(sh, 0.06, Vector3.ZERO, m_jacket)
		_capsule(sh, 0.06, 0.27, Vector3(0.0, -0.135, 0.0), m_jacket)
		var el := Node3D.new()
		el.name = "Elbow%d" % s
		el.position = Vector3(0.0, -0.27, 0.0)
		sh.add_child(el)
		_ball(el, 0.056, Vector3.ZERO, m_jacket)
		_capsule(el, 0.053, 0.26, Vector3(0.0, -0.13, 0.0), m_jacket)
		var hand := Node3D.new()
		hand.name = "Wrist%d" % s
		hand.position = Vector3(0.0, -0.26, 0.0)
		el.add_child(hand)
		_ball(hand, 0.05, Vector3(0.0, -0.03, 0.0), m_skin, Vector3(0.9, 1.1, 0.7))
		_sh.append(sh)
		_el.append(el)
		_hand.append(hand)

	# Legs: hip pivots on the pelvis, knees, then boots.
	for s in 2:
		var sg := 1.0 if s == 0 else -1.0
		var hip := Node3D.new()
		hip.name = "Hip%d" % s
		hip.position = Vector3(0.0, -0.05, 0.1 * sg)
		pelvis.add_child(hip)
		# Oilskin trousers on deckhands are wider; joints get balls the size of the limbs so nothing pinches.
		var thigh_r := 0.1 if role == Data.DECKHAND else 0.09
		var shin_r := 0.085 if role == Data.DECKHAND else 0.078
		_ball(hip, thigh_r, Vector3.ZERO, m_trouser)
		_capsule(hip, thigh_r, 0.44, Vector3(0.0, -0.22, 0.0), m_trouser)
		var kn := Node3D.new()
		kn.name = "Knee%d" % s
		kn.position = Vector3(0.0, -0.44, 0.0)
		hip.add_child(kn)
		_ball(kn, shin_r, Vector3.ZERO, m_trouser)
		_capsule(kn, shin_r, 0.42, Vector3(0.0, -0.21, 0.0), m_trouser)
		_cyl(kn, 0.095, 0.095, 0.2, Vector3(0.0, -0.32, 0.0), m_rubber)
		_ball(kn, 0.09, Vector3(0.0, -0.42, 0.0), m_rubber)
		_capsule(kn, 0.07, 0.26, Vector3(0.05, -0.4, 0.0), m_rubber, Vector3(0.0, 0.0, PI / 2.0))
		_hip.append(hip)
		_kn.append(kn)

	# Selection ring at the feet, shown by set_selected().
	_ring = Node3D.new()
	_ring.name = "SelectRing"
	_ring.visible = false
	add_child(_ring)
	var tor := TorusMesh.new()
	tor.inner_radius = 0.36
	tor.outer_radius = 0.42
	var m_ring := StandardMaterial3D.new()
	m_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_ring.albedo_color = Color(1.0, 0.85, 0.3)
	_part(_ring, tor, Vector3(0.0, 0.01, 0.0), m_ring)

	_built = true
	_apply()


func animate(delta: float, pose: String, speed: float, lean: float) -> void:
	if not _built or delta <= 0.0:
		return
	_time += delta
	if pose == "walk":
		_phase = fposmod(_phase + TAU * speed * delta / 1.5, TAU)   # one cycle per 1.5 m
	var tgt := _targets(pose, speed)
	var k := 1.0 - exp(-delta / BLEND_T)
	for key in JOINTS:
		_cur[key] = lerpf(_cur[key], tgt[key], k)
	_lean = lerpf(_lean, lean, k)
	_apply()
	if _carry != null and _carry.get_parent() == self and is_inside_tree():
		var mid: Vector3 = (_hand[0].global_position + _hand[1].global_position) * 0.5
		_carry.position = to_local(mid) + Vector3(0.08, 0.06, 0.0)
		_carry.rotation = Vector3(0.0, PI * 0.5, 0.0)     # across both forearms


## The middle of the two hands, in world metres: where a carried fish and a lifeline sit.
func hand_point() -> Vector3:
	return (_hand[0].global_position + _hand[1].global_position) * 0.5


func set_carry(node) -> void:
	if _carry != null and _carry.get_parent() == self:
		remove_child(_carry)
	_carry = node
	if node != null:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		add_child(node)


func set_harness(on: bool) -> void:
	if _harness != null:
		_harness.visible = on


func set_selected(on: bool) -> void:
	if _ring != null:
		_ring.visible = on


# ------------------------------------------------------------------ poses

func _targets(pose: String, speed: float) -> Dictionary:
	var t := _time
	var d := {"bend": 0.03, "twist": 0.0, "nod": 0.05, "sh0": 0.0, "sh1": 0.0, "spl0": 0.1, "spl1": 0.1,
			"el0": 0.15, "el1": 0.15, "hip0": 0.0, "hip1": 0.0, "kn0": 0.03, "kn1": 0.03, "lie": 0.0, "lie_y": 0.0}
	match pose:
		"walk":
			var a := clampf(speed / 1.4, 0.0, 1.0)
			var p0 := _phase
			var p1 := _phase + PI
			d["hip0"] = sin(p0) * 0.45 * a
			d["hip1"] = sin(p1) * 0.45 * a
			d["kn0"] = 0.04 + 0.5 * a * maxf(0.0, cos(p0))
			d["kn1"] = 0.04 + 0.5 * a * maxf(0.0, cos(p1))
			d["sh0"] = sin(p1) * 0.4 * a      # each arm swings against the leg on its side
			d["sh1"] = sin(p0) * 0.4 * a
			d["el0"] = 0.2 + 0.25 * a
			d["el1"] = 0.2 + 0.25 * a
			d["bend"] = 0.04 + 0.03 * a
		"haul":
			var r := sin(t * 2.4)
			d["bend"] = 0.5
			d["sh0"] = 0.9 + 0.5 * r
			d["sh1"] = 0.9 - 0.5 * r
			d["el0"] = 1.1 - 0.4 * r
			d["el1"] = 1.1 + 0.4 * r
			d["hip0"] = 0.15
			d["hip1"] = 0.15
			d["kn0"] = 0.2
			d["kn1"] = 0.2
		"set":
			d["bend"] = 0.35
			d["sh1"] = -0.3 + 1.0 * sin(t * 1.6)     # the hook arm throws back over the stern (-x)
			d["el1"] = 0.3
			d["sh0"] = 0.3
			d["el0"] = 1.2
			d["kn0"] = 0.15
			d["kn1"] = 0.15
		"gaff":
			d["bend"] = 0.75
			d["sh0"] = 1.0 + 0.35 * sin(t * 1.8)
			d["sh1"] = 1.0 + 0.35 * sin(t * 1.8 + 0.4)
			d["el0"] = 0.9 + 0.3 * sin(t * 1.8 + 1.0)
			d["el1"] = 0.9 + 0.3 * sin(t * 1.8 + 1.4)
			d["kn0"] = 0.25
			d["kn1"] = 0.25
		"cut":
			d["bend"] = 0.95
			d["nod"] = 0.3
			d["sh0"] = 1.25 + 0.04 * sin(t * 3.0)
			d["sh1"] = 1.1
			d["el0"] = 1.05 + 0.2 * sin(t * 7.0)    # the knife hand
			d["el1"] = 1.3
			d["kn0"] = 0.2
			d["kn1"] = 0.2
		"carry":
			d["bend"] = 0.12
			d["sh0"] = 1.05
			d["sh1"] = 1.05
			d["spl0"] = 0.1
			d["spl1"] = 0.1
			d["el0"] = 1.25
			d["el1"] = 1.25
			d["kn0"] = 0.05
			d["kn1"] = 0.05
		"clean":
			d["bend"] = 0.85
			d["nod"] = 0.3
			d["sh0"] = 1.0 + 0.3 * sin(t * 4.0)     # scrubbing
			d["el0"] = 1.45 + 0.35 * sin(t * 4.0)
			d["sh1"] = 0.8
			d["el1"] = 1.2
			d["hip0"] = 0.3
			d["hip1"] = -0.1
			d["kn0"] = 0.3
			d["kn1"] = 0.1
		"helm":
			d["bend"] = 0.08
			d["nod"] = -0.1
			d["sh0"] = 1.05
			d["sh1"] = 1.05
			d["spl0"] = 0.35
			d["spl1"] = 0.35
			d["el0"] = 0.7
			d["el1"] = 0.7
		"engine":
			d["bend"] = 0.55
			d["nod"] = 0.3
			d["sh0"] = 0.95 + 0.25 * sin(t * 5.0)   # turning a wrench
			d["el0"] = 1.2 + 0.3 * sin(t * 5.0)
			d["sh1"] = 0.5
			d["el1"] = 1.0
			d["hip0"] = 0.2
			d["hip1"] = -0.2
			d["kn0"] = 0.3
			d["kn1"] = 0.3
		"bucket":
			d["bend"] = 0.45 + 0.2 * sin(t * 1.5)
			d["sh0"] = 0.4 + 0.7 * sin(t * 1.5)
			d["sh1"] = 0.4 + 0.7 * sin(t * 1.5)
			d["el0"] = 0.5
			d["el1"] = 0.5
			d["kn0"] = 0.2
			d["kn1"] = 0.2
		"sleep":
			d["lie"] = PI / 2.0      # on his back, head towards -x
			d["lie_y"] = 0.1
			d["sh0"] = 0.0           # arms lie along his sides
			d["sh1"] = 0.0
			d["spl0"] = 0.12
			d["spl1"] = 0.12
			d["el0"] = 0.1
			d["el1"] = 0.1
		"swim":
			d["lie"] = -PI / 2.0 + 0.12   # face down, head towards +x
			d["lie_y"] = -0.22       # mostly under the water sheet at y 0
			d["sh0"] = 2.7 + 0.9 * sin(t * 4.0)
			d["sh1"] = 2.7 + 0.9 * sin(t * 4.0 + PI)
			d["el0"] = 0.5 + 0.4 * sin(t * 4.0)
			d["el1"] = 0.5 + 0.4 * sin(t * 4.0 + PI)
			d["hip0"] = 0.12 * sin(t * 5.0)
			d["hip1"] = -0.12 * sin(t * 5.0)
			d["kn0"] = 0.25 + 0.2 * sin(t * 5.0)
			d["kn1"] = 0.25 - 0.2 * sin(t * 5.0)
		"climb":
			var c := sin(t * 3.0)
			d["bend"] = 0.25
			d["sh0"] = 2.2 + 0.4 * c
			d["sh1"] = 2.2 - 0.4 * c
			d["el0"] = 1.6 + 0.3 * c
			d["el1"] = 1.6 - 0.3 * c
			d["hip0"] = 0.1 + 0.3 * c
			d["hip1"] = 0.1 - 0.3 * c
			d["kn0"] = 0.4 + 0.5 * maxf(0.0, c)
			d["kn1"] = 0.4 + 0.5 * maxf(0.0, -c)
		"brace":
			d["bend"] = 0.25
			d["sh0"] = 1.15
			d["sh1"] = 1.15
			d["el0"] = 1.3
			d["el1"] = 1.3
			d["hip0"] = 0.3
			d["hip1"] = 0.3
			d["kn0"] = 0.6
			d["kn1"] = 0.6
		"throw":
			var cyc := fposmod(t, 1.6) / 1.6
			var sm := smoothstep(0.0, 1.0, cyc)
			d["bend"] = 0.2 + 0.1 * cyc
			d["twist"] = -0.35 + 0.7 * sm
			d["sh1"] = -0.6 + 2.4 * sm
			d["el1"] = 0.9 - 0.6 * sm
	return d


func _apply() -> void:
	_body.rotation = Vector3(_lean, 0.0, _cur["lie"])
	_body.position.y = _cur["lie_y"]
	_torso.rotation = Vector3(0.0, _cur["twist"], -_cur["bend"])
	_head.rotation = Vector3(0.0, 0.0, -_cur["nod"])
	for s in 2:
		var sg := 1.0 if s == 0 else -1.0
		_sh[s].rotation = Vector3(-sg * _cur["spl%d" % s], 0.0, _cur["sh%d" % s])
		_el[s].rotation = Vector3(0.0, 0.0, _cur["el%d" % s])
		_hip[s].rotation = Vector3(0.0, 0.0, _cur["hip%d" % s])
		_kn[s].rotation = Vector3(0.0, 0.0, -_cur["kn%d" % s])


# ------------------------------------------------------------------ mesh helpers

## Oilskin apron: a sheet curved round the front of the torso and down over the tops of the thighs.
func _apron(parent: Node3D) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.74, 0.58, 0.2)
	m.roughness = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 12
	var rows := [[-0.2, 0.05], [-0.06, 0.02], [0.2, 0.03], [0.44, 0.02]]   # [height, outward offset]
	var pts: Array = []
	for r in rows:
		var row: Array = []
		for i in seg + 1:
			var a := lerpf(-1.1, 1.1, float(i) / float(seg))
			row.append(Vector3((0.126 + r[1]) * cos(a), r[0], (0.175 + r[1]) * sin(a)))
		pts.append(row)
	for r in rows.size() - 1:
		for i in seg:
			for p in [pts[r][i], pts[r][i + 1], pts[r + 1][i + 1], pts[r][i], pts[r + 1][i + 1], pts[r + 1][i]]:
				st.set_normal(Vector3(p.x / 0.13, 0.0, p.z / 0.18).normalized())
				st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _capsule(parent: Node3D, r: float, total: float, pos: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = total          # Godot 4: total length including both caps
	m.radial_segments = 20
	m.rings = 6
	return _part(parent, m, pos, mat, rot, scl)


func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	m.radial_segments = 20
	m.rings = 10
	return _part(parent, m, pos, mat, Vector3.ZERO, scl)


func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = 20
	return _part(parent, m, pos, mat)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _part(parent, m, pos, mat, rot)
