extends Node3D
## Demo for HarbourView. Args after "--": output png path, then view: sea, quay, far or night.
## Saves the frame to the path and quits.

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "/tmp/harbour.png"
	var view: String = args[1] if args.size() > 1 else "sea"

	var sky_mat := ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	sun.look_at_from_position(Vector3(40.0, 80.0, 120.0), Vector3.ZERO, Vector3.UP)

	var h := HarbourView.new()
	add_child(h)
	h.build()

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.2
	cam.far = 9000.0
	add_child(cam)

	if view == "quay":
		var ship := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(33.0, 2.0, 8.4)
		ship.mesh = bm
		var ship_mat := StandardMaterial3D.new()
		ship_mat.albedo_color = Color(0.85, 0.85, 0.82)
		ship.material_override = ship_mat
		ship.position = Vector3(14.0, 0.5, -10.0)
		add_child(ship)
		cam.position = Vector3(14.0, 6.0, 10.0)
		cam.look_at(Vector3(14.0, 1.0, -22.0), Vector3.UP)
	elif view == "far":
		cam.position = Vector3(0.0, 25.0, 327.0)
		cam.look_at(Vector3(0.0, 30.0, -200.0), Vector3.UP)
	else:
		cam.position = Vector3(-20.0, 8.0, 37.0)
		cam.look_at(Vector3(-20.0, 4.0, -45.0), Vector3.UP)

	if view == "night":
		h.set_night(1.0)
		sun.light_energy = 0.05
		sky_mat.sky_top_color = Color(0.01, 0.02, 0.06)
		sky_mat.sky_horizon_color = Color(0.05, 0.07, 0.12)
		sky_mat.ground_bottom_color = Color(0.0, 0.0, 0.02)
		sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
		env.ambient_light_energy = 0.15
	else:
		h.set_night(0.0)

	cam.make_current()
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(out_path)
	print("saved ", out_path)
	get_tree().quit()
