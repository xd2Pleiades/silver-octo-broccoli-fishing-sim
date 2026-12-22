class_name WaveField
extends RefCounted
## Port of WaveField (game.py 603-639): four summed sine swells.

# (wavelength, amplitude, direction offset rad, phase rad)
const COMPONENTS := [
	[1600.0, 46.0, 0.0, 0.0],
	[900.0, 26.0, 0.5, 1.7],
	[520.0, 14.0, -0.8, 4.1],
	[300.0, 7.0, 1.7, 2.6],
]
const G := 200.0

var scale: float = 3.0
var strength: float = 0.4
var base_angle: float = 2.2
var time: float = 0.0


func _init(p_scale: float = 3.0) -> void:
	scale = p_scale


func count() -> int:
	return COMPONENTS.size()


func wavelength(i: int) -> float:
	return float(COMPONENTS[i][0]) * scale


func k(i: int) -> float:
	return TAU / wavelength(i)


func omega(i: int) -> float:
	return sqrt(G * k(i))


func amp(i: int) -> float:
	return float(COMPONENTS[i][1]) * scale * strength


func dir(i: int) -> Vector2:
	return Vector2.RIGHT.rotated(base_angle + float(COMPONENTS[i][2]))


func phase(i: int) -> float:
	return float(COMPONENTS[i][3])


func height(p: Vector2) -> float:
	var h: float = 0.0
	for i in range(count()):
		h += amp(i) * sin(k(i) * dir(i).dot(p) - omega(i) * time + phase(i))
	return h
