class_name Gear
## Gear wear, snag and loading rules. Port of fishing_sim/systems/gear_handling.py.
## Static only: no state. Argument order matches the Python functions.

const ROLLER_WORKING := "working"
const ROLLER_BYPASSED := "bypassed"
const ROLLER_JAMMED := "jammed"


static func roller_friction_multiplier(state: String) -> float:
	## Relative mainline chafe while gear passes the stern roller/bulwark.
	if state == ROLLER_BYPASSED:
		return 5.0
	if state == ROLLER_JAMMED:
		return 8.0
	return 1.0


static func line_wear_per_second(load: float, roller_state: String) -> float:
	## Persistent mainline condition loss per second, scaled by line load.
	var l: float = clampf(float(load), 0.0, 1.8)
	return (0.0025 + 0.0040 * l) * roller_friction_multiplier(roller_state)


static func roller_snag_rate(load: float, roller_state: String, roller_condition: float = 100.0) -> float:
	## Accumulation rate toward a short snag (meter units per simulation-second).
	var l: float = clampf(float(load), 0.0, 1.8)
	var condition: float = clampf(float(roller_condition), 0.0, 100.0) / 100.0
	if roller_state == ROLLER_BYPASSED:
		return 0.055 + 0.035 * l
	if roller_state == ROLLER_JAMMED:
		return 0.10 + 0.045 * l
	# A well-maintained working roller almost never snags; a worn roller becomes risky.
	return 0.003 + 0.035 * pow(1.0 - condition, 1.6) * (0.4 + l)


static func calculate_hauler_slip(load: float, engine_power: float, working_hands: float, drum_condition: float = 100.0) -> float:
	## 0..1 friction-drum slip from excessive line load / weak drive. A smooth ramp, not a stop.
	var l: float = clampf(float(load), 0.0, 1.8)
	var ep: float = clampf(float(engine_power), 0.0, 1.0)
	var hands: float = clampf(float(working_hands), 0.0, 2.0)
	var condition: float = clampf(float(drum_condition), 0.0, 100.0) / 100.0
	var capacity: float = 0.28 + 0.58 * ep + 0.095 * hands + 0.17 * condition
	return clampf((l - capacity) / 0.72, 0.0, 1.0)
