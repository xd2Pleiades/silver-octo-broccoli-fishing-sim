class_name FishItem
## A fish lying on the deck, waiting to be picked up. Port of class FishItem in game.py (draw excluded).

var pos: Vector2
var fish: Catch
var claimed_by = null
var angle := 0.0
var thrash_timer := 0.0
var thrash_anim := 0.0
var thrash_count := 0


func _init(p_pos: Vector2, p_fish: Catch) -> void:
	pos = p_pos
	fish = p_fish
	angle = randf_range(0.0, TAU)
	thrash_timer = randf_range(3.5, 6.5)


func free_for(s) -> bool:
	return claimed_by == null or is_same(claimed_by, s) or claimed_by.mode != Data.ABOARD
