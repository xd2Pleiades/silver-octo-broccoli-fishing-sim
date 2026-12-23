class_name CrewPanel
extends Control
## Crew bar along the bottom: a card per sailor (name, role, task in plain words, duty, bars for
## health, tiredness and morale). A click on a card selects him through orders. Above the bar
## on the left, the last five crew lines, fading. Above the bar on the right, the duty keys for
## the selected man. Only the cards and the bar take the mouse.

const BAR_H := 165.0
const MARGIN := 12.0
const LOG_LINES := 5
const LOG_W := 540.0
const LEGEND_W := 600.0
const CARD_MIN_W := 168.0
const KEYS_TEXT := "Keys  1 Longline setting  2 Hauling  3 Cleaning fish  4 Rest  5 Dressing fish\n6 Engine watch  7 Helm watch  0 Clear duty"

const TASK_WORDS := {
	"idle": "Standing by", "post": "At the post", "rest": "Resting below",
	"engine": "Engine watch", "set": "Setting the line", "haul": "Hauling",
	"dress": "Dressing fish", "gaff": "Gaffing a fish", "rush": "Hurrying",
	"rescue": "Rescuing a man", "swim": "In the water!", "bucket": "Bailing",
	"muster": "Mustering", "order": "Going to an order", "shore": "Ashore on leave",
	"radio": "Radio watch", "clean": "Cleaning the deck", "social": "Chatting",
	"bail": "Bailing", "stow": "Stowing fish", "clear_gear": "Clearing gear",
	"clear-gear": "Clearing gear", "lookout": "On lookout", "helm": "At the helm", "": "Standing by",
}
const DUTY_WORDS := {
	"": "none", "set": "Longline setting", "haul": "Hauling", "clean": "Cleaning fish",
	"rest": "Rest", "dress": "Dressing fish", "engine": "Engine watch", "post": "Helm watch",
	"radio": "Radio watch",
}

var g = null
var orders = null
var picks: int = 0

var _bar: PanelContainer
var _card_row: HBoxContainer
var _cards: Dictionary = {}          # instance id -> Card
var _log_box: VBoxContainer
var _log_sig: String = ""
var _legend: PanelContainer
var _legend_label: Label


class Card extends PanelContainer:
	signal picked(sailor)
	var sailor = null
	var _name: Label
	var _role: Label
	var _task: Label
	var _duty: Label
	var _bars: Dictionary = {}           # key -> ProgressBar
	var _bar_labels: Dictionary = {}     # key -> Label drawn over the bar

	func _init(s) -> void:
		sailor = s
		custom_minimum_size = Vector2(CARD_MIN_W, 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 2)
		add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		_name = UITheme.label("", "Head")
		_name.add_theme_font_size_override("font_size", 17)
		_name.clip_text = true
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(_name)
		_role = UITheme.label("", "Small")
		_role.size_flags_horizontal = Control.SIZE_SHRINK_END
		top.add_child(_role)
		_duty = UITheme.label("", "Small")
		_duty.clip_text = true
		v.add_child(_duty)
		_task = UITheme.label("", "")
		_task.clip_text = true
		_task.add_theme_font_size_override("font_size", 15)
		v.add_child(_task)
		for key in ["health", "tired", "morale"]:
			var row := Control.new()
			row.custom_minimum_size = Vector2(0, 20)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(row)
			var bar := ProgressBar.new()
			bar.min_value = 0.0
			bar.max_value = 1.0
			bar.show_percentage = false
			bar.set_anchors_preset(Control.PRESET_FULL_RECT)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_theme_stylebox_override("fill", UITheme.box(Color(0.62, 0.47, 0.24), Color(0.62, 0.47, 0.24), 0, 2, 0))
			row.add_child(bar)
			var l: Label = UITheme.label(["Health", "Tired", "Morale"][["health", "tired", "morale"].find(key)])
			l.add_theme_font_size_override("font_size", 15)
			l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05))
			l.add_theme_constant_override("outline_size", 4)
			l.set_anchors_preset(Control.PRESET_FULL_RECT)
			l.offset_left = 6.0
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(l)
			_bars[key] = bar
			_bar_labels[key] = l

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				picked.emit(sailor)
				accept_event()

	func refresh(selected: bool) -> void:
		_name.text = str(sailor.name)
		_role.text = String(Data.ROLE_NAMES[int(sailor.role)]).capitalize()
		_task.text = CrewPanel.task_words(sailor)
		_duty.text = "Duty: %s" % CrewPanel.duty_words(String(sailor.duty))
		var vals: Dictionary = {
			"health": clampf(float(sailor.health), 0.0, 1.0),
			"tired": clampf(float(sailor.fatigue), 0.0, 1.0),
			"morale": clampf(float(sailor.morale), 0.0, 1.0),
		}
		var names: Dictionary = {"health": "Health", "tired": "Tired", "morale": "Morale"}
		for key in vals.keys():
			(_bars[key] as ProgressBar).value = vals[key]
			(_bar_labels[key] as Label).text = "%s %s" % [names[key], UITheme.pct(vals[key])]
		if selected:
			add_theme_stylebox_override("panel", UITheme.box(Color(0.12, 0.17, 0.24, 0.94), UITheme.BRASS, 8, 4, 3))
		else:
			remove_theme_stylebox_override("panel")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# The bar: full width along the bottom.
	_bar = UITheme.plate(0.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.anchor_left = 0.0
	_bar.anchor_right = 1.0
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.offset_left = MARGIN
	_bar.offset_right = -MARGIN
	_bar.offset_top = -(BAR_H + MARGIN)
	_bar.offset_bottom = -MARGIN
	add_child(_bar)
	_card_row = HBoxContainer.new()
	_card_row.add_theme_constant_override("separation", 8)
	_card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(_card_row)

	# Duty keys for the selected man, above the bar on the right.
	_legend = UITheme.plate(0.0)
	_legend.anchor_left = 1.0
	_legend.anchor_right = 1.0
	_legend.anchor_top = 1.0
	_legend.anchor_bottom = 1.0
	_legend.offset_left = -(LEGEND_W + MARGIN)
	_legend.offset_right = -MARGIN
	_legend.offset_top = -(BAR_H + 2.0 * MARGIN + 80.0)
	_legend.offset_bottom = -(BAR_H + 2.0 * MARGIN)
	_legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_legend.visible = false
	add_child(_legend)
	_legend_label = UITheme.wrap_label("", "", LEGEND_W - 20.0)
	_legend.add_child(_legend_label)

	# Message log: bottom left, growing upwards.
	_log_box = VBoxContainer.new()
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", 3)
	_log_box.custom_minimum_size = Vector2(LOG_W, 0)
	_log_box.anchor_left = 0.0
	_log_box.anchor_right = 0.0
	_log_box.anchor_top = 1.0
	_log_box.anchor_bottom = 1.0
	_log_box.offset_left = MARGIN
	_log_box.offset_right = MARGIN + LOG_W
	_log_box.offset_bottom = -(BAR_H + 2.0 * MARGIN)
	_log_box.offset_top = _log_box.offset_bottom - 10.0
	_log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_log_box)


func sync(game, p_orders) -> void:
	g = game
	orders = p_orders
	if g == null or _card_row == null:
		return
	_sync_cards()
	_sync_log()
	_sync_legend()


func _sync_cards() -> void:
	var live: Dictionary = {}
	var order: Array = []
	for s in g.sailors:
		if int(s.mode) == Data.DEAD:
			continue
		var key: int = s.get_instance_id()
		live[key] = true
		order.append(key)
		var card: Card = _cards.get(key, null)
		if card == null:
			card = Card.new(s)
			card.picked.connect(_pick)
			_card_row.add_child(card)
			_cards[key] = card
		card.sailor = s
		card.refresh(bool(s.selected))
	for key in _cards.keys():
		if not live.has(key):
			(_cards[key] as Card).queue_free()
			_cards.erase(key)
	for i in range(order.size()):
		var c: Card = _cards[order[i]]
		_card_row.move_child(c, i)


func _sync_log() -> void:
	var lines: Array = g.crew.log
	var n: int = lines.size()
	var last: String = str(lines[n - 1]) if n > 0 else ""
	var sig: String = "%d|%s" % [n, last]
	if sig == _log_sig:
		return
	_log_sig = sig
	for c in _log_box.get_children():
		c.queue_free()
	var start: int = maxi(0, n - LOG_LINES)
	var shown: int = n - start
	for i in range(start, n):
		var age: int = n - 1 - i
		var l: Label = UITheme.wrap_label(str(lines[i]), "", LOG_W)
		l.modulate.a = clampf(1.0 - 0.15 * float(age), 0.4, 1.0)
		_log_box.add_child(l)
	if shown == 0:
		_log_box.add_child(UITheme.label("", "Small"))


func _sync_legend() -> void:
	var sel = g.selected()
	if sel == null:
		_legend.visible = false
		return
	_legend.visible = true
	_legend_label.text = "%s, duty: %s.\n%s" % [sel.name, duty_words(String(sel.duty)), KEYS_TEXT]


func contains_point(p: Vector2) -> bool:
	## True when the point is over the crew bar (its cards take the mouse).
	return _bar != null and UITheme.hit(_bar, p)


func _pick(s) -> void:
	picks += 1
	if orders != null and orders.has_method("select"):
		orders.select(s)
		return
	if g == null:
		return
	for o in g.sailors:
		o.selected = is_same(o, s)


static func task_words(s) -> String:
	## Plain words for what a sailor is doing right now.
	var m: int = int(s.mode)
	if m == Data.SWIMMING:
		return "In the water!"
	if m == Data.CLIMBING:
		return "Climbing a ladder"
	if m == Data.SHORE:
		return "Ashore on leave"
	if m == Data.RESCUE_BOAT:
		return "Away in the boat"
	var t: String = String(s.task)
	if TASK_WORDS.has(t):
		return TASK_WORDS[t]
	return t.replace("_", " ").capitalize()


static func duty_words(duty: String) -> String:
	if DUTY_WORDS.has(duty):
		return DUTY_WORDS[duty]
	return duty.replace("_", " ").capitalize()
