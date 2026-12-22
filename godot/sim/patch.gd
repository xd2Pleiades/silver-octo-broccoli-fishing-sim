class_name Patch
## Something slippery on the deck. Slime comes off the hauled line; blood comes from the cutting table.
## Port of class Patch in game.py (draw excluded). A negative p_radius means "use the default" (Python None).

var pos: Vector2
var kind: String
var radius: float
var grip: float
var life: float
var age := 0.0
var cleaning := 0.0
var claimed_by = null
var shape := PackedVector2Array()


func _init(p_pos: Vector2, p_kind: String = "slime", p_radius: float = -1.0) -> void:
	pos = p_pos
	kind = p_kind
	if p_radius >= 0.0:
		radius = p_radius
	else:
		radius = randf_range(55.0, 85.0) if kind == "slime" else randf_range(22.0, 38.0)
	grip = 0.15 if kind == "slime" else 0.4
	life = 150.0 if kind == "slime" else 260.0
	for i in 14:
		shape.append(Vector2(1.0, 0.0).rotated(TAU * i / 14.0) * radius * randf_range(0.78, 1.05))


func free_for(s) -> bool:
	return claimed_by == null or is_same(claimed_by, s) or claimed_by.mode != Data.ABOARD


func update(dt: float) -> void:
	age += dt
