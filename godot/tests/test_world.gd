extends "res://tests/test_base.gd"
## World, WaveField and Weather against the Python reference in golden.json
## (set-up as in tools/make_godot_golden.py). Tolerances as stated in the port brief.


class StubShip extends RefCounted:
	var length: float = 1650.0
	var beam: float = 420.0
	var hull: PackedVector2Array = PackedVector2Array([
		Vector2(-825, -210), Vector2(825, -210), Vector2(825, 210), Vector2(-825, 210)])


class StubCrew extends RefCounted:
	var said: Array = []

	func say(text: String) -> void:
		said.append(text)


class StubGame extends RefCounted:
	var ship: StubShip
	var world: World
	var weather: Weather
	var crew: StubCrew = StubCrew.new()
	var logs: Array = []
	var mob_rescue_mode: String = "idle"
	var anchor_deployed: bool = false
	var line = null
	var helm_operator = null
	var no_hull_waves: bool = true
	var arrival_done: bool = false

	func record_log_entry(text: String) -> void:
		logs.append(text)

	func docked() -> bool:
		return false

	func _recall_shore_leave(_departure: bool = false) -> void:
		pass


func make_game() -> StubGame:
	var g := StubGame.new()
	g.ship = StubShip.new()
	g.world = World.new(g)
	g.weather = Weather.new(g)
	return g


func sail_run(keys_down: Array, secs: float, dest: Variant = null) -> Array:
	## Same set-up as sail() in make_godot_golden.py: 0.05 s steps, 20 per second.
	var g := make_game()
	var w: World = g.world
	w.ship_pos = Vector2(9000, 12000)
	w.auto_weather = false
	w.sea_state = 0.3
	g.weather.wind = 0.4
	g.weather.wind_dir = 1.0
	if dest != null:
		w.destination = dest
	var keys: Dictionary = {}
	for k in keys_down:
		keys[k] = true
	for _i in range(int(secs * 20.0)):
		w.update(0.05, keys, true, true, 1.0)
	return [w.ship_pos, w.heading, w.speed, w.throttle, w.prop_direction]


func test_waves() -> void:
	var rows: Array = golden()["waves"]
	check(rows.size() > 0, "waves golden present")
	var wf := WaveField.new(Data.WORLD_SCALE)
	wf.strength = 0.7
	wf.base_angle = 1.9
	wf.time = 33.0
	for e in rows:
		near(wf.height(Vector2(e[0], e[1])), e[2], 0.01, "wave height at (%s, %s)" % [e[0], e[1]])


func test_world() -> void:
	var gd: Dictionary = golden()["world"]
	var g := make_game()
	var w: World = g.world
	w.time = 1234.5
	near(w.hour(), gd["hour"], 0.001, "hour")
	near(float(w.day_number()), gd["day"], 0.001, "day")
	check(w.calendar_date_text() == String(gd["date"]),
		"date text: got %s, want %s" % [w.calendar_date_text(), gd["date"]])
	near(w.daylight(), gd["daylight"], 0.001, "daylight")
	for row in gd["column"]:
		var d: float = row[0]
		near(w.surface_temp(d), row[1], 0.001, "surface_temp at %s" % d)
		near(w.thermocline(d), row[2], 0.001, "thermocline at %s" % d)
		near(w.bottom_m(d), row[3], 0.001, "bottom_m at %s" % d)
		var depths: Array = [10.0, 90.0, 260.0]
		var temps: Array = row[4]
		for i in range(depths.size()):
			near(w.temp_at(depths[i], d), temps[i], 0.001, "temp_at %s m, %s" % [depths[i], d])
	for row in gd["current"]:
		var c: Vector2 = w.current(row[0])
		near(c.x, row[1][0], 0.001, "current x at %s m" % row[0])
		near(c.y, row[1][1], 0.001, "current y at %s m" % row[0])
	for row in gd["blocked"]:
		var p: Array = row[0]
		var want: bool = bool(row[2])
		check(w.blocked(Vector2(p[0], p[1]), float(row[1])) == want,
			"blocked at %s heading %s should be %s" % [p, row[1], want])
	var land_gold: Array = gd["land_w"]
	check(land_gold.size() == w.land_w.size(), "land_w count %d vs %d" % [w.land_w.size(), land_gold.size()])
	for i in range(mini(land_gold.size(), w.land_w.size())):
		near(w.land_w[i].x, land_gold[i][0], 0.01, "land_w[%d].x" % i)
		near(w.land_w[i].y, land_gold[i][1], 0.01, "land_w[%d].y" % i)
	near(w.berth.x, gd["berth"][0], 0.01, "berth x")
	near(w.berth.y, gd["berth"][1], 0.01, "berth y")
	near(w.ship_pos.x, gd["ship_start"][0], 0.01, "ship_start x")
	near(w.ship_pos.y, gd["ship_start"][1], 0.01, "ship_start y")


func test_calendar() -> void:
	## Day 1 is 1 April 1962; 31 December 1962 is day 275; 1 January 1963 is day 276.
	var g := make_game()
	var w: World = g.world
	var cases: Array = [[1, "01 APR 1962"], [30, "30 APR 1962"], [31, "01 MAY 1962"],
		[275, "31 DEC 1962"], [276, "01 JAN 1963"]]
	for c in cases:
		w.time = float(c[0] - 1) * Data.DAY_LEN
		check(w.day_number() == c[0], "day_number at day %d" % c[0])
		check(w.calendar_date_text() == c[1], "date text day %d: got %s, want %s" % [c[0], w.calendar_date_text(), c[1]])


func test_sail() -> void:
	var gd: Dictionary = golden()["sail"]
	var runs: Dictionary = {
		"ahead_20s": [["up"], 20.0, null],
		"ahead_right_20s": [["up", "right"], 20.0, null],
		"astern_25s": [["down"], 25.0, null],
		"autopilot_60s": [[], 60.0, Vector2(20000, 16000)],
		"drift_30s": [[], 30.0, null],
	}
	for run_name in runs:
		var r: Array = runs[run_name]
		var out: Array = sail_run(r[0], r[1], r[2])
		var want: Array = gd[run_name]
		var tag: String = String(run_name)
		near(out[0].x, want[0][0], 5.0, tag + " x")
		near(out[0].y, want[0][1], 5.0, tag + " y")
		near(out[1], want[1], 0.002, tag + " heading")
		near(out[2], want[2], 0.5, tag + " speed")
		near(out[3], want[3], 0.001, tag + " throttle")
		check(int(out[4]) == int(want[4]), "%s prop_direction: got %d, want %d" % [tag, out[4], want[4]])


func test_weather() -> void:
	var rows: Array = golden()["weather"]
	var g := make_game()
	var wx: Weather = g.weather
	var w: World = g.world
	w.time = 300.0
	for row in rows:
		var kind: String = row[0]
		var kv: Array = Weather.KINDS[kind]
		wx.cloud = kv[0]
		wx.rain = kv[1]
		wx.fog = kv[2]
		wx.wind = kv[3]
		wx.storm = kv[4]
		near(wx.bite_mod(), row[1], 0.01, kind + " bite_mod")
		near(wx.air_temp(), row[2], 0.01, kind + " air_temp")
		near(wx.visibility_km(), row[3], 0.01, kind + " visibility_km")
		check(wx.wind_kt() == int(row[4]), "%s wind_kt: got %d, want %d" % [kind, wx.wind_kt(), int(row[4])])


func test_autodock() -> void:
	var g := make_game()
	var w: World = g.world
	w.ship_pos = Vector2(3000, 1500)
	w.auto_weather = false
	w.sea_state = 0.1
	g.weather.wind = 0.0
	w.start_dock()
	var keys: Dictionary = {}
	var steps: int = 0
	while w.dock_result == null and steps < 6000:       # 300 s at 0.05 s
		w.update(0.05, keys, true, true, 1.0)
		steps += 1
	check(w.dock_result == "arrived",
		"autodock result %s after %.1f s (state %s)" % [w.dock_result, steps * 0.05, w.dock_state])
	var gap: float = w.ship_pos.distance_to(w.berth)
	check(gap <= 120.0, "ship %s is %.1f units from berth" % [w.ship_pos, gap])
