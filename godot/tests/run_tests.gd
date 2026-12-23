extends SceneTree

func _initialize() -> void:
	await process_frame          # the scene tree is live from here, so nodes get _ready
	var filters := OS.get_cmdline_user_args()
	var fails := 0
	var checks := 0
	var files := Array(DirAccess.get_files_at("res://tests")).filter(
		func(f): return f.begins_with("test_") and f.ends_with(".gd") and f != "test_base.gd")
	for f in files:
		if filters.size() > 0 and not f.contains(filters[0]):
			continue
		var scr = load("res://tests/" + f)
		if scr == null or not scr.can_instantiate():
			print("FAIL: cannot load ", f)
			fails += 1
			continue
		for m in scr.get_script_method_list():
			if not m.name.begins_with("test_"):
				continue
			var t = scr.new()
			seed(1962)
			t.call(m.name)
			print(("ok   " if t.fails == 0 and t.checks > 0 else "FAIL "), f, " ", m.name, " (", t.checks, " checks)")
			fails += t.fails + (1 if t.checks == 0 else 0)
			checks += t.checks
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 or checks == 0 else 0)
