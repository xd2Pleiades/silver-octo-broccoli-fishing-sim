class_name FloodingModel
extends RefCounted
## Compartment water with feedback. Port of FloodingModel and FloodReport in
## fishing_sim/systems/sea_interaction.py (lines 310-459). All functions are static and act on a
## Ship `s`, which must carry: flood, engine_flood, hold_flood, list_lat, list_trim,
## freeboard_factor, pump_flow, flood_net, flood_state, flood_taking_t, flood_calm_t.
## The report is a Dictionary with keys: state, changed, net_rate, pump_flow, reserve, list_degrees.

const DECK_W := 0.30         # contribution of each space to lost buoyancy
const ENGINE_W := 0.40
const HOLD_W := 0.30
const FOUNDER_RESERVE := 0.22
const LIST_CRITICAL := 0.40  # normalized; about 18 degrees
const DEGREES_PER_LIST := 45.0
const PUMP_ENGINE_RATE := 0.0050   # engine-room bilge per second at full power
const PUMP_HOLD_RATE := 0.0022     # leftover suction spills to the ice hold
const STATES = ["NORMAL", "TAKING_ON_WATER", "FLOODED", "CRITICAL"]
const CALM_STEP := 5.0


static func attach(s) -> void:
	## Create the model-owned fields with defaults where the ship does not already have them.
	var defaults := {"flood": 0.0, "engine_flood": 0.0, "hold_flood": 0.0, "list_lat": 0.0, "list_trim": 0.0,
			"freeboard_factor": 1.0, "pump_flow": 0.0, "flood_net": 0.0,
			"flood_state": "NORMAL", "flood_taking_t": 0.0, "flood_calm_t": 0.0}
	for name in defaults.keys():
		if s.get(name) == null:
			s.set(name, defaults[name])


static func _report(state: String, changed: bool, net_rate: float, pump_flow: float, reserve: float,
		list_degrees: float) -> Dictionary:
	return {"state": state, "changed": changed, "net_rate": net_rate, "pump_flow": pump_flow,
			"reserve": reserve, "list_degrees": list_degrees}


# -- derived quantities -----------------------------------------------------------------------

static func water_load(s) -> float:
	return DECK_W * float(s.flood) + ENGINE_W * float(s.engine_flood) + HOLD_W * float(s.hold_flood)


static func reserve_buoyancy(s) -> float:
	return clampf(1.0 - water_load(s), 0.0, 1.0)


static func freeboard_factor_for(s) -> float:
	return clampf(1.0 - 0.55 * water_load(s), 0.35, 1.0)


static func stability(s) -> float:
	## Righting stiffness 1 -> 0.3: loose deck water costs most, baffled hold water least.
	var fsm: float = 0.62 * float(s.flood) + 0.24 * float(s.engine_flood) + 0.08 * float(s.hold_flood)
	return clampf(1.0 - fsm, 0.30, 1.0)


static func list_for(s) -> float:
	return clampf(float(s.list_lat) * (0.50 * float(s.flood) + 0.10 * float(s.engine_flood)), -0.60, 0.60)


# -- events -------------------------------------------------------------------------------------

static func boarded(s, side: String, intensity: float) -> float:
	## Green water arrives; returns the volume added to the deck.
	attach(s)
	intensity = clampf(intensity, 0.0, 1.0)
	var added: float = (0.15 + 0.11 * intensity) * intensity * (1.0 + 0.7 * (1.0 - float(s.freeboard_factor)))
	s.flood = minf(1.0, float(s.flood) + added)
	var sgn := 0.0
	if side == "stbd":
		sgn = 1.0
	elif side == "port":
		sgn = -1.0
	s.list_lat = clampf(float(s.list_lat) + sgn * 0.55 * intensity, -1.0, 1.0)
	return added


# -- step ---------------------------------------------------------------------------------------

static func step(s, dt: float, sea: float, slope_y: float, engine_hatch_open: bool,
		open_hold_hatches: int, pump_power: float, immersion: float = 0.0) -> Dictionary:
	attach(s)
	dt = maxf(0.0, dt)
	if dt <= 0.0:
		return _report(s.flood_state, false, float(s.flood_net), float(s.pump_flow),
				reserve_buoyancy(s), float(s.list_trim) * DEGREES_PER_LIST)
	sea = clampf(sea, 0.0, 1.5)
	var before: float = water_load(s)
	var ff: float = freeboard_factor_for(s)
	s.freeboard_factor = ff

	# Free surface: deck water runs to the low side, and a list makes the low side lower still.
	var pull: float = clampf(5.0 * (slope_y + 1.0 * float(s.list_trim)), -1.0, 1.0)
	s.list_lat = float(s.list_lat) + (pull - float(s.list_lat)) * (1.0 - exp(-dt / 5.0))
	s.list_lat = clampf(float(s.list_lat), -1.0, 1.0)
	s.list_trim = list_for(s)

	# Scuppers: head-driven drainage, choked as the hull settles; a rail awash lets the sea back in.
	var drain: float = (0.010 + 0.016 * sqrt(maxf(float(s.flood), 0.0)) + 0.020 * absf(slope_y)) * ff * ff
	var backflow := 0.0
	if ff < 0.72:
		backflow += 0.006 * sea * (0.72 - ff) / 0.72
	backflow += 0.004 * sea * clampf(absf(float(s.list_trim)) - 0.15, 0.0, 1.0)
	backflow += 0.010 * clampf(immersion, 0.0, 1.0)
	s.flood = clampf(float(s.flood) - drain * dt + backflow * dt, 0.0, 1.0)

	# Closed covers still weep when they lie under deep deck water.
	var weep: float = 0.0012 * maxf(0.0, float(s.flood) - 0.45)
	s.engine_flood = clampf(float(s.engine_flood) + weep * dt * (1.0 if not engine_hatch_open else 0.0), 0.0, 1.0)
	s.hold_flood = clampf(float(s.hold_flood) + weep * 0.6 * dt * (1.0 if open_hold_hatches == 0 else 0.0), 0.0, 1.0)

	# Bilge pump: engine-powered; it clears the engine bilge first and spills spare suction to the hold.
	pump_power = clampf(pump_power, 0.0, 1.0)
	var cap: float = pump_power * PUMP_ENGINE_RATE * dt
	var take: float = minf(float(s.engine_flood), cap)
	s.engine_flood = float(s.engine_flood) - take
	var spare: float = cap - take
	var hold_take: float = minf(float(s.hold_flood), spare * (PUMP_HOLD_RATE / PUMP_ENGINE_RATE))
	s.hold_flood = float(s.hold_flood) - hold_take
	s.pump_flow = (take + hold_take) / dt

	# Smoothed net trend for readouts and the state machine (positive = gaining water).
	var raw: float = (water_load(s) - before) / dt
	s.flood_net = float(s.flood_net) + (raw - float(s.flood_net)) * (1.0 - exp(-dt / 3.0))

	var worst_low: float = maxf(float(s.engine_flood), float(s.hold_flood))
	var reserve: float = reserve_buoyancy(s)
	if float(s.flood_net) > 0.0004 or worst_low > 0.12 or float(s.flood) > 0.35:
		s.flood_taking_t = float(s.flood_taking_t) + dt
	else:
		s.flood_taking_t = maxf(0.0, float(s.flood_taking_t) - 2.0 * dt)
	var new_state: String
	if reserve <= FOUNDER_RESERVE + 0.12 or worst_low > 0.90 or absf(float(s.list_trim)) > LIST_CRITICAL:
		new_state = "CRITICAL"
	elif worst_low > 0.55 or float(s.flood) > 0.60 or absf(float(s.list_trim)) > 0.22:
		new_state = "FLOODED"
	elif float(s.flood_taking_t) > 6.0:
		new_state = "TAKING_ON_WATER"
	else:
		new_state = "NORMAL"
	# Warnings escalate at once but clear one level per CALM_STEP seconds of improvement.
	var old_i: int = STATES.find(s.flood_state)
	var new_i: int = STATES.find(new_state)
	if new_i < old_i:
		s.flood_calm_t = float(s.flood_calm_t) + dt
		if float(s.flood_calm_t) >= CALM_STEP:
			s.flood_calm_t = 0.0
			new_state = STATES[old_i - 1]
		else:
			new_state = s.flood_state
	else:
		s.flood_calm_t = 0.0
	var changed: bool = new_state != s.flood_state
	s.flood_state = new_state
	return _report(new_state, changed, float(s.flood_net), float(s.pump_flow), reserve,
			float(s.list_trim) * DEGREES_PER_LIST)
