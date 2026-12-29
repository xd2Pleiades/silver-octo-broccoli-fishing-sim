class_name Crew
## Port of class Crew in fishing_sim/core/game.py (lines 5056-5393). Names match the Python.
## Simulation only. Left out: crew conversations (note_event), crew reports, radio lines,
## rescue-boat branches of _raise_mob_alarm, and the Python speech-filter list.
## Speech rule: a line starting "Name:" or "Captain:" shows as that sailor's bubble;
## every line goes to g.record_log_entry and to Crew.log.
extends RefCounted

const ALIASES := {"captain": "captain ishida", "ishida": "captain ishida"}

var g                                   # Game, untyped
var status := {}                        # name -> aboard / overboard / dead / missing
var known_lost := {}                    # set of names, as a Dictionary
var log = []                            # short diagnostic tail (last 7 lines)
var alarm_target = null
var unseen_overboard: Array = []        # set of sailors nobody has seen yet
var sighting_timers := {}               # Sailor -> seconds seen so far
var catch_count := 0
var catch_value = 0


func _init(p_g) -> void:
	g = p_g


func _bubble_speaker(text: String):
	## Returns [sailor, body] for a line labelled with a sailor's name or "Captain:", otherwise [null, text].
	var sailors: Array = g.sailors
	var rx := RegEx.create_from_string("^([^:]{1,40}):\\s*(.*)$")
	var m := rx.search(text.strip_edges())
	if m == null:
		return [null, text]
	var label: String = m.get_string(1).strip_edges().to_lower()
	var body: String = m.get_string(2).strip_edges()
	label = ALIASES.get(label, label)
	for s in sailors:
		if s.mode == Data.SHORE:
			continue
		var full: String = String(s.name).to_lower()
		if label == full or label == full.trim_prefix("captain "):
			return [s, body]
	return [null, text]


static func _emphasize_speech(text: String) -> String:
	## Make questions look questioning and shouted/exclamatory lines look loud.
	var out := text.strip_edges()
	out = RegEx.create_from_string("\\?+").sub(out, "???", true)
	out = RegEx.create_from_string("!+").sub(out, "!!!", true)
	return out


func say(text: String) -> void:
	g.record_log_entry(text)
	log.append(text)
	if log.size() > 7:
		log = log.slice(log.size() - 7)
	var hit = _bubble_speaker(text)
	if hit[0] != null and String(hit[1]) != "":
		var speaker = hit[0]
		speaker.speech_bubble = _emphasize_speech(String(hit[1]))
		# Longer calls stay visible a little longer, without hanging over the scene indefinitely.
		speaker.speech_t = clampf(2.6 + speaker.speech_bubble.length() * 0.035, 2.8, 5.2)


func add_catch(value) -> void:
	catch_count += 1
	catch_value += value
	for s in g.sailors:
		if s.mode == Data.ABOARD:
			s.add_morale(0.03)


func on_fell(s) -> void:
	## Record the fall without broadcasting it; a crewmate must visually spot him.
	status[s.name] = "overboard"
	if not unseen_overboard.has(s):
		unseen_overboard.append(s)
	sighting_timers[s] = 0.0


func update_sightings(dt: float) -> void:
	## Check each observer's weather-limited forward view and raise a call when seen.
	if alarm_target != null:
		return
	for swimmer in unseen_overboard.duplicate():
		if swimmer.mode != Data.SWIMMING:
			unseen_overboard.erase(swimmer)
			sighting_timers.erase(swimmer)
			continue
		var target_pos: Vector2 = g.world.deck_of(swimmer.wpos)
		var observers: Array = []
		for o in g.sailors:
			if not is_same(o, swimmer) and o.mode == Data.ABOARD and o.can_see_position(target_pos):
				observers.append(o)
		if observers.is_empty():
			sighting_timers[swimmer] = 0.0
			continue
		# Require a brief, continuous sighting instead of a same-frame global reaction.
		sighting_timers[swimmer] = float(sighting_timers.get(swimmer, 0.0)) + maxf(0.0, dt)
		if float(sighting_timers[swimmer]) >= 0.35:
			observers.sort_custom(func(a, b): return a.pos.distance_to(target_pos) < b.pos.distance_to(target_pos))
			_raise_mob_alarm(swimmer, observers)
			return


func _raise_mob_alarm(swimmer, noticers: Array) -> void:
	## Only called after at least one sailor has held the swimmer in their view.
	if alarm_target != null or swimmer.mode != Data.SWIMMING or noticers.is_empty():
		return
	unseen_overboard.erase(swimmer)
	sighting_timers.erase(swimmer)
	say("%s: Man overboard! It's %s!" % [noticers[0].name, swimmer.name])
	alarm_target = swimmer
	g.begin_mob_rescue(swimmer)
	# Close and heavy-weather cases use the lifeline/ship-turn procedure: a deckhand throws the line.
	var rescuers: Array = []
	for o in noticers:
		if o.role != Data.CAPTAIN and not is_same(o, g.helm_operator) and not is_same(o, g.radio_operator):
			rescuers.append(o)
	rescuers = rescuers.slice(0, 2)
	if rescuers.is_empty():
		var hands: Array = []
		for o in g.sailors:
			if (not is_same(o, swimmer) and o.mode == Data.ABOARD and o.role != Data.CAPTAIN
					and not is_same(o, g.helm_operator) and not is_same(o, g.radio_operator)):
				hands.append(o)
		hands.sort_custom(func(a, b): return a.pos.distance_to(swimmer.pos) < b.pos.distance_to(swimmer.pos))
		rescuers = hands.slice(0, 1)
	for o in rescuers:
		o.start_rescue(swimmer)
	# Others react to the shouted alarm, not to hidden game state. Long-trip rule: only the two nearest fit hands
	# rush to the rail; the rest keep working.
	var reactors: Array = []
	for o in g.sailors:
		if not is_same(o, swimmer) and o.mode == Data.ABOARD and not rescuers.has(o) and o.role != Data.CAPTAIN:
			reactors.append(o)
	reactors.sort_custom(func(a, b): return a.pos.distance_to(swimmer.pos) < b.pos.distance_to(swimmer.pos))
	var rushing: int = 0
	for o in reactors:
		if rushing >= 2:
			break
		if bool(o.get("relieved")) or float(o.health) < 0.35:
			continue
		rushing += 1
		var delay: float = 0.4 + float(o.pos.distance_to(swimmer.pos)) / 700.0 + randf_range(0.0, 0.8)
		if o.level == Data.BELOW:
			delay += 1.2 + (1.8 if o.sleeping_in_bunk else 0.0)
		o.alert(swimmer, delay)


func on_back(s) -> void:
	unseen_overboard.erase(s)
	sighting_timers.erase(s)
	status[s.name] = "aboard"
	if is_same(alarm_target, s):
		alarm_target = null
		g.finish_mob_rescue(s, true)
		say("%s is back aboard, half drowned." % s.name)


func on_drowned(s) -> void:
	var was_unseen: bool = unseen_overboard.has(s) and not is_same(alarm_target, s)
	unseen_overboard.erase(s)
	sighting_timers.erase(s)
	status[s.name] = "dead"
	if is_same(alarm_target, s):
		alarm_target = null
		g.finish_mob_rescue(s, false)
		say("%s has gone under." % s.name)
		_mark(s.name, false)
	elif not was_unseen:
		say("%s has gone under." % s.name)
		_mark(s.name, false)


func on_killed(s, cause: String) -> void:
	var was_unseen: bool = unseen_overboard.has(s) and not is_same(alarm_target, s)
	unseen_overboard.erase(s)
	sighting_timers.erase(s)
	status[s.name] = "dead"
	if not was_unseen:
		say("%s is dead - %s." % [s.name, cause])
		_mark(s.name, false)
	if is_same(alarm_target, s):
		alarm_target = null
		g.finish_mob_rescue(s, false)


func headcount() -> void:
	var aboard := 0
	var ashore := 0
	for v in status.values():
		if v == "aboard":
			aboard += 1
		if v == "shore":
			ashore += 1
	say("Headcount: %d aboard, %d on shore, %d lost or unaccounted for." %
			[aboard, ashore, maxi(0, status.size() - aboard - ashore)])
	for n in status.keys():
		var v = status[n]
		if v != "aboard" and v != "shore":
			_mark(n, true)


func _mark(sailor_name: String, announce: bool) -> void:
	if known_lost.has(sailor_name):
		return
	known_lost[sailor_name] = true
	if announce:
		say("%s is missing." % sailor_name)
	for s in g.sailors:
		if s.mode == Data.ABOARD:
			s.add_morale(-0.2)
