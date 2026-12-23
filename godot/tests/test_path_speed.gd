extends "res://tests/test_base.gd"
## Route planning speed: the average over 20 mixed Ship.find_path calls must stay under the budget.
## Mix: long and short routes, main and lower deck, with and without three crew obstacles.
## Timing takes the best of three rounds, because other jobs share the CPU.

const BUDGET_MS := 8.0
const ROUNDS := 3


static func mix_cases() -> Array:
	## [level, from, to, obstacles] for 20 calls. Obstacles are [pos, radius] pairs.
	var crew: Array = [[Vector2(-300, 0), 40.0], [Vector2(0, 100), 40.0], [Vector2(300, -60), 40.0]]
	var lower_crew: Array = [[Vector2(-200, -40), 40.0], [Vector2(50, 0), 40.0], [Vector2(400, 20), 40.0]]
	var none: Array = []
	return [
		[0, Vector2(-600, 0), Vector2(600, 50), none],
		[0, Vector2(-600, 0), Vector2(600, 50), crew],
		[0, Vector2(-750, 0), Vector2(660, 0), none],
		[0, Vector2(-750, 0), Vector2(660, 0), crew],
		[0, Vector2(-750, 0), Vector2(198, 86), none],
		[0, Vector2(-528, 126), Vector2(198, 86), crew],
		[0, Vector2(-198, -65), Vector2(-82, -105), none],
		[0, Vector2(-528, 126), Vector2(-198, -65), none],
		[0, Vector2(-82, -105), Vector2(660, 0), crew],
		[0, Vector2(198, 86), Vector2(-750, 0), none],
		[-1, Vector2(-412, 0), Vector2(600, 0), none],
		[-1, Vector2(-412, 0), Vector2(600, 0), lower_crew],
		[-1, Vector2(-355, -71), Vector2(600, 0), none],
		[-1, Vector2(-355, -71), Vector2(600, 0), lower_crew],
		[-1, Vector2(190, -21), Vector2(321, 21), none],
		[-1, Vector2(190, -21), Vector2(321, 21), lower_crew],
		[-1, Vector2(321, 21), Vector2(-412, 0), none],
		[-1, Vector2(600, 0), Vector2(-355, -71), lower_crew],
		[-1, Vector2(-355, -71), Vector2(-412, 0), none],
		[-1, Vector2(600, 0), Vector2(190, -21), none],
	]


func test_path_speed() -> void:
	var s := Ship.new()
	var cases: Array = mix_cases()
	check(cases.size() == 20, "mix has 20 calls")
	var best_avg := INF
	for _round in range(ROUNDS):
		var t0: int = Time.get_ticks_usec()
		for c in cases:
			s.find_path(c[1], c[2], c[0], c[3])
		var avg_ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / float(cases.size())
		best_avg = minf(best_avg, avg_ms)
	print("    average find_path over 20 mixed calls: %.2f ms (best of %d rounds)" % [best_avg, ROUNDS])
	check(best_avg < BUDGET_MS, "average %.2f ms under %.1f ms" % [best_avg, BUDGET_MS])


func test_mix_routes_found() -> void:
	## Every timed call must return a real route, or the timing means nothing.
	var s := Ship.new()
	for c in mix_cases():
		var route: Array = s.find_path(c[1], c[2], c[0], c[3])
		check(route.size() > 0, "route found L%d %s -> %s" % [c[0], c[1], c[2]])
