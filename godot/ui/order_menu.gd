class_name OrderMenu
extends PanelContainer
## The order menu for a click on the deck or a man. menu = {title, options}; each option is
## {label, enabled, reason, call}. Enabled options are buttons; a disabled option is greyed and
## shows its reason. Choosing an option closes the menu and then calls its Callable.

const WIDTH := 380.0

var _options: Array = []
var _title: Label
var _list: VBoxContainer


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDTH, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	_title = UITheme.label("", "Head")
	v.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 5)
	v.add_child(_list)


func show_at(screen_pos: Vector2, menu: Dictionary) -> void:
	_options = menu.get("options", []).duplicate()
	_title.text = str(menu.get("title", "Orders"))
	for c in _list.get_children():
		c.queue_free()
	for i in range(_options.size()):
		var opt: Dictionary = _options[i]
		var enabled: bool = bool(opt.get("enabled", false))
		var b := Button.new()
		b.text = str(opt.get("label", "Option"))
		b.disabled = not enabled
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(WIDTH - 24.0, 34)
		b.pressed.connect(press_option.bind(i))
		_list.add_child(b)
		var reason: String = str(opt.get("reason", ""))
		if not enabled and reason != "":
			var r: Label = UITheme.wrap_label(reason, "Small", WIDTH - 24.0)
			_list.add_child(r)
	visible = true
	var vp: Vector2 = UITheme.viewport_size(self)
	var sz: Vector2 = get_combined_minimum_size()
	size = sz
	position = Vector2(clampf(screen_pos.x, 8.0, maxf(8.0, vp.x - sz.x - 8.0)),
			clampf(screen_pos.y, 8.0, maxf(8.0, vp.y - sz.y - 8.0)))
	move_to_front()


func press_option(i: int) -> bool:
	## Runs option i unless it is disabled or out of range. Returns true when it ran.
	if i < 0 or i >= _options.size():
		return false
	var opt: Dictionary = _options[i]
	if not bool(opt.get("enabled", false)):
		return false
	close()
	var call = opt.get("call", null)
	if call is Callable and (call as Callable).is_valid():
		(call as Callable).call()
	return true


func close() -> void:
	visible = false
	_options = []


func is_open() -> bool:
	return visible


func contains_point(p: Vector2) -> bool:
	return UITheme.hit(self, p)


func option_count() -> int:
	return _options.size()
