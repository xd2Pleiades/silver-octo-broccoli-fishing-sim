extends "res://tests/test_base.gd"
## Long-trip crew rules, driven through the real Game and real sailors (no stubs):
## rule 1: a fish strike wounds but never takes health below 0.15 (Sailor.hurt_fish);
## rule 2: below 0.40 health a man is relieved, off the line until above 0.65 (Sailor._aboard, Longline.room);
## rule 3: asleep in a bunk, health heals to 0.90 at about 0.35 per 8 game hours; with two or more laid up the captain
##         waits up to 12 game hours before the next set (Longline._auto);
## and death stays possible: a man in the sea still drowns, and a hit that is not a fish strike still kills.


func _game():
	seed(1962)
	return load("res://sim/game.gd").new()


func _hand(g):
	## An ordinary hand: not the captain, helmsman or radio operator (those hold stations, not the line).
	for s in g.sailors:
		if s.role != Data.CAPTAIN and not is_same(s, g.helm_operator) and not is_same(s, g.radio_operator):
			return s
	return null


func test_rule1_fish_strike_never_kills() -> void:
	var g = _game()
	var s = g.sailors[0]
	s.health = 1.0
	s.hurt_fish(10.0, "struck by a thrashing albacore")
	near(s.health, 0.15, 1e-6, "a big strike stops at 0.15 health")
	check(s.mode != Data.DEAD, "a fish strike does not kill")
	s.health = 0.12
	s.hurt_fish(0.5, "struck by a thrashing albacore")
	near(s.health, 0.12, 1e-6, "a man already below 0.15 takes no more from a strike")
	check(s.mode != Data.DEAD, "still alive after a strike on a man below 0.15")
	s.hurt(10.0, "struck by the ship")
	check(s.mode == Data.DEAD, "a hit that is not a fish strike still kills")


func test_rule2_relief_and_return() -> void:
	var g = _game()
	var s = _hand(g)
	s.health = 0.35
	s.update(0.05)
	check(s.relieved, "below 0.40 health the man is relieved")
	check(g.crew.log.size() > 0 and str(g.crew.log[-1]).contains("laid up"), "the captain says it")
	check(not g.line.room("hauler", s) or g.line.relief_exempt(s), "a relieved man gets no hauler place")
	s.health = 0.55
	s.update(0.05)
	check(s.relieved, "between 0.40 and 0.65 he stays relieved")
	s.health = 0.70
	s.update(0.05)
	check(not s.relieved, "above 0.65 he is back on the line")


func test_rule2_relieved_man_goes_to_bunk() -> void:
	var g = _game()
	var s = _hand(g)
	s.health = 0.30
	s.relieved = true
	var t := 0.0
	while t < 2.0:
		s.update(0.05)
		t += 0.05
	check(s.task == "rest", "a relieved man goes to his bunk (task %s)" % s.task)


func test_rule3_bunk_heals_to_ninety() -> void:
	var g = _game()
	var s = _hand(g)
	s.health = 0.35
	s.update(0.05)                      # the real path: below 0.40 he is relieved and wounded
	check(s.relieved and s.wounded_rest, "below 0.40 he is relieved and resting until 0.90")
	s.level = Data.BELOW
	s.task = "rest"
	s.sleeping_in_bunk = true
	s.fatigue = 0.5
	var t := 0.0
	while t < 8.0 * 25.0:              # 8 game hours at 25 s each
		s.update(0.05)
		t += 0.05
	near(s.health, 0.70, 0.02, "about 0.35 health back in 8 game hours asleep (%.3f)" % s.health)
	while t < 40.0 * 25.0:
		s.update(0.05)
		t += 0.05
	near(s.health, 0.90, 1e-6, "bunk rest heals to 0.90 and no further")


func test_rule3_captain_waits_for_two_laid_up() -> void:
	var g = _game()
	g.world.ship_pos = g.world.fishing_ground()
	g.world.set_destination(g.world.fishing_ground())
	var ln = g.line
	ln.auto = true
	ln.stage = "off"
	ln.phase = Data.IDLE
	g.sailors[0].health = 0.3
	g.sailors[0].relieved = true
	g.sailors[1].health = 0.3
	g.sailors[1].relieved = true
	var waited := 0.0
	while waited < 290.0:
		ln.update(0.05, {})
		waited += 0.05
	check(ln.stage == "off", "the captain waits while two are laid up (stage %s)" % ln.stage)
	while waited < 310.0:
		ln.update(0.05, {})
		waited += 0.05
	check(ln.stage == "set", "after 12 game hours the set begins (stage %s)" % ln.stage)


func test_death_stays_possible_in_the_sea() -> void:
	## A man left in the sea still drowns: no lifeline, rough water, in a storm.
	var g = _game()
	g.world.waves.strength = 1.0
	var s = g.sailors[0]
	s.mode = Data.SWIMMING
	s.lifeline = null
	s.pos = g.ship.markers["captain_post"] + Vector2(900.0, 900.0)
	var t := 0.0
	while s.mode != Data.DEAD and t < 1200.0:
		s.update(0.05)
		t += 0.05
	check(s.mode == Data.DEAD, "a man left in the sea drowns (alive after %.0f s, fatigue %.2f)" % [t, s.fatigue])


func test_healthy_sleeper_stays_at_full_health() -> void:
	## Bunk rest must never pull a healthy man down: a man at 1.0 who sleeps stays at 1.0.
	var g = _game()
	var s = _hand(g)
	s.health = 1.0
	s.level = Data.BELOW
	s.task = "rest"
	s.sleeping_in_bunk = true
	var t := 0.0
	while t < 60.0:
		s.update(0.05)
		t += 0.05
	near(s.health, 1.0, 1e-9, "a man at full health who sleeps stays at 1.0 (%.4f)" % s.health)
