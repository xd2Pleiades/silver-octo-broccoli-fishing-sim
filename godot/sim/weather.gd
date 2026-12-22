class_name Weather
extends RefCounted
## Port of Weather (game.py 6904-7043), plus the almanac forecast functions it uses
## (fishing_sim/systems/almanac.py). Fronts roll through; wind drives sea state; the sky
## sets fog, rain, air temperature and bite modifier.
## Python `set` is `set_kind` here. Forecast RNG is a Godot RandomNumberGenerator seeded
## from the same date seed, so daily outlook values differ from Python (weights are copied).

#            cloud  rain  fog   wind  storm
const KINDS := {
	"clear": [0.08, 0.00, 0.00, 0.18, 0.0],
	"cloudy": [0.65, 0.00, 0.00, 0.34, 0.0],
	"fog": [0.80, 0.00, 0.85, 0.08, 0.0],
	"drizzle": [0.80, 0.30, 0.10, 0.36, 0.0],
	"rain": [0.92, 0.68, 0.05, 0.56, 0.0],
	"storm": [1.00, 1.00, 0.00, 0.95, 1.0],
}
const NAMES := {"clear": "Clear", "cloudy": "Overcast", "fog": "Fog", "drizzle": "Drizzle", "rain": "Rain", "storm": "Thunderstorm"}
const ORDER := ["clear", "cloudy", "fog", "drizzle", "rain", "storm"]
const SAYS := {
	"clear": "Captain: The sky's clearing.",
	"cloudy": "Captain: Cloud's building up from the west.",
	"fog": "Captain: Fog's coming down. Keep an eye out for the buoys.",
	"drizzle": "Captain: Drizzle. The deck will be slick.",
	"rain": "Captain: Rain's setting in. Mind your footing.",
	"storm": "Captain: Storm! Keep off the rails and lash down anything loose!",
}
const NEXT := {
	"clear": {"cloudy": 1.0, "fog": 0.25},
	"cloudy": {"clear": 0.7, "drizzle": 0.6, "fog": 0.2, "rain": 0.3},
	"fog": {"clear": 0.6, "cloudy": 0.8},
	"drizzle": {"cloudy": 0.6, "rain": 0.7, "clear": 0.2},
	"rain": {"drizzle": 0.7, "storm": 0.45, "cloudy": 0.4},
	"storm": {"rain": 1.0},
}

# Almanac data (Japan Meteorological Agency Hakodate normals, and the monthly regime weights).
const HAKODATE_MEAN_TEMP_C := [-2.4, -1.8, 1.9, 7.3, 12.3, 16.2, 20.3, 22.1, 18.8, 12.5, 6.0, -0.1]
const HAKODATE_PRECIP_MM := [77.4, 64.5, 64.1, 71.9, 88.9, 79.8, 123.6, 156.5, 150.5, 105.6, 110.8, 94.6]
const MONTH_WEATHER_WEIGHTS := {
	1: {"clear": 19, "cloudy": 23, "fog": 3, "drizzle": 7, "rain": 23, "storm": 25},
	2: {"clear": 20, "cloudy": 24, "fog": 3, "drizzle": 8, "rain": 22, "storm": 23},
	3: {"clear": 20, "cloudy": 27, "fog": 7, "drizzle": 16, "rain": 17, "storm": 13},
	4: {"clear": 20, "cloudy": 29, "fog": 8, "drizzle": 19, "rain": 15, "storm": 9},
	5: {"clear": 21, "cloudy": 28, "fog": 15, "drizzle": 16, "rain": 14, "storm": 6},
	6: {"clear": 18, "cloudy": 29, "fog": 20, "drizzle": 14, "rain": 14, "storm": 5},
	7: {"clear": 20, "cloudy": 25, "fog": 9, "drizzle": 12, "rain": 18, "storm": 16},
	8: {"clear": 18, "cloudy": 22, "fog": 7, "drizzle": 11, "rain": 18, "storm": 24},
	9: {"clear": 18, "cloudy": 20, "fog": 8, "drizzle": 11, "rain": 20, "storm": 23},
	10: {"clear": 21, "cloudy": 26, "fog": 7, "drizzle": 14, "rain": 18, "storm": 14},
	11: {"clear": 20, "cloudy": 26, "fog": 5, "drizzle": 14, "rain": 20, "storm": 15},
	12: {"clear": 20, "cloudy": 24, "fog": 4, "drizzle": 9, "rain": 19, "storm": 24},
}
const CONDITION_NAMES := {
	"clear": "Clear spells", "cloudy": "Overcast", "fog": "Coastal fog",
	"drizzle": "Drizzle", "rain": "Rain / squalls", "storm": "Gales / storm risk",
}
const WIND_RANGES := {
	"clear": [3, 12], "cloudy": [5, 16], "fog": [2, 10],
	"drizzle": [6, 17], "rain": [8, 23], "storm": [18, 38],
}

var g
var outlook_date: Dictionary = {}
var day_outlook: Dictionary = {}
var kind: String = "clear"
var cloud: float = 0.0
var rain: float = 0.0
var fog: float = 0.0
var wind: float = 0.0
var storm: float = 0.0
var wind_dir: float = 0.0
var hold: float = 0.0
var flash: float = 0.0
var bolt: Variant = null
var bolt_t: float = 0.0
var next_bolt: float = 0.0
var pending: Array = []      # [seconds_left, "flash" | "thunder"] pairs


func _init(p_g, start: Variant = null) -> void:
	g = p_g
	outlook_date = g.world.calendar_date()
	day_outlook = forecast_for_date(outlook_date)
	# Start in a climate-plausible regime for the campaign's date (1 April 1962).
	if start != null and KINDS.has(start):
		kind = String(start)
	else:
		kind = String(day_outlook["condition"])
	var k: Array = KINDS[kind]
	cloud = k[0]
	rain = k[1]
	fog = k[2]
	wind = k[3]
	storm = k[4]
	wind_dir = float(g.world.wave_direction)
	hold = randf_range(120.0, 220.0)
	flash = 0.0
	bolt = null
	bolt_t = 0.0
	next_bolt = randf_range(3.0, 8.0)
	pending = []


func forecast(days: int = 5) -> Array:
	return forecast_range(g.world.calendar_date(), days)


func pick_next() -> String:
	var hour: float = g.world.hour()
	var opts: Dictionary = (NEXT[kind] as Dictionary).duplicate()
	if opts.has("fog"):
		# fog forms in the small hours
		opts["fog"] = float(opts["fog"]) * (2.2 if (3.0 <= hour and hour < 9.0) else 0.5)
	# The dated outlook nudges the fast-moving local fronts toward the day's prevailing regime.
	var target: String = String(day_outlook["condition"])
	if opts.has(target):
		opts[target] = float(opts[target]) * 3.0
	if target == "storm" and opts.has("rain"):
		opts["rain"] = float(opts["rain"]) * 1.7
	elif (target == "rain" or target == "drizzle") and opts.has("storm"):
		opts["storm"] = float(opts["storm"]) * 0.7
	elif target == "fog" and opts.has("cloudy"):
		opts["cloudy"] = float(opts["cloudy"]) * 1.2
	return String(Data.choices(opts.keys(), opts.values()))


func set_kind(new_kind: String, say: bool = true) -> void:
	var previous: String = kind
	if new_kind != previous and say:
		g.crew.say(SAYS[new_kind])
	kind = new_kind
	if new_kind != previous and g.has_method("on_weather_transition"):
		g.on_weather_transition(previous, new_kind)
	if new_kind == "storm":
		hold = randf_range(70.0, 130.0)
	else:
		hold = randf_range(110.0, 250.0)


## W key: jump to the next kind of weather.
func cycle() -> void:
	var idx: int = ORDER.find(kind)
	set_kind(ORDER[(idx + 1) % ORDER.size()])
	hold = 240.0


func update(dt: float) -> void:
	var current_date: Dictionary = g.world.calendar_date()
	if current_date != outlook_date:
		outlook_date = current_date
		day_outlook = forecast_for_date(current_date)
	hold -= dt
	if hold <= 0.0:
		set_kind(pick_next())
	var tgt: Array = KINDS[kind]
	var k: float = 1.0 - exp(-0.10 * dt)
	var kw: float = 1.0 - exp(-0.16 * dt)
	cloud += (float(tgt[0]) - cloud) * k
	rain += (float(tgt[1]) - rain) * k
	fog += (float(tgt[2]) - fog) * k
	wind += (float(tgt[3]) - wind) * kw
	storm += (float(tgt[4]) - storm) * k
	var t: float = g.world.time
	# the wind veers slowly
	wind_dir += (sin(t * 0.013) + 0.6 * sin(t * 0.041 + 1.0)) * 0.01 * dt
	flash = maxf(0.0, flash - dt * 4.5)
	bolt_t = maxf(0.0, bolt_t - dt)
	# a second flicker, and the thunder that follows
	for i in range(pending.size() - 1, -1, -1):
		pending[i][0] = float(pending[i][0]) - dt
		if float(pending[i][0]) <= 0.0:
			var item: Array = pending.pop_at(i)
			var item_kind: String = item[1]
			if item_kind == "flash":
				flash = 0.85
			elif randf() < 0.3:
				g.crew.say("Thunder rolls across the water.")
	if storm > 0.5:
		next_bolt -= dt
		if next_bolt <= 0.0:
			strike()
			next_bolt = randf_range(2.5, 9.0)


func strike() -> void:
	flash = 1.0
	bolt_t = 0.22
	var x: float = randf_range(0.1, 0.9)
	var pts: Array = []
	for i in range(9):
		var jitter: float = randf_range(-0.04, 0.04) * (1.0 if i > 0 else 0.0)
		var y: float = 0.04 + 0.1 * float(i) * randf_range(0.8, 1.2)
		pts.append(Vector2(x + jitter, y))
		x += randf_range(-0.03, 0.03)
	bolt = pts
	if randf() < 0.6:
		pending.append([randf_range(0.08, 0.2), "flash"])
	pending.append([randf_range(0.6, 3.5), "thunder"])


# --- what the sky does to everything else
func bite_mod() -> float:
	return maxf(0.3, 1.0 + 0.3 * cloud * (1.0 - rain) + 0.2 * rain * (1.0 - storm) - 0.5 * storm)


func air_temp() -> float:
	# Coastal Hakodate analogue with small sky and diurnal adjustments.
	var day: Dictionary = g.world.calendar_date()
	var seasonal_mean: float = HAKODATE_MEAN_TEMP_C[int(day["month"]) - 1]
	var daylight: float = g.world.daylight()
	var diurnal: float = 2.2 * daylight * (1.0 - cloud) - 1.2 * rain - 1.0 * (1.0 - daylight)
	return seasonal_mean + diurnal


func visibility_km() -> float:
	return lerpf(10.0, 0.5, clampf(fog, 0.0, 1.0)) * (1.0 - 0.45 * rain)


func wind_kt() -> int:
	return World.py_round(wind * 45.0)


func wind_from() -> String:
	var a: float = wind_dir
	var bearing: float = fposmod(rad_to_deg(atan2(cos(a), -sin(a))) + 180.0, 360.0)
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(floor((bearing + 22.5) / 45.0)) % 8]


func label() -> String:
	return NAMES[kind]


func text() -> String:
	return "Weather: %s | wind %s %d kt | visibility %.1f km | air %dC   (W: change)" % [
		label(), wind_from(), wind_kt(), visibility_km(), World.py_round(air_temp())]


# --- almanac: date-seeded daily outlook (fishing_sim/systems/almanac.py)
static func forecast_for_date(day: Dictionary) -> Dictionary:
	var seed_value: int = (World.ordinal_of(day) * 1000003) ^ 0x19620401
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var month: int = int(day["month"])
	var weights: Dictionary = MONTH_WEATHER_WEIGHTS[month]
	var condition: String = _weighted_pick(rng, weights.keys(), weights.values())

	var mean_temp: float = HAKODATE_MEAN_TEMP_C[month - 1]
	var temp_anomaly: float = rng.randf_range(-3.5, 3.5)
	var mean_today: float = mean_temp + temp_anomaly
	var diurnal_range: float = {"clear": 7.0, "cloudy": 5.0, "fog": 3.0,
		"drizzle": 4.0, "rain": 4.0, "storm": 5.0}[condition]
	var low: int = World.py_round(mean_today - diurnal_range * 0.48)
	var high: int = World.py_round(mean_today + diurnal_range * 0.52)

	var wr: Array = WIND_RANGES[condition]
	var wind_min: int = wr[0]
	var wind_max: int = wr[1]
	if (month == 11 or month == 12 or month == 1 or month == 2 or month == 3) and (condition == "rain" or condition == "storm"):
		wind_max += 4
	var precip_sum: float = 0.0
	for p in HAKODATE_PRECIP_MM:
		precip_sum += p
	var precip_factor: float = HAKODATE_PRECIP_MM[month - 1] / (precip_sum / 12.0)
	var base_rain: int = {"clear": 8, "cloudy": 24, "fog": 12, "drizzle": 65, "rain": 88, "storm": 94}[condition]
	var rain_chance: int = int(maxf(2.0, minf(99.0, float(World.py_round(base_rain * (0.8 + 0.2 * precip_factor))))))
	var sea_base: float = {"clear": 0.20, "cloudy": 0.34, "fog": 0.22,
		"drizzle": 0.38, "rain": 0.55, "storm": 0.86}[condition]
	var sea_state: float = maxf(0.05, minf(1.0, sea_base + float(wind_max - 12) / 100.0 + rng.randf_range(-0.06, 0.06)))
	return {
		"day": day,
		"condition": condition,
		"temp_low_c": low,
		"temp_high_c": high,
		"wind_min_kt": wind_min,
		"wind_max_kt": wind_max,
		"rain_chance_pct": rain_chance,
		"sea_state": snappedf(sea_state, 0.01),
		"confidence_pct": 75,
	}


static func forecast_range(start_day: Dictionary, count: int = 5) -> Array:
	var n: int = clampi(count, 1, 10)
	var results: Array = []
	for i in range(n):
		var item: Dictionary = forecast_for_date(World.add_days(start_day, i))
		item["confidence_pct"] = maxi(45, 84 - 7 * i)
		results.append(item)
	return results


static func _weighted_pick(rng: RandomNumberGenerator, items: Array, weights: Array) -> String:
	## random.choices(items, weights=weights, k=1)[0] using the seeded generator.
	var total: float = 0.0
	for w in weights:
		total += float(w)
	var r: float = rng.randf() * total
	for i in range(items.size()):
		r -= float(weights[i])
		if r <= 0.0:
			return String(items[i])
	return String(items[-1])
