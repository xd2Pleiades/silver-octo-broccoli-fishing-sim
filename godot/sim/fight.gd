class_name Fight
## A big fish alongside, fighting the hauler. Line tension runs 0..1.3 and the green band is the safe one.
## Port of class Fight in fishing_sim/core/game.py. The fish pulls (in surges and the odd hard run), the swell
## heaves the ship, and the brake sets how much the winch resists. Too slack and the fish throws the hook; too
## tight and the snood parts, or the whole mainline if it is held there. Fish tire fastest while the tension
## sits in the band. The crew work the brake on their own (a skilled hand holds it steadier); Z and X take over.

const LO := 0.35
const HI := 0.80

var hook: Dictionary
var name: String
var strength: float
var stamina := 1.0
var time := 0.0
var rough := 0.0
var tension := 0.45
var seen := 0.45
var drag := 0.5
var slack_t := 0.0
var strain_t := 0.0
var over_t := 0.0
var phase := 0.0
var run_t := 0.0
var run_left := 0.0
var run_f := 1.0
var manual := false


func _init(p_hook: Dictionary) -> void:
	hook = p_hook
	name = hook["name"]
	strength = Data.SPECIES.get(name, 0.5)
	phase = randf_range(0.0, TAU)
	run_t = randf_range(2.0, 4.0)


func pull() -> float:
	var wob: float = 0.78 + 0.22 * sin(time * (1.3 + strength) + phase)
	return strength * (0.45 + 0.35 * stamina) * wob * run_f


func update(dt: float, w, skill: float, keys: Dictionary, pull_load: float = 0.0):
	## Returns null while the fight goes on, or "tired" / "escaped" / "snood" / "parted".
	## pull_load is how taut the physical line is at the winch: a ship steaming away from a fish loads the brake.
	time += dt
	if run_left > 0.0:
		run_left -= dt
	else:
		run_t -= dt
		if run_t <= 0.0:
			run_left = randf_range(0.9, 1.6)
			run_t = randf_range(3.0, 6.0)
	run_f = lerpf(run_f, 1.8 if run_left > 0.0 else 1.0, 1.0 - exp(-6.0 * dt))
	var up: bool = keys.get("x", false)
	var down: bool = keys.get("z", false)
	manual = bool(up or down or keys.get("space", false))
	if keys.get("space", false):
		drag = minf(1.0, drag + 0.65 * dt)           # hold SPACE to work the brake
	elif up:
		drag = minf(1.0, drag + 0.9 * dt)
	elif down:
		drag = maxf(0.0, drag - 0.9 * dt)
	else:                                              # the crewman on the brake: he feels the line a moment late
		seen = lerpf(seen, tension, 1.0 - exp(-dt / (0.2 + 0.9 * (1.0 - skill))))
		drag += (0.58 - seen) * (0.9 + 0.6 * skill) * dt + randfn(0.0, 0.45 * (1.0 - skill)) * sqrt(dt)
		drag = clampf(drag, 0.0, 1.0)
	var surge: float = 0.40 * w.waves.strength * sin(w.time * 1.9 + phase)          # the ship heaving on the swell
	var target: float = (0.60 * pull() + 0.50 * drag + surge + 0.14 * (pull_load - 0.4)
		+ 0.25 * pull_load * clampf(w.speed / w.max_speed, 0.0, 1.0))
	tension = clampf(lerpf(tension, target, 1.0 - exp(-4.0 * dt)), 0.0, 1.3)
	var t: float = tension
	slack_t = slack_t + dt if t < 0.28 else maxf(0.0, slack_t - 0.8 * dt)
	strain_t = strain_t + dt if t > 0.92 else maxf(0.0, strain_t - 0.6 * dt)
	over_t = over_t + dt if t > 1.2 else maxf(0.0, over_t - dt)
	if t > 0.88 or t < 0.25:
		rough += dt
	var zone: float = 1.0 if (LO <= t and t <= HI) else (1.35 if t > HI else 0.3)
	stamina -= 0.07 * zone / (0.4 + strength) * dt
	if over_t > 0.8:
		return "parted"
	if strain_t > 1.3:
		return "snood"
	if slack_t > 2.2:
		return "escaped"
	if stamina <= 0.12:
		return "tired"
	return null
