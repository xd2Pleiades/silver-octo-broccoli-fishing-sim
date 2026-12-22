class_name FishTable
## The cutting table: fish wait here to be bled, then gutted and de-gilled. Port of class Table in game.py.

const CAP := 6

var raw: Array = []


func room() -> bool:
	return raw.size() < CAP


func _free(f, s) -> bool:
	return f.claimed_by == null or is_same(f.claimed_by, s) or f.claimed_by.mode != Data.ABOARD


func has_work(s = null) -> bool:
	for f in raw:
		if _free(f, s):
			return true
	return false


func take(s):
	for f in raw:
		if _free(f, s):
			f.claimed_by = s
			return f
	return null
