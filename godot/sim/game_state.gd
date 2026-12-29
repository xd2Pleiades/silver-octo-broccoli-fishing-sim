extends RefCounted
## Shared state for the Game object. The chain is game_state -> game_shore -> game_engine
## -> game_deck -> game. Names follow fishing_sim/core/game.py. This file holds variables,
## simple getters, the notebook log and the flooding-model wrappers.

const LOG_LIMIT := 600
const ROLL_DEG_GAIN := 2.0
const DAVIT_LIFELINE_EDGE_RANGE := 190.0
const PATCH_SCRIPT := "res://sim/patch.gd"
const SAILOR_SCRIPT := "res://sim/sailor.gd"
const FLOODING_SCRIPT := "res://sim/flooding.gd"
const FOUNDER_RESERVE_FALLBACK := 0.22

## Untyped so later files can call methods defined further down the chain.
var me = self

# Other workers' objects (untyped on purpose).
var ship
var world
var crew
var line
var weather
var table
var sailors: Array = []
var hold: Array = []
var items: Array = []
var patches: Array = []
var splats: Array = []
var table_blood: float = 0.0

# Money and the auction market.
var cash: int = 25000
var earned: int = 0
var market: float = 1.0
var market_base: float = 1.0
var market_storm_surge: float = 0.0
var auction_active: bool = false
var auction_index: int = 0
var auction_session_sold: int = 0
var auction_session_total: int = 0
var auction_collector_present: bool = false
var _auction_resolving: bool = false
var auction_offers: Array = []
var hire_candidates: Array = []

# Dock, shore leave and the timescale used while waiting ashore.
var arrival_done: bool = true
var dock_t: float = 0.0
var dock_shore_leave_started: bool = false
var shore_radio_operator = null
var shore_wait_active: bool = false
var shore_wait_previous_timescale: int = 1
var timescale: int = 1

# Stations and the helm. The radio is left out of the port, so radio_operator stays null.
var helm_operator = null
var relief_helmsman = null
var _helm_previous_duty: String = ""
var captain_resting: bool = false
var captain_rest_elapsed: float = 0.0
var radio_operator = null
var radio_duty_active: bool = false
var helm_warned: bool = false
var no_helm_t: float = 0.0
var arrow_helm_warn_t: float = 0.0
var radio_message: String = ""
var radio_message_t: float = 0.0
var time_since_wave_msg: float = 99.0
var peek = null
var climb_used: bool = false
var hatch_flip: int = 0
var harness: bool = false
var rescue_engineer = null
var mob_rescue_mode: String = "idle"

# Engine room.
var engine_hold: float = 0.0
var engine_wait: float = 0.0
var engine_warned: bool = false
var _engine_on: bool = false
var engine_oil: float = 100.0
var cooling_intake: float = 100.0
var shaft_seal: float = 100.0
var engine_ok: bool = true
var engine_power: float = 1.0
var engine_runtime: float = 0.0
var engine_unattended_time: float = 0.0
var engine_unattended_warning_stage: int = 0
var engine_fault_count: int = 0
var engine_service_component = null
var engine_service_t: float = 0.0
var engine_condition_warnings: Array = []
var _engine_bilge_trip: bool = false
var engine_bail_t: float = 0.0
var hold_bail_t: float = 0.0
var hatch_ordered: Dictionary = {}        # hatch key -> true while it stands open on the player's order
var hatch_loose_t: Dictionary = {}        # hatch key -> seconds it has stood open with nobody on its ladder
var hatch_bail_t: float = 0.0
var engine_room_damage: float = 0.0

# The hold: flake ice, temperature and the trim timer.
var ice: float = Data.ICE_CAP
var hold_temp: float = 0.5
var ice_warn: int = 0
var ice_trimmed_time: float = 0.0

# Fuel, bait and gaffs.
var fuel: float = Data.FUEL_CAP
var fuel_warn: int = 0
var tow_t: float = 0.0
var bait: Dictionary = _table_of(0.0)
var bait_fresh: Dictionary = _table_of(1.0)
var bait_sel: String = "saury"
var bait_warned: bool = false
var gaffs: int = Data.GAFFS

# Ship motion and deck wetness.
var roll: float = 0.0
var roll_v: float = 0.0
var roll_rate_deg_s: float = 0.0
var _roll_deg_prev: float = 0.0
var slam_t: float = 0.0
var rock_ang: float = 0.0
var rock_shift: Vector2 = Vector2.ZERO
var smoke: Array = []
var smoke_t: float = 0.0
var flood_msg_t: float = 0.0
var _pump_warn_pump: bool = false

# Tow, anchor and sinking.
var tow_request_active: bool = false
var tow_retry_elapsed: float = 0.0
var tow_failed_call_count: int = 0
var adrift_elapsed: float = 0.0
var tow_transit_active: bool = false
var tow_transit_elapsed: float = 0.0
var tow_transit_target = null
var tow_transit_distance_start: float = 0.0
var tow_arrival_t: float = 0.0
var anchor_deployed: bool = false
var sinking_elapsed: float = 0.0
var abandon_ship_started: bool = false
var game_over: bool = false
var game_over_reason: String = ""

# Notebook log, bounded at LOG_LIMIT.
var log_entries: Array = []
var log_total: int = 0                    # entries ever written; the list itself drops its oldest

# Headcount.
var muster_active: bool = false
var muster_elapsed: float = 0.0
var muster_expected: Array = []
var muster_reports: Array = []
var muster_unavailable: Dictionary = {}

# Bucket line.
var bucket_chain_active: bool = false
var storm_rule: bool = false              # the bucket line is stood down until the sea eases
var bucket_chain_hands: Array = []
var bucket_work_t: float = 0.0
var bucket_log_t: float = 0.0

# Simple getters.

func engine_running() -> bool:
	return _engine_on


func engine_status() -> String:
	if not engine_ok:
		return "TRIPPED"
	return "RUNNING" if _engine_on else "STOPPED"


func selected():
	for s in sailors:
		if s.selected:
			return s
	return null


func roll_degrees() -> float:
	## Signed deck roll in degrees (+ = starboard down).
	return rad_to_deg(atan(roll)) * ROLL_DEG_GAIN


func eff_tilt() -> float:
	## How far the deck is heeled, from the roll and the pitch.
	return Vector2(roll, ship.slope.x * 0.6).length()


func record_log_entry(text: String) -> void:
	var raw: String = str(text).strip_edges()
	if raw.is_empty():
		return
	log_entries.append({"stamp": _clock_text(), "text": raw})
	log_total += 1
	var excess: int = log_entries.size() - LOG_LIMIT
	if excess > 0:
		log_entries = log_entries.slice(excess)


func _clock_text() -> String:
	if world == null:
		return "06:30"
	var h: float = world.hour()
	return "%02d:%02d" % [int(h), int(fposmod(h, 1.0) * 60.0)]


static func _table_of(v: float) -> Dictionary:
	var d: Dictionary = {}
	for k in Data.BAITS.keys():
		d[k] = v
	return d


# Flooding model wrappers. The class lives in flooding.gd (another worker). Until that
# file exists these return the no-foundering values, so the rest of the game still runs.

static func reserve_buoyancy(s) -> float:
	if not ResourceLoader.exists(FLOODING_SCRIPT):
		return 1.0
	return float(load(FLOODING_SCRIPT).reserve_buoyancy(s))


static func stability(s) -> float:
	if not ResourceLoader.exists(FLOODING_SCRIPT):
		return 1.0
	return float(load(FLOODING_SCRIPT).stability(s))


static func founder_reserve() -> float:
	if not ResourceLoader.exists(FLOODING_SCRIPT):
		return FOUNDER_RESERVE_FALLBACK
	return float(load(FLOODING_SCRIPT).FOUNDER_RESERVE)

var hauler_engine_warned: bool = false
