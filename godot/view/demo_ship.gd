extends Node3D
## Demo for ShipModel. Args after "--": output png path, then view name:
## quarter, bow, top, below, bridge, night, hatches.
## Prints MESH_COUNT (number of MeshInstance3D nodes in the model) before saving.

var _model: ShipModel = null


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "/tmp/ship.png"
	var view := args[1] if args.size() > 1 else "quarter"
	var night := view == "night"

	var we := WorldEnvironment.new()
	var env := Environment.new()
	if night:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#05080f")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#1a2233")
		env.ambient_light_energy = 0.6
	else:
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.8
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	sun.light_color = Color("#ffe2b8")
	sun.light_energy = 0.0 if night else 1.1
	add_child(sun)

	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400.0, 400.0)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#0b1f33") if night else Color("#16395a")
	wm.roughness = 0.3
	wm.metallic = 0.1
	water.material_override = wm
	water.position = Vector3(0.0, Data.WATERLINE_Y, 0.0)
	water.visible = view != "below"
	add_child(water)

	_model = ShipModel.new()
	add_child(_model)
	_model.build()
	print("MESH_COUNT ", _count_meshes(_model))

	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	var pos := Vector3(-17.0, 8.0, 23.0)
	var target := Vector3(-2.0, 1.5, 0.0)
	var up := Vector3.UP
	match view:
		"bow":
			pos = Vector3(22.0, 2.5, -18.0)
			target = Vector3(4.0, 1.0, 0.0)
		"top":
			pos = Vector3(0.0, 40.0, 0.001)
			target = Vector3(0.0, 0.0, 0.0)
			up = Vector3(0.0, 0.0, -1.0)
		"below":
			_model.set_view_level(-1)
			pos = Vector3(-12.0, 30.0, 18.0)
			target = Vector3(-5.0, -2.0, 0.0)
		"bridge":
			_model.set_view_level(1)
			pos = Vector3(15.0, 8.0, -5.0)
			target = Vector3(5.6, 3.0, 0.0)
		"night":
			_model.set_lamps(1.0)
		"hatches":
			_model.set_hatch("engine", true)
			_model.set_hatch("hold_1", true)
			_model.set_hatch("hold_2", true)
			pos = Vector3(-6.0, 20.0, 14.0)
			target = Vector3(-4.0, 0.0, 0.0)
	cam.position = pos
	cam.look_at_from_position(pos, target, up)
	cam.current = true

	for i in 10:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out_path)
	print("SAVED ", out_path, " err=", err)
	get_tree().quit()


func _count_meshes(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c
