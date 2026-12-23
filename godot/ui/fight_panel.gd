class_name FightPanel
extends PanelContainer
## Shown only while a fish is on (game.line.fight is not null). Tension bar with the safe zone
## marked, the fish's strength and stamina, and the keys X, Z and Space. Mouse passes through.

const SAFE_LO := 0.35
const SAFE_HI := 0.80
const BAR_W := 300.0

var _name: Label
var _tension: TensionBar
var _tension_text: Label
var _strength: ProgressBar
var _stamina: ProgressBar
var _keys: Label


class TensionBar extends Control:
	var tension: float = 0.45

	func _init() -> void:
		custom_minimum_size = Vector2(BAR_W, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UITheme.BAR_BG, true)
		var x_lo: float = size.x * FightPanel.SAFE_LO
		var x_hi: float = size.x * FightPanel.SAFE_HI
		draw_rect(Rect2(x_lo, 0.0, x_hi - x_lo, size.y), Color(0.30, 0.55, 0.35, 0.75), true)
		draw_rect(r, UITheme.NAVY_EDGE, false, 1.5)
		var x: float = clampf(tension, 0.0, 1.0) * size.x
		var col: Color = UITheme.GOOD
		if tension < FightPanel.SAFE_LO or tension > FightPanel.SAFE_HI:
			col = UITheme.DANGER
		draw_rect(Rect2(x - 3.0, 2.0, 6.0, size.y - 4.0), col, true)


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(BAR_W + 24.0, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	v.add_child(UITheme.label("FISH ON", "Head"))
	_name = UITheme.label("", "Big")
	v.add_child(_name)
	v.add_child(UITheme.label("Tension: keep the needle in the green", ""))
	_tension = TensionBar.new()
	v.add_child(_tension)
	_tension_text = UITheme.label("", "Small")
	v.add_child(_tension_text)
	v.add_child(UITheme.label("Fish strength", ""))
	_strength = _bar(1.5)
	v.add_child(_strength)
	v.add_child(UITheme.label("Line stamina", ""))
	_stamina = _bar(1.0)
	v.add_child(_stamina)
	_keys = UITheme.wrap_label("", "Small", BAR_W)
	v.add_child(_keys)


func _bar(max_v: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0.0
	b.max_value = max_v
	b.show_percentage = false
	b.custom_minimum_size = Vector2(BAR_W, 14)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func sync(game) -> void:
	var f = null
	if game != null and game.line != null:
		f = game.line.fight
	visible = f != null
	if f == null:
		return
	_name.text = str(f.name).capitalize()
	_tension.tension = clampf(float(f.tension), 0.0, 1.0)
	_tension.queue_redraw()
	var zone: String = "in the green"
	if _tension.tension < SAFE_LO:
		zone = "slack: hold X to take it in"
	elif _tension.tension > SAFE_HI:
		zone = "too tight: hold Z to ease"
	_tension_text.text = "Tension %s, %s" % [UITheme.pct(_tension.tension), zone]
	_strength.value = clampf(float(f.strength), 0.0, 1.5)
	_stamina.value = clampf(float(f.stamina), 0.0, 1.0)
	_keys.text = "Hold X to tighten, Z to ease, Space to brake."
