extends "res://sim/game_state.gd"
## Harbour side: docked test, auction, settle, shore leave, hiring, bait, ice, stow, fuel and
## the storm-driven market. Port of game.py (docked ... settle, hire, shore leave, bait, ice, market).

const BASE_MIN := 0.70
const EFFECTIVE_MAX := 1.85
const SURGE_CAP := 0.65
const STORM_SURGE_BASE := 0.22
const STORM_SURGE_WIND := 0.12
const SURGE_DECAY_DAYS := 2.5
const EMBARK_OFFSETS := [Vector2(-78, -34), Vector2(-28, -34), Vector2(25, -34), Vector2(75, -34),
		Vector2(-78, 34), Vector2(-28, 34), Vector2(25, 34), Vector2(75, 34)]
const HIRE_NAMES := ["Kato", "Fujita", "Nakamura", "Hayashi", "Watanabe", "Ishikawa", "Okada", "Arai",
		"Shimizu", "Matsuda", "Endo", "Miyazaki", "Ueda", "Sakai"]


# --- market (market_weather.py) ---

static func storm_price_index(base_index: float, surge: float) -> float:
	return clampf(base_index + clampf(surge, 0.0, SURGE_CAP), BASE_MIN, EFFECTIVE_MAX)


static func add_storm_surge(current_surge: float, wind_strength: float) -> float:
	var increment: float = STORM_SURGE_BASE + STORM_SURGE_WIND * clampf(wind_strength, 0.0, 1.0)
	return minf(SURGE_CAP, maxf(0.0, current_surge) + increment)


static func decay_storm_surge(current_surge: float, dt: float, day_length: float = 600.0) -> float:
	var surge: float = maxf(0.0, current_surge)
	var step: float = maxf(0.0, dt)
	var length: float = maxf(1e-6, day_length)
	if surge <= 0.0 or step <= 0.0:
		return surge
	var remaining: float = surge * exp(-step / (length * SURGE_DECAY_DAYS))
	return 0.0 if remaining < 0.005 else remaining


# --- shore_leave.py ---

static func shore_recovery_ready(s) -> bool:
	return s.health >= 0.98 and s.fatigue <= 0.10 and s.morale >= 0.95


func docked() -> bool:
	var w = world
	return (w.zone == 0 and w.speed < 60.0 and crew.alarm_target == null
			and w.dock_state == null and w.destination == null)


func _first_aboard(role: int):
	## First aboard sailor with this role; role -1 matches anyone.
	for s in sailors:
		if s.mode == Data.ABOARD and (role < 0 or s.role == role):
			return s
	return null


# --- bunks ---

func _reserve_bunk_index(sailor) -> int:
	var centres: Array = ship.bunk_centres
	var occupied: Array = []
	for other in sailors:
		if other != sailor and other.mode == Data.ABOARD and other.task == "rest" and other.rest_bunk_index != null:
			occupied.append(other.rest_bunk_index)
	var idx = sailor.rest_bunk_index
	if idx == null or occupied.has(idx) or not (idx >= 0 and idx < centres.size()):
		var preferred: int = sailors.find(sailor)
		if preferred < 0:
			preferred = 0
		preferred = preferred % maxi(1, centres.size())
		var order: Array = []
		if not centres.is_empty():
			for i in range(centres.size()):
				order.append((preferred + i) % centres.size())
		idx = preferred
		for i in order:
			if not occupied.has(i):
				idx = i
				break
		sailor.rest_bunk_index = idx
	return idx


func rest_bunk_for(sailor) -> Vector2:
	var centres: Array = ship.bunk_centres
	if centres.is_empty():
		return Vector2(ship.markers["rest_spot"])
	return Vector2(centres[_reserve_bunk_index(sailor)])


func rest_bunk_approach_for(sailor) -> Vector2:
	var stands: Array = ship.bunk_stands
	if stands.is_empty():
		return Vector2(ship.markers["rest_spot"])
	return Vector2(stands[_reserve_bunk_index(sailor)])


# --- auction ---

func _auction_build_offers(fish) -> Array:
	## Direct offers for one fish: [buyer, price, note], highest price first.
	var species: String = str(fish.name).to_lower()
	var clean: float = 1.2 if (fish.bled and fish.gutted) else 0.6
	var chef_species := {"swordfish": 1.3, "bigeye": 1.2, "yellowfin": 1.1, "albacore": 1.0, "blue shark": 0.4}
	var canner_species := {"albacore": 1.4, "yellowfin": 1.0, "bigeye": 0.9, "swordfish": 0.7, "blue shark": 1.2}
	var base: float = fish.value * (1.0 if fish.bled else 0.85) * (1.0 if fish.gutted else 0.8) * market
	var offers: Array = []
	if auction_session_sold == 0:
		var chef_grade: float = {"Sashimi": 2.2, "A": 1.5, "B": 1.0, "C": 0.5, "Scrap": 0.3}.get(fish.grade(), 0.3)
		offers.append(["Sashimi Chef", int(base * chef_grade * clean * chef_species.get(species, 1.0)), "Kuroda, restaurant buyer"])
	var canner_clean: float = 1.0 if (fish.bled and fish.gutted) else 0.6
	offers.append(["Canner", int(base * canner_clean * canner_species.get(species, 1.0)), "Hakodate Cannery"])
	var lot_count: int = 0
	for f in hold:
		if str(f.name).to_lower() == species:
			lot_count += 1
	if lot_count >= 3:
		var pref: float = {"albacore": 1.2, "yellowfin": 1.2, "bigeye": 1.0, "swordfish": 0.8, "blue shark": 1.0}.get(species, 1.0)
		offers.append(["Wholesaler", int(base * 1.1 * pref * (1.0 + 0.05 * (lot_count - 3))), "Bulk lot buyer"])
	offers.append(["Harbour Trader", int(base * 0.85), "Quay-side floor offer"])
	if not auction_collector_present:
		auction_collector_present = randf() < 0.15
	var grade_name: String = fish.grade()
	if auction_collector_present and ((species == "swordfish" and (grade_name == "A" or grade_name == "Sashimi"))
			or (species == "bigeye" and fish.quality > 0.9) or species == "blue shark"):
		var mult: float = 1.8 if species == "swordfish" else (1.6 if species == "bigeye" else 0.5)
		offers.append(["Collector", int(base * mult), "Visiting specialist"])
	offers.sort_custom(func(a, b): return a[1] > b[1])
	return offers


func _open_auction() -> bool:
	if auction_active or hold.is_empty():
		return false
	if not docked():
		crew.say("Auction: Bring the vessel alongside before opening the fish block.")
		return false
	auction_active = true
	auction_index = 0
	auction_session_sold = 0
	auction_session_total = 0
	auction_collector_present = randf() < 0.15
	market_base = clampf(lerpf(market_base, 1.0, 0.3) + randf_range(-0.15, 0.15), 0.7, 1.3)
	_refresh_market_index()
	auction_offers = _auction_build_offers(hold[0])
	crew.say("Auction house: Buyers are ready. Review each fish; 1-4 sells to a buyer, K keeps it, A accepts all remaining offers.")
	return true


func _auction_advance() -> void:
	if auction_index >= hold.size():
		_close_auction()
		return
	auction_offers = _auction_build_offers(hold[auction_index])


func _auction_sell_current(buyer_index: int = 0) -> void:
	if not auction_active or auction_index >= hold.size():
		return
	var offers: Array = auction_offers
	if offers.is_empty():
		return
	var bi: int = clampi(buyer_index, 0, offers.size() - 1)
	var buyer = offers[bi][0]
	var price: int = int(offers[bi][1])
	var fish = hold.pop_at(auction_index)
	cash += maxi(0, price)
	earned += maxi(0, price)
	auction_session_total += maxi(0, price)
	auction_session_sold += 1
	crew.say("Auction: %s sold to %s for %d yen (%s grade)." % [fish.name, buyer, price, fish.grade()])
	_auction_advance()


func _auction_keep_current() -> void:
	if not auction_active or auction_index >= hold.size():
		return
	var fish = hold[auction_index]
	fish.quality = maxf(0.0, fish.quality - 0.015)
	crew.say("Auction: %s kept for another session; quality may decay while stored." % fish.name)
	auction_index += 1
	_auction_advance()


func _auction_accept_all() -> void:
	while auction_active and auction_index < hold.size():
		if auction_offers.is_empty():
			auction_offers = _auction_build_offers(hold[auction_index])
		_auction_sell_current(0)
	if auction_active:
		_close_auction()


func _close_auction() -> void:
	auction_active = false
	auction_offers = []
	auction_index = 0
	crew.say("Auction session complete: %d fish sold for %d yen; %d fish kept in the hold." %
			[auction_session_sold, auction_session_total, hold.size()])
	# Continue the settlement only after the modal auction has closed.
	_auction_resolving = true
	settle(false)
	_auction_resolving = false


# --- settle: heal, sell, buy ice, fuel, bait and gaffs, then pay ---

func settle(manual: bool = false) -> void:
	if not docked():
		if manual:
			crew.say("Captain: We're not alongside. Take her into the harbour first.")
		return
	if not hold.is_empty() and not _auction_resolving:
		_open_auction()
		return
	arrival_done = true
	var crew_list: Array = []
	for s in sailors:
		if s.mode == Data.ABOARD:
			crew_list.append(s)
	var due: int = 0
	for s in crew_list:
		due += int(s.owed)
	if (hold.is_empty() and due <= 0 and ice >= Data.ICE_CAP - 1.0 and fuel >= Data.FUEL_CAP - 1.0
			and gaffs >= Data.GAFFS and bait_total() >= Data.BAIT_FILL - 1.0 and not manual):
		_start_dock_shore_leave()
		return
	if not hold.is_empty() and not _auction_resolving:
		# Unreachable as in game.py: a non-empty hold always opens the auction above.
		market_base = clampf(lerpf(market_base, 1.0, 0.3) + randf_range(-0.15, 0.15), 0.7, 1.3)
		_refresh_market_index()
		var total: int = 0
		for c in hold:
			total += int(c.sale_value() * market * randf_range(0.9, 1.1))
		crew.say("Auction: %d fish sold for %d yen, market x%.2f." % [hold.size(), total, market])
		hold.clear()
		cash += total
		earned += total
	elif manual:
		crew.say("Auction: nothing in the hold to sell.")
	var buy: float = minf(Data.ICE_CAP - ice, float(cash) / float(Data.ICE_PRICE))
	if buy >= 1.0:
		ice += buy
		cash -= int(buy * Data.ICE_PRICE)
		ice_warn = 0
		crew.say("Ice: loaded %d units for %d yen." % [int(buy), int(buy * Data.ICE_PRICE)])
	buy = minf(Data.FUEL_CAP - fuel, maxf(0.0, float(cash)) / float(Data.FUEL_PRICE))
	if buy >= 1.0:
		fuel += buy
		cash -= int(buy * Data.FUEL_PRICE)
		fuel_warn = 0
		crew.say("Fuel: took on %d litres for %d yen." % [int(buy), int(buy * Data.FUEL_PRICE)])
	if gaffs < Data.GAFFS and cash >= Data.GAFF_PRICE:
		var n: int = mini(Data.GAFFS - gaffs, cash / Data.GAFF_PRICE)
		gaffs += n
		cash -= n * Data.GAFF_PRICE
		crew.say("Gear: %d new gaff%s for %d yen." % [n, "" if n == 1 else "s", n * Data.GAFF_PRICE])
	var t: String = bait_sel
	var want: float = minf(Data.BAIT_FILL - bait_total(), maxf(0.0, float(cash)) / float(Data.BAITS[t]))
	if want >= 1.0:
		var have: float = bait[t]
		bait_fresh[t] = (have * bait_fresh[t] + want) / (have + want)
		bait[t] += want
		cash -= int(want * Data.BAITS[t])
		bait_warned = false
		crew.say("Bait: %d %s for %d yen." % [int(want), t, int(want * Data.BAITS[t])])
	if due > 0:
		var k: float = minf(1.0, float(cash) / float(due))
		var paid: int = 0
		for s in crew_list:
			var pay: int = int(s.owed * k)
			paid += pay
			s.owed = 0.0 if k >= 0.999 else s.owed - pay
			s.add_morale(0.12 if k >= 0.999 else -0.1)
		cash -= paid
		crew.say("Crew paid %d yen%s. Cash: %d yen." % [paid, "" if k >= 0.999 else " - SHORT, the rest is owed", cash])
	_start_dock_shore_leave()


# --- hiring ---

func _refresh_hire_candidates() -> void:
	var used: Array = []
	for s in sailors:
		used.append(s.name)
	hire_candidates = []
	var available: Array = []
	for nm in HIRE_NAMES:
		if not used.has(nm):
			available.append(nm)
	available.shuffle()
	for nm in available.slice(0, 4):
		var skill: float = randf_range(0.22, 0.78)
		hire_candidates.append({
			"name": nm, "skill": skill, "caution": randf_range(0.35, 0.85),
			"fee": int(3500 + skill * 4500.0), "wage": 2500,
		})


func hire_from_dock(candidate_index: int, stay_ashore: bool = false) -> bool:
	if not docked():
		crew.say("Dockmaster: Hiring is only available at the quay.")
		return false
	if not (candidate_index >= 0 and candidate_index < hire_candidates.size()):
		return false
	var candidate: Dictionary = hire_candidates[candidate_index]
	if cash < candidate["fee"]:
		crew.say("Dockmaster: Not enough cash. Recruitment costs %d yen." % candidate["fee"])
		return false
	for s in sailors:
		if s.name == candidate["name"]:
			_refresh_hire_candidates()
			return false
	cash -= candidate["fee"]
	var onboard_index: int = 0
	for other in sailors:
		if other.mode == Data.ABOARD:
			onboard_index += 1
	var spawn: Vector2 = Vector2(ship.markers["rest_spot"]) + EMBARK_OFFSETS[onboard_index % EMBARK_OFFSETS.size()]
	var sailor = load(SAILOR_SCRIPT).new(self, candidate["name"], Data.DECKHAND, spawn)
	sailor.skill = candidate["skill"]
	sailor.caution = candidate["caution"]
	sailor.wage = candidate["wage"]
	sailor.fatigue = randf_range(0.08, 0.28)
	sailor.morale = randf_range(0.58, 0.86)
	sailor.selected = false
	sailors.append(sailor)
	crew.status[sailor.name] = "aboard"
	if stay_ashore and not _send_sailor_ashore(sailor, true, false):
		# Roll back if shore leave became unavailable.
		sailors.erase(sailor)
		crew.status.erase(sailor.name)
		cash += candidate["fee"]
		return false
	hire_candidates.pop_at(candidate_index)
	if hire_candidates.is_empty():
		_refresh_hire_candidates()
	crew.say("Dockmaster: Hired %s for %d yen%s." %
			[sailor.name, candidate["fee"], " - staying ashore until recalled" if stay_ashore else " - added to the crew"])
	return true


# --- shore leave ---

func _send_sailor_ashore(sailor, keep_ashore: bool = false, announce: bool = true, automatic: bool = false) -> bool:
	## Transfer a sailor to shore leave. Only deckhands may be kept ashore permanently.
	if sailor == null or not sailors.has(sailor) or sailor.mode != Data.ABOARD:
		return false
	if sailor.role != Data.DECKHAND and not automatic:
		if announce:
			crew.say("Dockmaster: The captain and veteran return automatically on departure and cannot be kept ashore permanently.")
		return false
	if sailor.role != Data.DECKHAND and keep_ashore:
		return false
	if not docked():
		if announce:
			crew.say("Dockmaster: Shore leave is available only while alongside.")
		return false
	if sailor.ladder != null or sailor.mode != Data.ABOARD:
		return false
	if sailor == radio_operator:
		shore_radio_operator = sailor if not keep_ashore else null
		radio_operator = null
		radio_duty_active = false
	if sailor == helm_operator:
		helm_operator = null
	sailor._release()
	sailor.mode = Data.SHORE
	sailor.keep_ashore = keep_ashore
	sailor.level = Data.MAIN
	sailor.ladder = null
	sailor.has_target = false
	sailor.ordering = false
	sailor.path = []
	sailor.path_goal = null
	sailor.level_goal = null
	sailor.vel = Vector2.ZERO
	sailor.task = "shore"
	sailor.duty = ""
	sailor.working = false
	sailor.at_post = false
	sailor.at_engine = false
	sailor.rescue_target = null
	sailor.alert_target = null
	if sailor.selected:
		sailor.selected = false
		var fallback = _first_aboard(Data.CAPTAIN)
		if fallback == null:
			fallback = _first_aboard(-1)
		if fallback != null:
			fallback.selected = true
	crew.status[sailor.name] = "shore"
	if announce:
		crew.say("Dockmaster: %s has gone into town to recover." % sailor.name)
	return true


func _bring_sailor_aboard(sailor, announce: bool = true) -> bool:
	## Return a shore employee to a spaced start point on the main deck.
	if sailor == null or not sailors.has(sailor) or sailor.mode != Data.SHORE:
		return false
	if not docked():
		if announce:
			crew.say("Dockmaster: Bring crew aboard while alongside; set course to recall the automatic shore party.")
		return false
	var was_radio_operator: bool = sailor == shore_radio_operator
	sailor.mode = Data.ABOARD
	sailor.keep_ashore = false
	sailor.level = Data.MAIN
	sailor.ladder = null
	var onboard_index: int = 0
	for other in sailors:
		if other != sailor and other.mode == Data.ABOARD:
			onboard_index += 1
	sailor.pos = Vector2(ship.markers["rest_spot"]) + EMBARK_OFFSETS[onboard_index % EMBARK_OFFSETS.size()]
	sailor.vel = Vector2.ZERO
	sailor._release()
	sailor.task = "idle"
	sailor.duty = ""
	sailor.has_target = false
	sailor.ordering = false
	sailor.path = []
	sailor.path_goal = null
	sailor.level_goal = null
	sailor.think_t = 0.0
	crew.status[sailor.name] = "aboard"
	if was_radio_operator:
		# The radio is left out of the port, so the stored operator is only cleared here.
		shore_radio_operator = null
	if announce:
		crew.say("Dockmaster: %s is back aboard." % sailor.name)
	return true


func _shore_returning_crew() -> Array:
	## Shore crew who should be recalled; retained shore staff are excluded.
	var out: Array = []
	for s in sailors:
		if s.mode == Data.SHORE and not s.keep_ashore:
			out.append(s)
	return out


func _stop_shore_wait(message: String = "") -> bool:
	if not shore_wait_active:
		return false
	shore_wait_active = false
	var restore: int = shore_wait_previous_timescale
	timescale = restore if (restore == 1 or restore == 3 or restore == 6) else 1
	if message != "":
		crew.say(message)
	return true


func _start_dock_shore_leave() -> void:
	## At each settled dock, send the active crew ashore. Deckhands may stay there.
	if dock_shore_leave_started or not docked():
		return
	dock_shore_leave_started = true
	var op = radio_operator
	if op != null and op.mode == Data.ABOARD and not op.keep_ashore:
		shore_radio_operator = op
	radio_operator = null
	radio_duty_active = false
	var sent: int = 0
	for sailor in sailors.duplicate():
		if sailor.mode == Data.ABOARD and not sailor.keep_ashore:
			if _send_sailor_ashore(sailor, false, false, true):
				sent += 1
	if sent > 0:
		crew.say("Dockmaster: %d sailor%s ashore for medical care and leave." % [sent, "s" if sent != 1 else ""])


func _recall_shore_leave(departure: bool = false) -> void:
	## Recall automatic shore leave. Retained staff stay ashore.
	if departure:
		_stop_shore_wait("Dockmaster: Shore wait stopped; recalling the crew for departure.")
	var returned: Array = []
	for sailor in sailors.duplicate():
		if sailor.mode == Data.SHORE and not sailor.keep_ashore:
			if _bring_sailor_aboard(sailor, false):
				returned.append(sailor)
	if departure:
		dock_shore_leave_started = false
	var any_selected: bool = false
	for s in sailors:
		if s.selected and s.mode == Data.ABOARD:
			any_selected = true
	if not returned.is_empty() and not any_selected:
		var captain = _first_aboard(Data.CAPTAIN)
		if captain != null:
			captain.selected = true
	if not returned.is_empty():
		crew.say("Dockmaster: %d %s recalled from shore leave. All hands aboard." %
				[returned.size(), "crewman" if returned.size() == 1 else "crewmen"])


# --- hold, ice and stow ---

func stow(c, hatch_idx = null) -> bool:
	## Stow catch only through an open hold hatch; direct calls may omit hatch_idx.
	if hatch_idx != null and not ship.hatch_is_open("hold_%d" % (int(hatch_idx) + 1)):
		return false
	hold.append(c)
	if ice > 0.0:
		ice = maxf(0.0, ice - 0.8 * clampf((c.core - 1.0) / 16.0, 0.0, 1.5))
	return true


func _ice(dt: float) -> void:
	ice_trimmed_time = maxf(0.0, ice_trimmed_time - dt)
	var hold_water: float = clampf(ship.hold_flood, 0.0, 1.0)
	if ice > 0.0:
		var melt_factor: float = 0.68 if ice_trimmed_time > 0.0 else 1.0
		melt_factor *= 1.0 + 0.9 * hold_water
		ice = maxf(0.0, ice - (0.04 + 0.005 * hold.size()) * melt_factor * dt)
		var target_temp: float = 0.5 + 7.0 * hold_water
		var cool_tau: float = 60.0 if hold_water < 0.2 else 28.0
		hold_temp += (target_temp - hold_temp) * (1.0 - exp(-dt / cool_tau))
		if ice <= 0.0 and ice_warn < 2:
			ice_warn = 2
			crew.say("The ice has run out! The catch is warming in the hold.")
		elif ice > 0.0 and ice < 20.0 and ice_warn < 1:
			ice_warn = 1
			crew.say("Ice is running low. Better think about the harbour.")
	else:
		var target_warm: float = 16.0 + 5.0 * hold_water
		hold_temp += (target_warm - hold_temp) * (1.0 - exp(-dt / 300.0))


func catch_report_lines(limit: int = 4) -> Array:
	## Readable catch condition report for the hold.
	if hold.is_empty():
		return ["Trip catch report: no fish in the hold."]
	var avg: float = 0.0
	for c in hold:
		avg += c.quality
	avg /= hold.size()
	var grades: Dictionary = {}
	for fish in hold:
		grades[fish.grade()] = grades.get(fish.grade(), 0) + 1
	var storage: String = "iced" if (ice > 0.0 and hold_temp <= 5.0) else ("chilling" if ice > 0.0 else "warming")
	var reports: Array = ["Trip catch report: %d fish, average quality %d%% (%s grade); hold %.1f C, %s." %
			[hold.size(), int(round(avg * 100.0)), Data.grade_of(avg)[0], hold_temp, storage]]
	var count: int = maxi(0, limit)
	for i in range(mini(count, hold.size())):
		var fish = hold[i]
		var handling: String
		if fish.bled and fish.gutted:
			handling = "bled and dressed"
		elif fish.bled:
			handling = "bled, not dressed"
		elif fish.alive:
			handling = "alive / unprocessed"
		else:
			handling = "unbled"
		var fish_storage: String = "iced" if (ice > 0.0 and hold_temp <= 5.0) else ("cooling" if ice > 0.0 else "warming")
		reports.append("Catch report: %s - %s, quality %d%% (%s grade), core %.1f C, %s; deck exposure %.0f s." %
				[fish.name, handling, int(round(fish.quality * 100.0)), fish.grade(), fish.core, fish_storage, fish.deck_exposure])
	if hold.size() > count:
		var parts: Array = []
		for name_key in Data.GRADES:
			var gname: String = name_key[1]
			if grades.has(gname):
				parts.append("%d %s" % [grades[gname], gname])
		reports.append("Catch report: %d more fish; grade totals %s." % [hold.size() - count, ", ".join(PackedStringArray(parts))])
	return reports


# --- bait ---

func _fullest_bait() -> String:
	var best: String = ""
	for k in bait.keys():
		if best == "" or bait[k] > bait[best]:
			best = k
	return best


func take_bait() -> Array:
	## One unit of bait for a hook: the chosen kind, or the fullest box. [null, 0.0] is a bare hook.
	var t: String = bait_sel
	if bait[t] < 1.0:
		t = _fullest_bait()
	if bait[t] < 1.0:
		if not bait_warned:
			crew.say("Out of bait! The hooks go out bare.")
			bait_warned = true
		return [null, 0.0]
	bait[t] -= 1.0
	return [t, bait_fresh[t]]


func auto_bait() -> void:
	bait_sel = _fullest_bait()


func bait_total() -> float:
	var tot: float = 0.0
	for k in bait.keys():
		tot += bait[k]
	return tot


func cycle_bait() -> void:
	var keys: Array = Data.BAITS.keys()
	bait_sel = keys[(keys.find(bait_sel) + 1) % keys.size()]
	crew.say("Bait: %s (%d in the boxes, %d yen a hook)." % [bait_sel, int(bait[bait_sel]), Data.BAITS[bait_sel]])


# --- fuel and the market ---

func fuel_ok_for_trip() -> bool:
	var w = world
	var out: float = w.ship_pos.distance_to(w.fishing_ground()) / w.scale
	var home: float = w.fishing_ground().distance_to(Data.HARBOUR) / w.scale
	return fuel >= (out + home) * 0.024 * 1.3 + 60.0


func toggle_harness() -> void:
	harness = not harness
	crew.say("Captain: Harnesses on at the rail. Slower, but you stay aboard." if harness
			else "Captain: Harnesses off.")


func _refresh_market_index() -> float:
	market = storm_price_index(market_base, market_storm_surge)
	return market


func on_weather_transition(old_kind: String, new_kind: String) -> void:
	## Storm damage to landings raises the auction index temporarily.
	if new_kind == "storm" and old_kind != "storm":
		market_storm_surge = add_storm_surge(market_storm_surge, float(weather.wind))
		_refresh_market_index()
		record_log_entry("Market watch: storm disruption has reduced landings; fish prices spike to x%.2f." % market)


func _update_market_surge(dt: float) -> void:
	var step: float = maxf(0.0, dt)
	if market_storm_surge > 0.0 and step > 0.0:
		market_storm_surge = decay_storm_surge(market_storm_surge, step, Data.DAY_LEN)
		_refresh_market_index()
