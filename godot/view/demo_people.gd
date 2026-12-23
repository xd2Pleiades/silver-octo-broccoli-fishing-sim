extends Node3D
## Demo for the people, fish and props models. Renders one view to a PNG, then quits.
## Usage: godot/shot.sh res://view/demo_people.tscn /path/people_VIEW.png VIEW
## VIEW is one of: crew, poses, fish, props.

var _animated: Array = []     # [SailorModel, pose, speed]
var _flyers: Array = []       # gulls
var _time := 0.0


func _ready() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://people.png"
	var view: String = args[1] if args.size() > 1 else "crew"
	_environment()
	match view:
		"poses":
			_poses()
		"fish":
			_fish()
		"fishclose":
			_fish_close()
		"props":
			_props()
		_:
			_crew()
	# Let the blends settle and the gulls flap.
	for i in 40:
		await get_tree().process_frame
		_step(1.0 / 30.0)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out)
	print("saved ", out, " err=", err)
	get_tree().quit()


func _step(dt: float) -> void:
	_time += dt
	for a in _animated:
		a[0].animate(dt, a[1], a[2], 0.0)
	for g in _flyers:
		Props.flap(g, _time)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.54, 0.58)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80.0, 80.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.34, 0.4, 0.46)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)


func _camera(pos: Vector3, target: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	add_child(cam)
	cam.current = true
	cam.look_at_from_position(pos, target, Vector3.UP)


func _sailor(role: int, pos: Vector3, pose: String, speed: float, jacket: Color, hair: Color, skin: Color) -> SailorModel:
	var s := SailorModel.new()
	s.setup(role, jacket, hair, skin)
	s.position = pos
	add_child(s)
	_animated.append([s, pose, speed])
	return s


func _crew() -> void:
	var skin := Color8(201, 143, 98)
	var cap_jacket := Color8(31, 47, 69)
	var yf := FishModel.make("yellowfin")
	var rows := [
		[Data.CAPTAIN, cap_jacket, Color8(42, 42, 42), "idle", 0.0],
		[Data.VETERAN, Color8(76, 90, 60), Color8(154, 154, 154), "walk", 1.2],
		[Data.DECKHAND, Color8(47, 74, 107), Color8(27, 27, 27), "haul", 0.0],
		[Data.DECKHAND, Color8(122, 63, 53), Color8(42, 31, 24), "cut", 0.0],
		[Data.DECKHAND, Color8(201, 162, 39), Color8(27, 27, 27), "carry", 0.0],
		[Data.DECKHAND, Color8(61, 92, 74), Color8(42, 31, 24), "gaff", 0.0],
	]
	for i in rows.size():
		var r: Array = rows[i]
		var s := _sailor(r[0], Vector3(0.0, 0.0, -3.75 + 1.5 * i), r[3], r[4], r[1], r[2], skin)
		if r[3] == "carry":
			s.set_carry(yf)
			yf.position = Vector3.ZERO
	_camera(Vector3(6.0, 2.3, 4.6), Vector3(0.0, 0.95, 0.0), 46.0)


func _poses() -> void:
	var skin := Color8(217, 165, 119)
	var rows := [
		[Data.DECKHAND, Color8(47, 74, 107), Color8(27, 27, 27), "set", 0.0, Vector3(0.0, 0.0, -3.75)],
		[Data.DECKHAND, Color8(61, 92, 74), Color8(42, 31, 24), "clean", 0.0, Vector3(0.0, 0.0, -2.25)],
		[Data.CAPTAIN, Color8(31, 47, 69), Color8(42, 42, 42), "helm", 0.0, Vector3(0.0, 0.0, -0.75)],
		[Data.VETERAN, Color8(107, 79, 47), Color8(154, 154, 154), "sleep", 0.0, Vector3(0.9, 0.0, 0.75)],
		[Data.DECKHAND, Color8(122, 63, 53), Color8(27, 27, 27), "swim", 0.0, Vector3(0.0, 0.0, 2.25)],
		[Data.DECKHAND, Color8(201, 162, 39), Color8(42, 31, 24), "brace", 0.0, Vector3(0.0, 0.0, 3.75)],
	]
	for r in rows:
		var s := _sailor(r[0], r[5], r[3], r[4], r[1], r[2], skin)
		if r[3] == "swim":
			s.set_selected(true)
	# Water under the swimmer: a flat blue sheet at y 0.
	var water := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(3.0, 1.6)
	water.mesh = wm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.2, 0.45, 0.6, 0.6)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.material_override = wmat
	water.position = Vector3(0.0, 0.0, 2.25)
	add_child(water)
	_camera(Vector3(6.0, 2.3, 4.6), Vector3(0.0, 0.7, 0.0), 46.0)


func _fish() -> void:
	# Two rows, seen from the side (+z) and a little above. The back row is further from the camera.
	var rows := [[["albacore", 0.9], ["yellowfin", 0.9], ["bigeye", 0.9]], [["swordfish", -1.2], ["blue shark", -1.2]]]
	for row in rows:
		var total := 0.5 * float(row.size() - 1)
		for e in row:
			total += float(Data.FISH_SIZE[e[0]]) * 1.5
		var x := -total * 0.5
		for e in row:
			var lm: float = float(Data.FISH_SIZE[e[0]]) * 1.5
			var f := FishModel.make(e[0])
			f.position = Vector3(x + lm * 0.5, 0.12, e[1])
			add_child(f)
			x += lm + 0.5
	_camera(Vector3(0.0, 2.6, 8.0), Vector3(0.0, 0.3, -0.5), 40.0)


func _fish_close() -> void:
	# Close-up of the two species that were hardest to read: the shark and a yellowfin.
	var a := FishModel.make("blue shark")
	a.position = Vector3(-1.1, 0.12, 0.0)
	add_child(a)
	var b := FishModel.make("yellowfin")
	b.position = Vector3(1.1, 0.12, 0.0)
	add_child(b)
	_camera(Vector3(0.0, 1.6, 5.0), Vector3(0.0, 0.2, 0.0), 40.0)


func _props() -> void:
	var items := [Props.float_buoy(), Props.glass_float(), Props.hook(), Props.gull(),
		Props.lifeline_ring(), Props.bucket(), Props.gaff_pole()]
	var xs := [-3.3, -2.2, -1.2, -0.1, 1.1, 2.4, 3.7]
	for i in items.size():
		var p: Node3D = items[i]
		p.position = Vector3(xs[i], 0.0, 0.0)
		add_child(p)
		if p.name == "Gull":
			p.position = Vector3(xs[i], 1.0, 0.0)
			p.rotation = Vector3(0.0, -0.9, 0.0)
			_flyers.append(p)
	_camera(Vector3(0.0, 1.5, 7.0), Vector3(0.0, 0.75, 0.0), 42.0)

