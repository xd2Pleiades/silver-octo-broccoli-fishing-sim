class_name Catch
## One fish on its way from the hook to the auction. Quality (0..1) is what the buyers pay for.
## Port of class Catch in fishing_sim/core/game.py.

var name: String
var value: float
var quality: float
var core := 17.0                      # core temperature, deg C
var bled := false
var gutted := false
var sliced := false
var alive := true                     # landed fish remain lively until the first bleed cut
var deck_exposure := 0.0
var rough_handling := 0.0
var claimed_by = null                 # the sailor cutting it


func _init(p_name: String, p_value: float, p_quality: float = 1.0) -> void:
	name = p_name
	value = p_value
	quality = p_quality


static func landed(p_name: String, p_value: float, hooked_for: float, fought: float = 0.0, rough: float = 0.0, gaffed: float = 0.0, no_gaff: bool = false) -> Catch:
	## A fish that fought on the hook for a long time comes aboard already stressed. A long fight at the winch
	## costs more, and more again if the brake was handled badly (rough = share of the fight spent too slack or too tight).
	var q: float = 1.0 - 0.3 * clampf(hooked_for / 600.0, 0.0, 1.0) - 0.18 * clampf(fought / 45.0, 0.0, 1.0) - 0.12 * clampf(rough, 0.0, 1.0)
	q -= 0.06 * clampf(gaffed / 15.0, 0.0, 1.0) + (0.05 if no_gaff else 0.0)       # a long struggle at the rail bruises the flesh
	return Catch.new(p_name, p_value, q - randf_range(0.0, 0.04))


func tick(dt: float, env: float, cooling: bool, in_hold: bool = false, on_deck: bool = false) -> void:
	## Core temperature follows its surroundings; warmth, blood, rough handling and deck exposure reduce value.
	var tau: float
	if cooling:
		tau = 90.0 if gutted else 420.0
	else:
		tau = 250.0 if in_hold else (450.0 if gutted else 600.0)
	core += (env - core) * (1.0 - exp(-dt / tau))
	var rate: float = 0.00003 * pow(2.0, core / 4.0)
	if not bled:
		rate += 0.001                 # lactic acid and stress hormones souring the meat
	if not gutted:
		rate *= 1.6                   # gut bacteria
	if on_deck:
		deck_exposure += dt
		# Extra loss is modest at first, but living/unprocessed fish worsen if left out.
		rate += 0.00012
		if alive:
			rate += 0.00018
		if deck_exposure > 45.0:
			rate += minf(0.00030, (deck_exposure - 45.0) * 0.0000015)
	quality = maxf(0.0, quality - rate * dt)


func damage_from_handling(amount: float) -> float:
	## Apply a bounded quality hit from impact or rough handling; return the actual loss.
	var loss: float = clampf(float(amount), 0.0, 0.08)
	var old: float = quality
	quality = maxf(0.0, quality - loss)
	rough_handling = minf(1.0, rough_handling + loss * 2.0)
	return old - quality


func grade() -> String:
	return Data.grade_of(quality)[0]


func sale_value() -> float:
	return value * Data.grade_of(quality)[1] * (1.0 if bled else 0.85) * (1.0 if gutted else 0.8)
