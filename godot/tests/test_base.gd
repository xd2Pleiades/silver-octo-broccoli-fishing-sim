extends RefCounted
## Base for tests. Files are tests/test_*.gd; methods start with "test_".
var fails := 0
var checks := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("    FAIL: ", msg)

func near(a: float, b: float, eps: float, msg: String) -> void:
	check(absf(a - b) <= eps, "%s: got %s, want %s" % [msg, a, b])

static func golden() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden.json"))
