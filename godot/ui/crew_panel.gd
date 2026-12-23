class_name CrewPanel
extends Control
## Crew bar along the bottom, 76 px tall: a card per sailor with his name and his task in plain
## words on the first row, and three thin bars side by side for health, tiredness and morale. A
## bar turns red when a value is bad. The role is in the card tooltip and on the F1 sheet. A click
## on a card selects him through orders. Above the bar on the left, the last three crew lines; each
## goes after LOG_LIFE seconds. Above the bar on the right, the duty keys for the selected man, for
## LEGEND_SECS seconds after the player picks him (not for the captain's automatic selection).
## Only the cards and the bar take the mouse.

const BAR_H := 76.0
const MARGIN := 12.0
const GAP := 12.0
const LOG_LINES := 3
const LOG_W := 400.0
const LOG_LIFE := 12.0
const LOG_FADE := 2.0
const LEGEND_H := 30.0
const LEGEND_SECS := 8.0
const CARD_MIN_W := 168.0
const WARN_LOW := 0.3
const WARN_HIGH := 0.7
const KEYS_TEXT := "Keys: 1 Setting  2 Haul  3 Clean  4 Rest  5 Dress  6 Engine  7 Helm  0 Clear"

const BAR_LABELS := {"health": "Health", "tired": "Tired", "morale": "Morale"}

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
var _log: Array = []                 # entries {text, age}, oldest first
var _log_box: VBoxContainer
var _log_last: String = ""           # last crew line seen, to find the new ones
var _legend: PanelContainer
var _legend_label: Label
var _legend_left: float = 0.0        # seconds the duty keys still show


class Card extends PanelContainer:
	signal picked(sailor)
	var sailor = null
	var _name: Label
	var _task: Label
	var _bars: Dictionary = {}           # key -> ProgressBar
	var _warn: Dictionary = {}           # key -> bool, bar is in the warning colour
	var _fill_ok: StyleBoxFlat
	var _fill_bad: StyleBoxFlat

	func _init(s) -> void:
		sailor = s
		custom_minimum_size = Vector2(CARD_MIN_W, 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		_fill_ok = UITheme.box(Color(0.62, 0.47, 0.24), Color(0.62, 0.47, 0.24), 0, 2, 0)
		_fill_bad = UITheme.box(UITheme.DANGER, UITheme.DANGER, 0, 2, 0)
		add_theme_stylebox_override("panel", UITheme.box(Color(0.10, 0.15, 0.22, 0.92), UITheme.NAVY_DIM, 2, 3, 1))
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 1)
		add_child(v)
		_name = UITheme.label("", "Head")
		_name.add_theme_font_size_override("font_size", 17)
		_name.clip_text = true
		v.add_child(_name)
		# Current task on its own row under the name: "Setting the line", or the duty when selected.
		_task = UITheme.label("", "")
		_task.add_theme_font_size_override("font_size", 15)
		_task.clip_text = true
		v.add_child(_task)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		v.add_child(row)
		for key in ["health", "tired", "morale"]:
			var bar := ProgressBar.new()
			bar.min_value = 0.0
			bar.max_value = 1.0
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 18)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_theme_stylebox_override("fill", _fill_ok)
			row.add_child(bar)
			# The short label sits on the bar itself.
			var l: Label = UITheme.label(String(CrewPanel.BAR_LABELS[key]))
			l.add_theme_font_size_override("font_size", 15)
			l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05))
			l.add_theme_constant_override("outline_size", 3)
			l.clip_text = true
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.set_anchors_preset(Control.PRESET_FULL_RECT)
			l.offset_left = 4.0
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bar.add_child(l)
			_bars[key] = bar
			_warn[key] = false

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				picked.emit(sailor)
				accept_event()

	func refresh(selected: bool) -> void:
		_name.text = str(sailor.name)
		# The selected man's task row shows his duty; the keys are on the legend line above the bar.
		_task.text = ("Duty: %s" % CrewPanel.duty_words(String(sailor.duty))) if selected else CrewPanel.task_words(sailor)
		var vals: Dictionary = {
			"health": clampf(float(sailor.health), 0.0, 1.0),
			"tired": clampf(float(sailor.fatigue), 0.0, 1.0),
			"morale": clampf(float(sailor.morale), 0.0, 1.0),
		}
		for key in vals.keys():
			var v: float = vals[key]
			(_bars[key] as ProgressBar).value = v
			var bad: bool = v > WARN_HIGH if key == "tired" else v < WARN_LOW
			if bad != bool(_warn[key]):
				_warn[key] = bad
				(_bars[key] as ProgressBar).add_theme_stylebox_override("fill", _fill_bad if bad else _fill_ok)
		tooltip_text = "%s, %s. Health %s, tired %s, morale %s." % [
			str(sailor.name), String(Data.ROLE_NAMES[int(sailor.role)]).capitalize(),
			UITheme.pct(vals["health"]), UITheme.pct(vals["tired"]), UITheme.pct(vals["morale"])]
		if selected:
			add_theme_stylebox_override("panel", UITheme.box(Color(0.12, 0.17, 0.24, 0.94), UITheme.BRASS, 2, 4, 3))
		else:
			add_theme_stylebox_override("panel", UITheme.box(Color(0.10, 0.15, 0.22, 0.92), UITheme.NAVY_DIM, 2, 3, 1))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# The bar: full width along the bottom.
	_bar = UITheme.plate(0.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.NAVY, UITheme.NAVY_EDGE, 3, 4, 1))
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
	_card_row.add_theme_constant_override("separation", int(GAP))
	_card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(_card_row)

	# Duty keys for the selected man: one line directly above the bar, on the right.
	_legend = UITheme.plate(0.0)
	_legend.anchor_left = 1.0
	_legend.anchor_right = 1.0
	_legend.anchor_top = 1.0
	_legend.anchor_bottom = 1.0
	_legend.offset_right = -MARGIN
	_legend.offset_bottom = -(BAR_H + MARGIN + GAP)
	_legend.offset_top = _legend.offset_bottom - LEGEND_H
	_legend.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_legend.visible = false
	add_child(_legend)
	_legend_label = UITheme.label("", "")
	_legend_label.clip_text = false
	_legend.add_child(_legend_label)

	# Message log: bottom left, above the legend line, growing upwards.
	_log_box = VBoxContainer.new()
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", int(GAP))
	_log_box.anchor_left = 0.0
	_log_box.anchor_right = 0.0
	_log_box.anchor_top = 1.0
	_log_box.anchor_bottom = 1.0
	_log_box.offset_left = MARGIN
	_log_box.offset_right = MARGIN + LOG_W
	_log_box.offset_bottom = -(BAR_H + MARGIN + GAP + LEGEND_H + GAP)
	_log_box.offset_top = _log_box.offset_bottom - 10.0
	_log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_log_box)


func tick(delta: float) -> void:
	## Called every frame from GameUI.sync. Ages the log lines and the duty keys.
	_legend_left = maxf(0.0, _legend_left - delta)
	var before: int = _log.size()
	for e in _log:
		e["age"] = float(e["age"]) + delta
	_log = _log.filter(func(e): return float(e["age"]) < LOG_LIFE)
	if _log.size() != before:
		_rebuild_log()
	else:
		for i in range(_log.size()):
			if i < _log_box.get_child_count():
				_log_box.get_child(i).modulate.a = _log_alpha(float(_log[i]["age"]))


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
	## Adds the crew lines that are new since the last sync. The sim keeps only a few lines, so new
	## ones are found by where the last seen line now sits; with none found, the newest LOG_LINES.
	var lines: Array = g.crew.log
	var n: int = lines.size()
	if n == 0:
		_log_last = ""
		return
	var last: String = str(lines[n - 1])
	if last == _log_last:
		return
	var start: int = maxi(0, n - LOG_LINES)
	if _log_last != "":
		for i in range(n - 1, -1, -1):
			if str(lines[i]) == _log_last:
				start = i + 1
				break
	_log_last = last
	for i in range(start, n):
		_log.append({"text": str(lines[i]), "age": 0.0})
	while _log.size() > LOG_LINES:
		_log.pop_front()
	_rebuild_log()


func _rebuild_log() -> void:
	for c in _log_box.get_children():
		_log_box.remove_child(c)
		c.queue_free()
	for e in _log:
		var line: PanelContainer = _log_line(str(e["text"]))
		line.modulate.a = _log_alpha(float(e["age"]))
		_log_box.add_child(line)


func _log_alpha(age: float) -> float:
	return clampf((LOG_LIFE - age) / LOG_FADE, 0.0, 1.0)


func _log_line(text: String) -> PanelContainer:
	## One crew line on its own dark translucent backing. The backing is part of the line's
	## PanelContainer, so its alpha fades with the text. Width fits the text up to LOG_W.
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(0.03, 0.05, 0.08, 0.74), Color(0.55, 0.42, 0.22, 0.55), 6, 3, 1))
	var natural: float = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var l: Label = UITheme.label(text, "")
	l.custom_minimum_size = Vector2(minf(natural, LOG_W - 14.0), 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc.add_child(l)
	return pc


func _sync_legend() -> void:
	var sel = g.selected()
	if sel == null or _legend_left <= 0.0:
		_legend.visible = false
		return
	_legend.visible = true
	_legend_label.text = "%s, duty: %s.   %s" % [sel.name, duty_words(String(sel.duty)), KEYS_TEXT]


func legend_visible() -> bool:
	return _legend != null and _legend.visible


func contains_point(p: Vector2) -> bool:
	## True when the point is over the crew bar (its cards take the mouse).
	return _bar != null and UITheme.hit(_bar, p)


func _pick(s) -> void:
	picks += 1
	_legend_left = LEGEND_SECS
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
