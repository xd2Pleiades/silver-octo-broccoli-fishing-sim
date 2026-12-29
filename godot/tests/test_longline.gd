extends "res://tests/test_base.gd"
## Longline port checks: golden values from the Python game, rope physics, one full set-soak-haul cycle,
## and the fight model. Stub world, game, crew, sailor and weather objects stand in for other workers' files.

class StubWaves extends RefCounted:
	var strength := 0.0
	var time := 0.0


class StubWorld extends RefCounted:
	var time := 0.0
	var scale := 3.0
	var speed := 0.0
	var max_speed := 300.0
	var heading := 0.0
	var ship_pos := Vector2.ZERO
	var destination = null
	var ap_t := 0.0
	var hold := false
	var cruise := 0.0
	var manual_helm := false
	var route_waypoints: Array = []
	var dock_state = null
	var dock_result := ""
	var rescue_to = null
	var hotspots: Array = []
	var position_error := 0.0
	var arrive := 60.0
	var waves := StubWaves.new()
	var flat_bottom := -1.0          # >= 0: constant seabed depth in metres (still water test)

	# Copied from game.py: clock, water column and seabed (lines 2305-2321 and 2368-2388).
	func hour() -> float:
		return fposmod(Data.START_HOUR + time / Data.DAY_LEN * 24.0, 24.0)

	func daylight() -> float:
		var sun: float = sin((hour() - 6.0) / 24.0 * TAU)
		return Data.smooth(-0.18, 0.28, sun)

	func surface_temp(d: float) -> float:
		return 17.0 + 7.0 * Data.smooth(500.0, 5000.0, d) + 1.0 * sin((hour() - 9.0) / 24.0 * TAU)

	func thermocline(d: float) -> float:
		return 40.0 + 90.0 * Data.smooth(500.0, 5500.0, d) + 8.0 * sin(time * 0.006)

	func temp_at(depth_m: float, d: float) -> float:
		var th: float = thermocline(d)
		var mixed: float = 1.0 - Data.smooth(th - 30.0, th + 80.0, depth_m)
		return 5.0 + (surface_temp(d) - 5.0) * (0.12 + 0.88 * mixed)

	func bottom_m(d: float) -> float:
		if flat_bottom >= 0.0:
			return flat_bottom
		return 25.0 + 700.0 * Data.smooth(300.0, 4500.0, d)

	# Still water, no collisions, deck frame aligned with the heading.
	func current(_depth_m: float) -> Vector2:
		return Vector2.ZERO

	func dist() -> float:
		return ship_pos.distance_to(Data.HARBOUR) / scale

	func deck_of(p: Vector2) -> Vector2:
		return (p - ship_pos).rotated(-heading)

	func world_of(local: Vector2) -> Vector2:
		return ship_pos + local.rotated(heading)

	func set_destination(p) -> void:
		destination = p

	func fishing_ground() -> Vector2:
		return Vector2(9000.0, 12000.0)

	func collide_longline_point(p: Vector2, _radius: float, _ignore_ship: bool = false, _depth_m: float = 0.0) -> Array:
		return [p, false]

	func collide_longline_segment(a: Vector2, _b: Vector2, _radius: float, _ignore_ship: bool = false, _depth_m: float = 0.0) -> Array:
		return [a, a, false]


class StubShip extends RefCounted:
	var length := 1650.0             # Ship() defaults in game.py
	var beam := 420.0
	var markers := {"landing": Vector2(-528.0, 495.0), "haul_station": Vector2(-528.0, 300.0)}


class StubCrew extends RefCounted:
	var alarm_target = null
	var said: Array = []

	func say(text: String) -> void:
		said.append(text)

	func headcount() -> void:
		pass


class StubWeather extends RefCounted:
	func bite_mod() -> float:
		return 1.0


class StubSailor extends RefCounted:
	var name := "hand"
	var skill := 0.9
	var working := true
	var mode := Data.ABOARD
	var level := Data.MAIN
	var ladder = null
	var health := 1.0
	var carry := false
	var pos := Vector2.ZERO

	func hurt(amount: float, _why: String) -> void:
		health -= amount

	func hurt_fish(amount: float, cause: String) -> void:
		## Mirrors Sailor.hurt_fish: a fish strike never takes health below 0.15.
		hurt(maxf(0.0, minf(amount, health - 0.15)), cause)


class StubGame extends RefCounted:
	var world := StubWorld.new()
	var ship := StubShip.new()
	var crew := StubCrew.new()
	var weather := StubWeather.new()
	var table := FishTable.new()
	var sailors: Array = []
	var items: Array = []
	var patches: Array = []
	var hold: Array = []             # the ice hold is a list in game.py
	var harness := false
	var gaffs := 3
	var fuel := 700.0
	var ice := 100.0
	var engine_power := 1.0
	var engine_ok := true
	var hauler_engine_warned := false
	var arrival_done := false

	func engine_running() -> bool:
		return true

	func eff_tilt() -> float:
		return 0.0

	func take_bait() -> Array:
		return ["squid", 1.0]

	func auto_bait() -> void:
		pass

	func bait_total() -> float:
		return 100.0

	func fuel_ok_for_trip() -> bool:
		return true

	func begin_autodock() -> bool:
		return false

	func splash_blood(_p: Vector2, _n: int) -> void:
		pass

	func record_log_entry(_text: String) -> void:
		pass


func _rig(w: StubWorld) -> Array:
	var g := StubGame.new()
	g.world = w
	var ll := Longline.new(g)
	return [g, ll]


func test_fish() -> void:
	for r in golden()["fish"]:
		var cut: bool = r[5]
		var c := Catch.new("bigeye", 5200.0, 0.95)
		c.bled = cut
		c.gutted = cut
		c.alive = not cut
		for _i in int(r[4]):
			c.tick(0.5, r[0], r[1], r[2], r[3])
		var tag := "fish env %s cool %s hold %s deck %s cut %s" % [r[0], r[1], r[2], r[3], cut]
		near(c.core, r[6], 0.0005, tag + " core")
		near(c.quality, r[7], 0.0005, tag + " quality")
		check(c.grade() == r[8], "%s grade %s, want %s" % [tag, c.grade(), r[8]])
		near(c.sale_value(), r[9], 1.0, tag + " sale_value")


func test_gear() -> void:
	var gd: Dictionary = golden()["gear"]
	for r in gd["slip"]:
		near(Gear.calculate_hauler_slip(r[0], r[1], r[2], r[3]), r[4], 1e-6, "slip " + str(r))
	for r in gd["wear"]:
		near(Gear.line_wear_per_second(r[0], r[1]), r[2], 1e-6, "wear " + str(r))
	for r in gd["snag"]:
		near(Gear.roller_snag_rate(r[0], r[1], r[2]), r[3], 1e-6, "snag " + str(r))
	var states: Array = golden()["gear_states"]
	check(states == [Gear.ROLLER_WORKING, Gear.ROLLER_BYPASSED, Gear.ROLLER_JAMMED], "gear_states")


func test_bite_weights() -> void:
	var w := StubWorld.new()
	var rig := _rig(w)
	var ll: Longline = rig[1]
	for row in golden()["bite_weights"]:
		w.time = row[0]
		var d: float = row[2]
		var p := {"z": float(row[1]), "bait": row[3], "fresh": 0.8, "pos": Vector2(0.0, d * w.scale)}
		var got: Array = ll.bite_weights(p, d)
		var want: Array = row[4]
		for i in 5:
			near(got[i], want[i], 1e-6, "bite t=%s z=%s d=%s bait=%s species %d" % [row[0], row[1], d, row[3], i])


func test_rope_physics() -> void:
	seed(1962)
	var w := StubWorld.new()
	w.flat_bottom = 725.0
	w.ship_pos = Vector2(9000.0, 12000.0)
	var rig := _rig(w)
	var ll: Longline = rig[1]
	var link: float = 260.0 * 1.25
	ll.phase = Data.SOAKING
	for i in 24:
		# Floats every FLOAT_EVERY hooks, and the last point too: Longline._end_setting marks the end buoy.
		var is_float: bool = i % Longline.FLOAT_EVERY == 0 or i == 23
		ll.pts.append({"pos": Vector2(9000.0 + 260.0 * i, 12000.0), "z": 0.0, "vel": Vector2.ZERO, "vz": 0.0,
			"link": link, "float": is_float, "bait": "squid", "fresh": 1.0,
			"bottom": false, "fish": false, "value": 0, "name": ""})
	var worst := 0.0
	var floats_ok := true
	for _step in 2400:                                 # 120 s at 0.05
		ll.update(0.05, {})
		for i in range(1, 24):
			var a = ll.pts[i - 1]
			var b = ll.pts[i]
			var d: float = sqrt((b["pos"] - a["pos"]).length_squared() + pow(b["z"] - a["z"], 2))
			worst = maxf(worst, d / b["link"])
		for p in ll.pts:
			if p["float"] and p["z"] != 0.0:
				floats_ok = false
	var deepest := 0.0
	for p in ll.pts:
		deepest = maxf(deepest, p["z"] * Data.DEPTH_M)
	check(worst <= 1.02, "hook-to-hook distance stays within 2%% of its link, worst %.4f" % worst)
	check(floats_ok, "floats stay at z 0")
	check(deepest >= 40.0 and deepest <= 700.0, "deepest hook %.1f m is between 40 and 700 m" % deepest)


func test_full_cycle() -> void:
	seed(1962)
	var w := StubWorld.new()
	w.ship_pos = Vector2(9000.0, 12000.0)
	w.speed = 300.0
	var rig := _rig(w)
	var g: StubGame = rig[0]
	var ll: Longline = rig[1]
	var s1 := StubSailor.new()
	var s2 := StubSailor.new()
	s2.name = "B"
	g.sailors = [s1, s2]
	var dt := 0.05
	check(ll.begin_manual_set(), "manual set starts")
	ll.claim("stern", s1)
	ll.claim("stern", s2)
	var steps := 0
	while ll.phase == Data.SETTING and steps < 20000:
		w.ship_pos += Vector2.RIGHT.rotated(w.heading) * w.speed * dt
		ll.update(dt, {})
		steps += 1
	check(ll.pts.size() == 24, "setting gives 24 points, got %d" % ll.pts.size())
	check(ll.phase == Data.SOAKING, "setting ends in soaking")

	ll.bite_rate = 0.05
	steps = 0
	while ll.phase == Data.SOAKING and steps < 20000:
		ll.update(dt, {})
		steps += 1
	var fish := 0
	for p in ll.pts:
		if p["fish"]:
			fish += 1
	check(fish > 0, "soaking gives fish, got %d" % fish)

	ll.claim("hauler", s1)
	ll.claim("hauler", s2)
	steps = 0
	while ll.phase == Data.HAULING and steps < 60000:
		ll.update(dt, {})
		steps += 1
	check(ll.phase == Data.IDLE, "haul ends idle after %d steps" % steps)
	check(ll.pts.is_empty(), "every point consumed, %d left" % ll.pts.size())
	check(ll.landed > 0, "fish landed: %d" % ll.landed)


func _fight(seed_value: int, keys: Dictionary) -> String:
	seed(seed_value)
	var w := StubWorld.new()
	var f := Fight.new({"name": "yellowfin", "fish": true})
	for _i in 6000:
		var res = f.update(0.05, w, 0.8, keys)
		if res != null:
			return res
	return "none"


## Share of 200 fights per outcome in the Python game: [sea, species, key, skill, outcome, share, mean seconds].
const FIGHTS := [
	[0.1, "albacore", "", 0.8, "tired", 1.0, 9.4],
	[0.1, "albacore", "x", 0.8, "tired", 1.0, 9.3],
	[0.1, "albacore", "z", 0.8, "escaped", 1.0, 3.1],
	[0.1, "swordfish", "x", 0.8, "snood", 0.99, 4.2],
	[0.8, "bigeye", "x", 0.8, "snood", 0.88, 4.2],
	[0.8, "bigeye", "z", 0.2, "escaped", 1.0, 18.0],
	[0.8, "swordfish", "", 0.2, "tired", 0.70, 13.8],
	[0.8, "swordfish", "", 0.8, "tired", 0.99, 17.7],
	[0.8, "swordfish", "x", 0.8, "parted", 0.31, 3.1],
]

class FightSea extends RefCounted:
	var strength := 0.0

class FightWorld extends RefCounted:
	var waves := FightSea.new()
	var time := 0.0
	var speed := 0.0
	var max_speed := 500.0

func test_fight_outcomes() -> void:
	for row in FIGHTS:
		var hits := 0
		var secs := 0.0
		for i in 200:
			seed(i)
			var f := Fight.new({"name": row[1]})
			var w := FightWorld.new()
			w.waves.strength = row[0]
			var r = null
			while r == null and f.time < 300.0:
				w.time += 0.05
				r = f.update(0.05, w, row[3], {row[2]: true} if row[2] != "" else {}, 0.8)
			hits += int(r == row[4])
			secs += f.time
		near(hits / 200.0, row[5], 0.13, "%s share" % [row])
		near(secs / 200.0, row[6], 0.12 * row[6] + 0.3, "%s seconds" % [row])
