extends "res://tests/test_base.gd"

func test_helpers() -> void:
	near(Data.smooth(0, 10, 5), 0.5, 1e-6, "smooth")
	near(Data.shortest_angle(0.1, TAU - 0.1), 0.2, 1e-5, "angle wrap")
	check(Data.grade_of(0.9)[0] == "Sashimi" and Data.grade_of(0.0)[0] == "Scrap", "grades")
	check(golden().has("ship"), "golden data loads")
