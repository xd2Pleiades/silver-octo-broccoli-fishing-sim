class_name HullWaveInteraction
extends RefCounted
## Detect waves reaching the rails of a hull riding a procedural sea. Port of class
## HullWaveInteraction in fishing_sim/systems/sea_interaction.py (lines 1-188, without RippleSystem).
## The sea is a Callable(Vector2) -> float in world coordinates. update() returns an Array of strike
## Dictionaries with keys: zone, kind ("slap" or "overtop"), energy, local_x, local_y, nx, ny.

const HEAVE_WN := 1.55    # rad/s natural responses
const PITCH_WN := 1.25
const ROLL_WN := 1.05
const FOLLOW := 0.92      # fraction of the wave slope the hull is trying to take
const SLAP_FRACTION := 0.52   # fraction of freeboard where a crest starts to slap the side
# (zone, local x as a fraction of length, local y as a fraction of half-beam, base freeboard px)
const POINTS = [
	["bow", 0.47, 0.0, 129.0],
	["stern", -0.485, 0.0, 84.0],
	["port", 0.22, -1.0, 126.0],
	["port", -0.22, -1.0, 99.0],
	["stbd", 0.22, 1.0, 126.0],
	["stbd", -0.22, 1.0, 99.0],
]
# outward hull normal per zone, in deck coordinates
const NORMALS = {
	"bow": [1.0, 0.0],
	"stern": [-1.0, 0.0],
	"port": [0.0, -1.0],
	"stbd": [0.0, 1.0],
}

var length: float = 1100.0
var beam: float = 280.0
# response states: [value, rate] for heave (px), pitch (px/px), roll (px/px)
var _h: Array = [0.0, 0.0]
var _p: Array = [0.0, 0.0]
var _r: Array = [0.0, 0.0]
var _primed: bool = false
var _rel_prev: Dictionary = {}     # point index -> last relative sea height
var _cooldown: Dictionary = {}     # "zone:kind" or "any:overtop" -> seconds left
var rel: Dictionary = {}           # point index -> sea relative to the hull's rail datum
var immersion: Dictionary = {"bow": 0.0, "stern": 0.0, "port": 0.0, "stbd": 0.0}
var strikes_total: int = 0
var overtops_total: int = 0


func _init(p_length: float = 1100.0, p_beam: float = 280.0) -> void:
	length = float(p_length)
	beam = float(p_beam)


func heave() -> float:
	return _h[0]


func heave_rate() -> float:
	return _h[1]


func reset() -> void:
	_primed = false
	_rel_prev.clear()
	_cooldown.clear()
	_h = [0.0, 0.0]
	_p = [0.0, 0.0]
	_r = [0.0, 0.0]


static func _respond(state: Array, target: float, wn: float, dt: float) -> void:
	# Sub-step so a long frame cannot destabilise the integrator.
	var steps: int = maxi(1, int(ceil(dt * wn / 0.12)))
	var h: float = dt / float(steps)
	for _i in range(steps):
		var acc: float = wn * wn * (target - float(state[0])) - 2.0 * wn * float(state[1])
		state[1] = float(state[1]) + acc * h
		state[0] = float(state[0]) + float(state[1]) * h


static func _deck_to_world(ship_x: float, ship_y: float, c: float, s: float, lx: float, ly: float) -> Vector2:
	return Vector2(ship_x + lx * c - ly * s, ship_y + lx * s + ly * c)


func _cd(zone: String, kind: String) -> float:
	return float(_cooldown.get(zone + ":" + kind, 0.0))


func update(dt: float, ship_position: Vector2, heading: float, wave_height: Callable,
		freeboard_factor: float = 1.0, list_bias: float = 0.0) -> Array:
	## Advance one step and return the strikes that began during it.
	## list_bias is the normalized static list (+ starboard down): it drops the low rail's
	## freeboard and lifts the high one.
	dt = float(dt)
	if dt < 1e-4:
		return []
	var sx: float = ship_position.x
	var sy: float = ship_position.y
	var L: float = length
	var half_b: float = beam * 0.5
	var c: float = cos(heading)
	var s_: float = sin(heading)
	# Sea under the hull and its local slopes (same stencil the deck-slope uses).
	var sa: float = L * 0.28
	var h_c: float = wave_height.call(Vector2(sx, sy))
	var h_bow: float = wave_height.call(Vector2(sx + c * sa, sy + s_ * sa))
	var h_stern: float = wave_height.call(Vector2(sx - c * sa, sy - s_ * sa))
	var h_stbd: float = wave_height.call(Vector2(sx - s_ * half_b, sy + c * half_b))
	var h_port: float = wave_height.call(Vector2(sx + s_ * half_b, sy - c * half_b))
	var mean: float = (h_c + 0.25 * (h_bow + h_stern + h_stbd + h_port)) / 2.0
	var grad_x: float = (h_bow - h_stern) / (2.0 * sa) * FOLLOW
	var grad_y: float = (h_stbd - h_port) / (2.0 * half_b) * FOLLOW
	if not _primed:
		_h[0] = mean
		_p[0] = grad_x
		_r[0] = grad_y
		_primed = true
	_respond(_h, mean, HEAVE_WN, dt)
	_respond(_p, grad_x, PITCH_WN, dt)
	_respond(_r, grad_y, ROLL_WN, dt)

	for k in _cooldown.keys():
		_cooldown[k] = maxf(0.0, float(_cooldown[k]) - dt)

	var strikes: Array = []
	var worst: Dictionary = {"bow": 0.0, "stern": 0.0, "port": 0.0, "stbd": 0.0}
	for idx in range(POINTS.size()):
		var pt: Array = POINTS[idx]
		var zone: String = pt[0]
		var lx: float = float(pt[1]) * L
		var ly: float = float(pt[2]) * half_b
		var base_fb: float = float(pt[3])
		var nx: float = NORMALS[zone][0]
		var ny: float = NORMALS[zone][1]
		# Sample just outside the rail so the water we compare is the water touching the hull.
		var wxy: Vector2 = _deck_to_world(sx, sy, c, s_, lx + nx * 8.0, ly + ny * 8.0)
		var sea: float = wave_height.call(wxy)
		var rel_v: float = sea - (_h[0] + _p[0] * lx + _r[0] * ly)
		var fb: float = base_fb * clampf(freeboard_factor, 0.25, 1.0)
		if zone == "stbd":
			fb *= clampf(1.0 - 0.85 * list_bias, 0.35, 1.25)
		elif zone == "port":
			fb *= clampf(1.0 + 0.85 * list_bias, 0.35, 1.25)
		var prev: float = float(_rel_prev.get(idx, rel_v))
		var vel: float = (rel_v - prev) / dt
		_rel_prev[idx] = rel_v
		rel[idx] = rel_v
		worst[zone] = maxf(float(worst[zone]), clampf((rel_v - fb) / maxf(1.0, fb), 0.0, 1.0))
		var ratio: float = rel_v / maxf(1.0, fb)
		# Edge-triggered overtopping: the crest has to *arrive* at the rail.
		if rel_v > fb and prev <= fb and _cd(zone, "overtop") <= 0.0 and _cd("any", "overtop") <= 0.0:
			var energy: float = clampf(0.35 + (rel_v - fb) / (0.7 * fb) + maxf(0.0, vel) / (2.4 * fb), 0.35, 1.0)
			strikes.append({"zone": zone, "kind": "overtop", "energy": energy, "local_x": lx, "local_y": ly, "nx": nx, "ny": ny})
			_cooldown[zone + ":overtop"] = 3.5
			_cooldown["any:overtop"] = 1.1     # one sea does not board four rails at once
			_cooldown[zone + ":slap"] = 0.9
			overtops_total += 1
		elif ratio > SLAP_FRACTION and vel > 0.0 and rel_v <= fb and _cd(zone, "slap") <= 0.0:
			var slap_energy: float = clampf(0.18 + 0.55 * (ratio - SLAP_FRACTION) / (1.0 - SLAP_FRACTION)
					+ vel / (3.0 * fb), 0.12, 0.85)
			strikes.append({"zone": zone, "kind": "slap", "energy": slap_energy, "local_x": lx, "local_y": ly, "nx": nx, "ny": ny})
			_cooldown[zone + ":slap"] = 0.8 + 0.5 * (1.0 - slap_energy)
	immersion = worst
	strikes_total += strikes.size()
	return strikes
