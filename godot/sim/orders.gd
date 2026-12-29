class_name Orders
extends RefCounted
## The player's orders, headless: every core-loop key and right-click order of game.py, as calls
## on the Game object. The scene and the interface call key(), deck_menu(), move_order(),
## sea_order(), set_route(), clear_route() and select(); update(dt) runs the crew's lookouts once
## per simulation step. Port of game.py handle(), _open_context_menu_at(), _handle_ocean_right_click(),
## _update_hotspot_lookouts() and fishing_sim/systems/hotspot_visuals.py.
## Left out: the radio (its keys say why), the chart, the notebook, the hose wash, crew reports
## (their keys say why), and the radio-operator options in the menus.

const TRIP_DAYS := Data.TRIP_DAYS
const GUT_BOOK_CONFIDENCE_THRESHOLD := 0.5     # fishing_gut_book.py; used as the detection rule only
const SEA_STATE_STEP := 0.05                   # one press of , or . (game.py holds them: 0.3 a second)
const HATCH_REACH := 56.0                      # game.py _nearest_hatch_action / _queue_hatch_context_order
const HATCH_CLICK_R := 27.0                    # game.py context-menu click radius at zoom 1
const BUOY_CLICK_R := 23.0
const ROLLER_CLICK_R := 28.0
const STERN_WORK_REACH := 245.0
const DESIGN_UNITS_PER_NM := 185.2             # navigation.py; world units per nm = this * Data.WORLD_SCALE
const LOOKOUT_RANGE_CAP := 2000.0
const LOOKOUT_DECAY := 0.10                    # confidence lost per second with no school in view

const DUTY_KEYS := {"1": "set", "2": "haul", "3": "clean", "4": "rest", "5": "dress", "6": "engine",
		"7": "post", "0": ""}
const DUTY_NAMES := {"set": "line setting", "haul": "hauling", "clean": "fish cleaning", "rest": "rest",
		"dress": "dressing fish", "engine": "engine watch", "post": "helm watch", "": "no assigned duty"}

var game
## Set by key n. Only recorded here: the world's dead reckoning is always on in this port.
var navigation_mode: String = ""
## Lookout state per sailor: sailor -> {"spot": Hotspot, "confidence": float}. Mirrored to
## sailor.gut_spot and gut_confidence, which Longline's auto-hunt reads.
var _gut: Dictionary = {}
## Last step's timescale-drop conditions, so each event drops the clock once.
var _ts_prev: Dictionary = {}


func _init(p_game) -> void:
	game = p_game


## Game's timescale (1, 3, 6 or 12), changed by key t. Read and written on the Game object.
var timescale: int:
	get:
		return int(game.timescale)
	set(value):
		game.timescale = value


## The selected sailor, or null. The same object as game.selected().
var selected:
	get:
		return game.selected()


# ---------------------------------------------------------------- selection

func select(s) -> void:
	if s != null and s.mode == Data.SHORE:
		s = null
	for o in game.sailors:
		o.selected = (o == s)


func select_next() -> void:
	var alive: Array = []
	for s in game.sailors:
		if s.mode != Data.DEAD and s.mode != Data.SHORE:
			alive.append(s)
	if alive.is_empty():
		return
	var i: int = alive.find(selected)
	select(alive[(i + 1) % alive.size()])


# ---------------------------------------------------------------- keys

## Runs the command for a key name from docs/CONTROLS.md. True when the key is a command
## (even if the order was refused, the crew then says why); false when it is not.
func key(name: String) -> bool:
	var sel = selected
	if DUTY_KEYS.has(name):
		_duty_key(name, sel)
		return true
	match name:
		"a":
			game.toggle_anchor()
		"d":
			game.toggle_autodock()
		"n":
			navigation_mode = "dead_reckoning"
			game.crew.say("Navigation: dead reckoning. Compass and estimated speed only; no GPS, radar or echo sounder.")
		"t":
			_cycle_timescale()
		"comma":
			_nudge_sea_state(-SEA_STATE_STEP)
		"period":
			_nudge_sea_state(SEA_STATE_STEP)
		"l":
			_toggle_auto()
		"p":
			game.line.begin_manual_set()
		"j":
			_haul_now()
		"m":
			game.line.operate_roller(sel)
		"bracketleft":
			game.line.adjust_slack(-0.05)
		"bracketright":
			game.line.adjust_slack(0.05)
		"k":
			game.cycle_bait()
		"y":
			game.toggle_harness()
		"u":
			game.toggle_nearby_hatch(sel)
		"v":
			game.start_ice_trim(sel)
		"h":
			game.start_muster()
		"r":
			_rescue_order()
		"i", "o":
			game.crew.say("Navigator: Bearing and speed reports from the crew are not in this build. Use the instruments.")
		"w":
			game.weather.cycle()
		"b":
			game.settle(true)
		"q":
			_press_climb(sel, 1)
		"e":
			_press_climb(sel, -1)
		"tab":
			select_next()
		"f4":
			_tow_request()
		_:
			return false
	return true


func _duty_key(name: String, sel) -> void:
	if sel == null or sel.mode != Data.ABOARD:
		game.crew.say("Captain: Select a sailor who is aboard first.")
		return
	var duty: String = DUTY_KEYS[name]
	sel.set_duty(duty)
	game.record_log_entry("Captain's order: %s assigned to %s." % [sel.name, DUTY_NAMES.get(duty, duty)])
	if name == "7" and (sel.role == Data.CAPTAIN or sel.duty == "post"):
		game.crew.say("%s: Going up to the wheelhouse." % sel.name)


func _toggle_auto() -> void:
	## L: a captain's trip of Data.TRIP_DAYS days; L again stands down once this one's finished.
	var w = game.world
	var ln = game.line
	var cancelled_route: bool = (not ln.auto) and (not w.route_waypoints.is_empty() or w.ocean_quick_target != null)
	if cancelled_route:
		# Auto-fishing takes priority: clear the manual course before the fishing AI picks a target.
		w.route_waypoints.clear()
		w.route_origin = null
		w.route_arrival_hold = false
		w.ocean_quick_target = null
		w.destination = null
		w.ap_t = 0.0
		game.record_log_entry("Manual chart route cancelled because auto-fishing took priority. Any active ocean leg or steer-to mark was also cleared.")
	if ln.auto:
		ln.toggle_auto()
	else:
		game.start_fishing_trip(Data.TRIP_DAYS)
	if cancelled_route:
		game.crew.say("Captain: Auto-fishing takes priority. Manual waypoint route cancelled.")


func _on_passage() -> bool:
	## Steaming to the grounds or home: the only time the clock may run at twelve times.
	return game.line.stage == "travel" or game.line.stage == "return"


func _cycle_timescale() -> void:
	## T: 1 -> 3 -> 6 -> 12 -> 1. Twelve is refused off passage.
	var nxt: int = Data.TIMESCALES[(Data.TIMESCALES.find(timescale) + 1) % Data.TIMESCALES.size()]
	if nxt == 12 and not _on_passage():
		nxt = 1
		game.crew.say("Captain: Twelve times is for the passage only. Real time while we work.")
	timescale = nxt


func _check_timescale() -> void:
	## Twelve times speed drops to real time when a man goes over, a fish fights, the engine fails,
	## the ship reaches the grounds or the harbour approach. The captain says why, once per event.
	var ln = game.line
	var w = game.world
	var now: Dictionary = {
		"man": game.crew.alarm_target != null,
		"fight": ln.fight != null,
		"engine": (not game.engine_ok) or game.fuel <= 0.0,
		"grounds": ln.stage == "set",
		"harbour": w.dock_state != null and w.dist() < Data.NEAR_HARBOUR,
	}
	var said: Dictionary = {
		"man": "Captain: Man overboard. Back to real time.",
		"fight": "Captain: Fish on. Back to real time.",
		"engine": "Captain: Engine's stopped. Back to real time.",
		"grounds": "Captain: On the grounds. Back to real time for the set.",
		"harbour": "Captain: Making the harbour. Back to real time.",
	}
	var why: String = ""
	for k in now.keys():
		if now[k] and not bool(_ts_prev.get(k, false)) and why == "":
			why = said[k]
	_ts_prev = now
	if timescale <= 1:
		return
	if why != "":
		timescale = 1
		game.crew.say(why)
	elif timescale >= 12 and not _on_passage():
		timescale = 1
		game.crew.say("Captain: Twelve times is for the passage only. Real time while we work.")


func _haul_now() -> bool:
	var ln = game.line
	if ln.stage != "soak":
		game.crew.say("Captain: Nothing to haul yet. The line is not soaking.")
		return false
	ln.haul_now()
	return true


func _nudge_sea_state(d: float) -> void:
	var w = game.world
	w.auto_weather = false
	w.sea_state = clampf(w.sea_state + d, 0.0, 1.0)
	game.crew.say("Sea state set by hand to %.2f. Automatic sea state is off." % w.sea_state)


func _rescue_order() -> void:
	var swimmers: Array = []
	for s in game.sailors:
		if s.mode == Data.SWIMMING:
			swimmers.append(s)
	if swimmers.is_empty():
		game.crew.say("Captain: No fallen crew in the water to rescue.")
		return
	var ship_pos: Vector2 = game.world.ship_pos
	var best = swimmers[0]
	for s in swimmers:
		if s.wpos.distance_to(ship_pos) < best.wpos.distance_to(ship_pos):
			best = s
	game.crew.alarm_target = best
	game.begin_mob_rescue(best)
	game.crew.say("Captain: Rescue order confirmed for %s. All available hands respond." % best.name)


func _tow_request() -> void:
	# The radio is left out; F4 only starts the repeated tow call that the fuel and drift triggers use.
	if game.docked():
		game.crew.say("Captain: We're alongside. No tow is needed.")
	elif game.tow_transit_active:
		game.crew.say("Captain: We are already under tow.")
	elif game.tow_request_active:
		game.crew.say("Captain: The tow call is already going out.")
	else:
		game.tow_request_active = true
		game.tow_retry_elapsed = 0.0
		game.tow_failed_call_count = 0
		game.tow_arrival_t = 0.0
		game.crew.say("Captain: Calling for a tow. We will keep repeating the call.")


func _press_climb(sel, direction: int) -> bool:
	## Q / E at a ladder or hatch: the selected sailor climbs. Away from one, Q and E only peek,
	## and the peek is held-key work in Game.update.
	if sel == null or sel.mode != Data.ABOARD or sel.ladder != null:
		game.crew.say("Captain: Select a sailor on deck first.")
		return false
	var ship = game.ship
	var lk = ship.link_near(sel.level, sel.pos, direction)
	if lk == null:
		game.crew.say("Captain: No ladder or hatch here. Hold Q or E to look at the next deck.")
		return false
	game.climb_used = true
	var hatch_key = ship.hatch_key_for_link(lk)
	if hatch_key != null and not ship.hatch_is_open(hatch_key):
		var label: String = "engine-room hatch" if hatch_key == "engine" else "ice-hold hatch"
		game.crew.say("The %s is dogged shut. Press U to open it before climbing." % label)
		return false
	var to: int = lk.other(sel.level)
	if to == Data.WHEELHOUSE and not game.can_enter_wheelhouse(sel):
		game.crew.say("Wheelhouse access is controlled: helm watch or assigned radio operator only.")
		return false
	if sel.level == Data.WHEELHOUSE and to != Data.WHEELHOUSE and (sel == game.helm_operator or sel == game.radio_operator):
		game.request_wheelhouse_exit(sel, null, lk)
		return true
	if to == Data.WHEELHOUSE and not ship.wheelhouse_entry_space(lk.pos(to), sel):
		game.crew.say("Wheelhouse landing is occupied. Wait on deck until there is room.")
		return false
	sel.order_to(lk.pos(to), to)
	sel.start_climb(lk)
	return true


# ---------------------------------------------------------------- right-click: sailors and places

func move_order(pos: Vector2, level: int) -> bool:
	## Send the selected sailor to a deck point (deck units) on a level.
	var s = selected
	if s == null:
		game.crew.say("Captain: Select a sailor first.")
		return false
	s.order_to(pos, level)
	if s.ordering:
		game.record_log_entry("Captain's order: %s ordered to a point on %s." %
				[s.name, "the main deck" if level == Data.MAIN else "the lower deck"])
	return s.ordering or s.mode == Data.SWIMMING or game.helm_operator == s


func deck_menu(pos: Vector2, level: int, target_sailor = null) -> Dictionary:
	## The right-click menu for a deck point. Returns {title, options}; each option is
	## {label, enabled, reason, call}. target_sailor is the sailor the pointer is on, if any.
	if target_sailor != null and target_sailor.mode != Data.DEAD and target_sailor.mode != Data.SHORE:
		return {"title": _sailor_title(target_sailor), "options": _sailor_options(target_sailor)}
	var found = _gear_menu(pos, level)
	if found == null:
		found = _hatch_menu(pos, level)
	if found == null:
		found = _roller_menu(pos, level)
	if found == null:
		found = _wheelhouse_menu(pos, level)
	if found == null:
		found = {"title": "DECK ORDER", "options": []}
	var options: Array = found["options"]
	options.append_array(_ladder_options(pos, level))
	options.append(_send_option(pos, level))
	return {"title": found["title"], "options": options}


func _opt(label: String, enabled: bool, reason: String, action: Callable) -> Dictionary:
	return {"label": label, "enabled": enabled, "reason": reason, "call": action}


func _send_option(pos: Vector2, level: int) -> Dictionary:
	var s = selected
	var ok: bool = s != null and s.mode == Data.ABOARD
	var reason: String = ""
	if not ok:
		reason = "Select a sailor first." if s == null else "Only a sailor aboard can be sent."
	var who: String = s.name if s != null else "crew"
	return _opt("Send %s here" % who, ok, reason, move_order.bind(pos, level))


func _sailor_title(s) -> String:
	if s.role == Data.CAPTAIN:
		var status: String = game.line.trip_hud()
		if status == "":
			status = "Fishing" if game.line.auto else "No trip"
		return "%s  [%s]" % [str(s.name).to_upper(), status]
	return str(s.name)


func _sailor_options(s) -> Array:
	var opts: Array = [_opt("Select %s" % s.name, true, "", select.bind(s))]
	if s.role == Data.CAPTAIN:
		var fish_ok: bool = game.world.dock_state == null
		opts.append(_opt("Fish: %d-day trip" % TRIP_DAYS, fish_ok, "" if fish_ok else "We're still coming alongside.",
				game.start_fishing_trip.bind()))
		opts.append(_opt("Return to port", true, "", game.order_return_to_port.bind()))
		opts.append(_opt("Assign: rest", true, "", _assign.bind(s, "rest")))
		opts.append(_opt("Assign: helm watch", true, "", _assign.bind(s, "post")))
		return opts
	opts.append(_opt("Assign: haul line", true, "", _assign.bind(s, "haul")))
	opts.append(_opt("Assign: set longline", true, "", _assign.bind(s, "set")))
	opts.append(_opt("Assign: engine watch", true, "", _assign.bind(s, "engine")))
	opts.append(_opt("Assign: rest", true, "", _assign.bind(s, "rest")))
	return opts


func _assign(s, duty: String) -> void:
	s.set_duty(duty)
	game.record_log_entry("Captain's order: %s assigned to %s." % [s.name, DUTY_NAMES.get(duty, duty)])


func _assign_selected(duty: String) -> void:
	var s = selected
	if s == null:
		game.crew.say("Captain: Select a sailor first.")
		return
	_assign(s, duty)


func _gear_menu(pos: Vector2, level: int):
	## Floating buoys and the exposed ends of the longline. Their menu comes before the deck.
	if level != Data.MAIN:
		return null
	var ln = game.line
	var w = game.world
	var n: int = ln.pts.size()
	for i in range(n):
		var point: Dictionary = ln.pts[i]
		if not (bool(point.get("float", false)) or i == 0 or i == n - 1):
			continue
		var local: Vector2 = w.deck_of(point["pos"])
		if pos.distance_to(local) > BUOY_CLICK_R:
			continue
		var opts: Array = [_opt("Inspect buoy / line", true, "", _inspect_gear)]
		if ln.phase == Data.SOAKING:
			opts.append(_opt("Start hauling", true, "", _haul_now))
		if ln.roller_snag_timer > 0.0 or ln.roller_jammed:
			opts.append(_opt("Clear stern-gear snag", true, "", _stern_snag.bind(selected)))
		return {"title": "FISHING GEAR", "options": opts}
	return null


func _inspect_gear() -> void:
	game.crew.say(game.line.status_text())
	game.record_log_entry("Fishing gear inspected from the right-click context menu.")


func _hatch_menu(pos: Vector2, level: int):
	if level != Data.MAIN and level != Data.BELOW:
		return null
	var ship = game.ship
	var sets: Array = [["engine", ship.engine_hatch, "engine-room hatch"]]
	for i in range(ship.hatches.size()):
		sets.append(["hold_%d" % (i + 1), ship.hatches[i], "ice-hold hatch %d" % (i + 1)])
	for row in sets:
		var key: String = row[0]
		var rect: Rect2 = row[1]
		var label: String = row[2]
		if not (Data.rect_has(rect, pos) or pos.distance_to(rect.get_center()) <= HATCH_CLICK_R):
			continue
		var opened: bool = ship.hatch_is_open(key)
		var opts: Array = [_opt("Dog hatch shut" if opened else "Open hatch", true, "",
				_hatch_order.bind(selected, key, not opened))]
		return {"title": label.to_upper(), "options": opts}
	return null


func _roller_menu(pos: Vector2, level: int):
	if level != Data.MAIN:
		return null
	var ship = game.ship
	var ln = game.line
	var parts: Array = [["hauler", ship.hauler, "STARBOARD HAULER"], ["roller", ship.roller, "STERN ROLLER"]]
	for row in parts:
		var key: String = row[0]
		var rect: Rect2 = row[1]
		var title: String = row[2]
		if not (Data.rect_has(rect, pos) or pos.distance_to(rect.get_center()) <= ROLLER_CLICK_R):
			continue
		var opts: Array = []
		if key == "hauler":
			opts.append(_opt("Assign selected sailor to haul", selected != null, "" if selected != null else "Select a sailor first.",
					_assign_selected.bind("haul")))
		if ln.roller_jammed or ln.roller_snag_timer > 0.0:
			opts.append(_opt("Clear stern-gear snag", true, "", _stern_snag.bind(selected)))
		opts.append(_opt("Engage / bypass roller", true, "", ln.operate_roller.bind(selected)))
		return {"title": title, "options": opts}
	return null


func _wheelhouse_menu(pos: Vector2, level: int):
	var ship = game.ship
	var in_floor: bool = level == Data.WHEELHOUSE and Data.rect_has(ship.wheelhouse_floor, pos)
	var in_cabin: bool = level == Data.MAIN and Data.rect_has(ship.wheelhouse, pos)
	if not in_floor and not in_cabin:
		return null
	var opts: Array = _station_options()
	if in_cabin:
		var s = selected
		var ok: bool = game.can_enter_wheelhouse(s)
		opts.append(_opt("Go into the wheelhouse", ok, "" if ok else "Wheelhouse access is controlled: helm watch or assigned radio operator only.",
				_floor_order.bind(selected, pos)))
	return {"title": "WHEELHOUSE", "options": opts}


func _station_options() -> Array:
	## The helm and the throttle. The radio station is left out with the radio.
	var s = selected
	var opts: Array = []
	var helm_ok: bool = s != null and (s.role == Data.CAPTAIN or s.role == Data.VETERAN)
	opts.append(_opt("Take the helm", helm_ok, "" if helm_ok else "Only the captain or the veteran relief can take the helm.",
			_station_order.bind(selected, "helm")))
	var throttle_ok: bool = s != null and game.can_enter_wheelhouse(s)
	opts.append(_opt("Go to the throttle", throttle_ok, "" if throttle_ok else "Wheelhouse access is controlled: helm watch or assigned radio operator only.",
			_station_order.bind(selected, "throttle")))
	return opts


func _station_order(s, station: String) -> bool:
	if s == null:
		game.crew.say("Captain: Select a sailor first.")
		return false
	var at: Vector2 = game.ship.wheelhouse_stations[station]
	s.order_to(at, Data.WHEELHOUSE)
	game.record_log_entry("Captain's order: %s assigned to the %s station." % [s.name, station])
	game.crew.say("%s: Heading for the %s." % [s.name, station])
	return true


func _floor_order(s, pos: Vector2) -> bool:
	if s == null:
		game.crew.say("Captain: Select a sailor first.")
		return false
	if not game.can_enter_wheelhouse(s):
		game.crew.say("Wheelhouse access is controlled: helm watch or assigned radio operator only.")
		return false
	s.order_to(game.ship.wheelhouse_floor_point(pos), Data.WHEELHOUSE)
	game.record_log_entry("Captain's order: %s ordered into the wheelhouse." % s.name)
	game.crew.say("%s: Going into the wheelhouse." % s.name)
	return true


func _ladder_options(pos: Vector2, level: int) -> Array:
	var opts: Array = []
	var s = selected
	for dir in [1, -1]:
		var lk = game.ship.link_near(level, pos, dir)
		if lk == null:
			continue
		var to: int = lk.other(level)
		var ok: bool = s != null
		opts.append(_opt("Climb to the %s" % _level_name(to), ok, "" if ok else "Select a sailor first.",
				_press_climb.bind(selected, dir)))
	return opts


func _level_name(level: int) -> String:
	if level == Data.BELOW:
		return "lower deck"
	if level == Data.WHEELHOUSE:
		return "wheelhouse"
	return "main deck"


func _hatch_point(person, key: String):
	## The nearest handle of a hatch cover on the person's level, or null.
	var best = null
	var best_d: float = INF
	for row in game.ship.hatch_interaction_points(person.level):
		if row[0] != key:
			continue
		var d: float = person.pos.distance_to(row[2])
		if best == null or d < best_d:
			best = row[2]
			best_d = d
	return best


func _hatch_order(sailor, key: String, should_open: bool) -> bool:
	## Route a suitable deckhand to a hatch cover and have him work it. Port of
	## _queue_hatch_context_order.
	var ship = game.ship
	var suitable: bool = (sailor != null and sailor.mode == Data.ABOARD
			and (sailor.level == Data.MAIN or sailor.level == Data.BELOW)
			and sailor.ladder == null and sailor.deck_action == null
			and sailor != game.helm_operator and sailor != game.radio_operator
			and _hatch_point(sailor, key) != null)
	if not suitable:
		var best = null
		var best_d: float = INF
		for p in game.sailors:
			if not (p.mode == Data.ABOARD and (p.level == Data.MAIN or p.level == Data.BELOW)
					and p.ladder == null and p.deck_action == null
					and p != game.helm_operator and p != game.radio_operator):
				continue
			var hp = _hatch_point(p, key)
			if hp == null:
				continue
			var d: float = p.pos.distance_to(hp)
			if d < best_d:
				best = p
				best_d = d
		if best == null:
			game.crew.say("Captain: No available deckhand can reach that hatch right now.")
			return false
		sailor = best
	var pos = _hatch_point(sailor, key)
	if pos == null:
		game.crew.say("That hatch is not reachable from this deck landing.")
		return false
	if sailor.pos.distance_to(pos) <= HATCH_REACH:
		if ship.hatch_is_open(key) == should_open:
			game.crew.say("That hatch is already %s." % ("open" if should_open else "dogged shut"))
			return true
		return game._start_hatch_action(sailor, key, false)
	sailor.order_to(pos, sailor.level)
	sailor.hatch_order = {"key": key, "open": should_open, "level": sailor.level, "pos": pos}
	game.record_log_entry("Captain's order: %s ordered to %s the %s." %
			[sailor.name, "open" if should_open else "dog shut", key.replace("_", " ")])
	return true


func _stern_snag(sailor) -> bool:
	## Send a deckhand aft to clear the snag at the roller, or clear it on arrival. Port of
	## _queue_stern_snag_clear.
	var target := Vector2(-game.ship.length * 0.45, 0.0)
	var s = sailor
	if s == null or s.mode != Data.ABOARD or s.ladder != null or s.deck_action != null or s == game.helm_operator or s == game.radio_operator:
		var best = null
		var best_d: float = INF
		for p in game.sailors:
			if not (p.mode == Data.ABOARD and (p.level == Data.MAIN or p.level == Data.BELOW)
					and p.ladder == null and p.deck_action == null and p.health > 0.0
					and p != game.helm_operator and p != game.radio_operator):
				continue
			var d: float = p.pos.distance_to(target)
			if d < best_d:
				best = p
				best_d = d
		s = best
	if s == null or s.mode != Data.ABOARD or s.ladder != null:
		game.crew.say("Captain: No available deckhand can clear the stern gear right now.")
		return false
	if s.level == Data.MAIN and s.pos.distance_to(target) <= STERN_WORK_REACH:
		return game.line.operate_roller(s)
	s.gear_order = "clear_snag"
	s.order_to(target, Data.MAIN)
	game.record_log_entry("Captain's order: %s sent aft to clear the stern-gear snag." % s.name)
	game.crew.say("%s: Going aft to clear the buoy/mainline at the roller." % s.name)
	return true


# ---------------------------------------------------------------- steering on open water

func sea_order(world_pos: Vector2) -> bool:
	## A quick steer-to order for a point on the water. Port of _handle_ocean_right_click. The
	## captain goes to the helm if nobody is properly there, instead of refusing the order.
	var w = game.world
	var ln = game.line
	if not _visibility_ready():
		game.crew.say("Captain: Poor visibility. Keep that ocean mark close; use the chart for any longer leg.")
	if ln.auto:
		game.crew.say("Captain: Auto-fishing has navigation priority. Stand it down before steering the ship.")
		return false
	if ln.stage != "off":
		if ln.phase != Data.SOAKING and ln.phase != Data.HAULING:
			game.crew.say("Captain: Keep the ship steady while setting the longline. Wait until the soak or haul before manoeuvring.")
			return false
		game.crew.say("Captain: Short steer-to order only while the line is out. Watch tension and the starboard-quarter roller.")
	if w.dock_state != null or game.mob_rescue_mode != "idle" or game.crew.alarm_target != null:
		game.crew.say("Captain: Docking or man-overboard work has the helm. Ocean order held.")
		return false
	_clear_course(false)
	w.route_origin = Vector2(w.believed_pos)
	w.route_arrival_hold = false
	w.set_destination(world_pos, false, true)
	w.ocean_quick_target = Vector2(world_pos)
	var bearing: float = _bearing(w.ship_pos, world_pos)
	var nm: float = w.ship_pos.distance_to(world_pos) / (DESIGN_UNITS_PER_NM * Data.WORLD_SCALE)
	game.record_log_entry("Steer-to order: bearing %03.0f / %.2f nm; helm: %s. Visual mark, not a plotted leg." %
			[bearing, nm, game.helm_operator.name if game.helm_operator != null else "unassigned"])
	if _helm_manned():
		game.crew.say("Helm: Come to %03.0f, make for that water mark. Quick order, not a plotted leg." % bearing)
	else:
		_captain_to_helm()
		game.crew.say("Captain: Bearing noted. Nobody is at the helm, so I am going up to take her.")
	return true


func set_route(points: Array) -> bool:
	## A plotted course: the chart's waypoints, in world units. The ship makes for the first one.
	var w = game.world
	if points.is_empty():
		return false
	if game.line.auto:
		game.crew.say("Captain: Auto-fishing takes priority. Stand it down before plotting a course.")
		return false
	w.route_waypoints.clear()
	for p in points:
		w.route_waypoints.append(Vector2(p))
	w.route_origin = null
	w.route_arrival_hold = false
	w.ocean_quick_target = null
	w.set_destination(w.route_waypoints[0], false, true)
	game.record_log_entry("Chart course plotted: %d waypoint(s)." % w.route_waypoints.size())
	if _helm_manned():
		game.crew.say("Helm: Course plotted. Making for the first mark.")
	else:
		_captain_to_helm()
		game.crew.say("Captain: Course plotted. I am going up to take her.")
	return true


func clear_route() -> bool:
	var existed: bool = _clear_course(true)
	return existed


func _clear_course(say: bool) -> bool:
	var w = game.world
	var existed: bool = (not w.route_waypoints.is_empty()) or w.ocean_quick_target != null
	w.route_waypoints.clear()
	w.route_origin = null
	w.route_arrival_hold = false
	w.ocean_quick_target = null
	if w.dock_state == null and w.rescue_to == null and game.mob_rescue_mode == "idle":
		w.destination = null
		w.ap_t = 0.0
		w.throttle = minf(w.throttle, 0.12)
	if existed:
		game.record_log_entry("Ocean/chart course cleared by the captain.")
		if say:
			game.crew.say("Captain: Plot cleared. Hold present heading and await orders.")
	return existed


func _helm_manned() -> bool:
	var helm_pos: Vector2 = game.ship.wheelhouse_stations["helm"]
	for s in game.sailors:
		if (s == game.helm_operator and s.mode == Data.ABOARD and s.level == Data.WHEELHOUSE
				and s.task == "post" and s.at_post and s.pos.distance_to(helm_pos) <= 55.0):
			return true
	return false


func _captain_to_helm() -> void:
	var cap = _captain()
	if cap != null and cap.mode == Data.ABOARD:
		cap.set_duty("post")


func _captain():
	for s in game.sailors:
		if s.role == Data.CAPTAIN:
			return s
	return null


func _visibility_ready() -> bool:
	## fishing_sim/ui/ocean_plot.py visibility_allows_ocean_plot.
	var w = game.world
	var wx = game.weather
	return (w.daylight() >= 0.38 and float(wx.fog) <= 0.32
			and float(wx.rain) <= 0.38 and float(wx.visibility_km()) >= 4.5)


func _bearing(from: Vector2, to: Vector2) -> float:
	## Compass bearing from north, clockwise, as navigation.py bearing_degrees.
	var d: Vector2 = to - from
	if d.length() < 1e-12:
		return 0.0
	return fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)


# ---------------------------------------------------------------- crew lookouts

static func lookout_detection_range(skill: float, visibility_km: float, daylight: float) -> float:
	## hotspot_visuals.lookout_detection_range, in world units.
	var sk: float = clampf(skill, 0.0, 1.0)
	var vis: float = clampf(visibility_km / 10.0, 0.05, 1.0)
	var night: float = 0.4 if daylight < 0.3 else 1.0
	return minf(LOOKOUT_RANGE_CAP, 2500.0 * sk) * vis * night


static func lookout_confidence_rate(skill: float) -> float:
	## hotspot_visuals.lookout_confidence_rate: about twenty seconds to full confidence.
	return (0.35 + 0.65 * clampf(skill, 0.0, 1.0)) / 20.0


func update(dt: float) -> void:
	_check_timescale()
	## Crew lookouts spotting schools. Physical cues need no lookout; the crew's confidence does.
	var w = game.world
	var visibility_km: float = float(game.weather.visibility_km())
	var daylight: float = w.daylight()
	var live: Dictionary = {}
	for spot in w.hotspots:
		live[spot.get_instance_id()] = true
	for sailor in game.sailors:
		var best = null
		var best_score: float = -1.0
		if sailor.mode == Data.ABOARD and sailor.level == Data.MAIN and sailor.ladder == null and sailor.health > 0.0:
			var detect_range: float = lookout_detection_range(sailor.skill, visibility_km, daylight)
			for spot in w.hotspots:
				var strength: float = clampf(spot.strength_now, 0.0, 1.0)
				if strength < 0.15 or detect_range <= 0.0:
					continue
				var to: Vector2 = w.deck_of(Vector2(spot.x, spot.y)) - sailor.pos
				var distance: float = to.length()
				if distance > detect_range or distance < 1.0:
					continue
				var bearing: float = atan2(to.y, to.x)
				if absf(Data.shortest_angle(bearing, sailor.facing)) > PI * 0.5:
					continue
				var score: float = strength * (1.0 - distance / maxf(1.0, detect_range))
				if score > best_score:
					best = spot
					best_score = score
		var entry = _gut.get(sailor, null)
		if best == null:
			if entry != null and not live.has(entry["spot"].get_instance_id()):
				_gut.erase(sailor)
				sailor.gut_spot = null
			elif entry != null:
				entry["confidence"] = maxf(0.0, float(entry["confidence"]) - maxf(0.0, dt) * LOOKOUT_DECAY)
				sailor.gut_confidence = entry["confidence"]
				if float(entry["confidence"]) <= 0.0:
					_gut.erase(sailor)
					sailor.gut_spot = null
			continue
		if entry == null or entry["spot"] != best:
			_gut[sailor] = {"spot": best, "confidence": 0.0}
			sailor.gut_spot = best
			sailor.gut_confidence = 0.0
			continue
		var old_conf: float = float(entry["confidence"])
		var new_conf: float = minf(1.0, old_conf + maxf(0.0, dt) * lookout_confidence_rate(sailor.skill))
		entry["confidence"] = new_conf
		sailor.gut_confidence = new_conf          # Longline auto-hunt reads it from the sailor
		if old_conf < GUT_BOOK_CONFIDENCE_THRESHOLD and GUT_BOOK_CONFIDENCE_THRESHOLD <= new_conf and best.detected_by == null:
			best.detected_by = sailor
			best.detected_at = w.time
			_lookout_line(sailor, best)


func _lookout_line(sailor, spot) -> void:
	var species: String = str(spot.species).replace("_", " ")
	var line: String
	if sailor.skill < 0.35:
		line = "%s: Birds working over there." % sailor.name
	elif sailor.skill < 0.65:
		line = "%s: Looks like %s under those birds." % [sailor.name, species]
	elif spot.species == "mixed":
		line = "%s: Mixed feed under the flock. Could be worth a set." % sailor.name
	else:
		line = "%s: %s on the birds. Line's going in here." % [sailor.name, species.capitalize()]
	game.crew.say(line)

