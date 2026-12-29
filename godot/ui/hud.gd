class_name Hud
extends Control
## HUD readouts. Top left: speed, heading, sea, depth, water temperature, engine, anchor, dock and
## water on board (only when there is water). Top centre: compass with wind, the line stage in
## words and the start hint. Top right: cash, stores and catch, date, clock and time speed.
## Deck selector under the left readouts: Bridge, Main deck, Below deck, Cutaway and Ship. Its
## buttons are the only HUD controls that take the mouse; a press on the plate is used by it.
## Every text is set from the simulation each frame.

const MARGIN := 12.0
const LEFT_W := 300.0
const RIGHT_W := 220.0
const CENTRE_W := 260.0
const HINT_W := 340.0
const GAP := 12.0
## Deck buttons: action name -> view level (Bridge 1, Main deck 0, Below deck -1).
const DECK_LEVELS := {"bridge": 1, "main": 0, "below": -1}

var g = null
var orders = null
var main = null
var deck_plate: PanelContainer = null
var _deck_btns: Dictionary = {}   # action name -> Button

var speed_label: Label
var heading_label: Label
var sea_label: Label
var depth_label: Label
var water_label: Label
var engine_label: Label
var anchor_label: Label
var dock_label: Label
var flood_label: Label
var compass: Compass
var wind_label: Label
var line_label: Label
var hint_label: Label
var cash_label: Label
var earned_label: Label
var fuel_label: Label
var ice_label: Label
var bait_label: Label
var fish_label: Label
var date_label: Label
var clock_label: Label
var speed_mode_label: Label
var compass_label: Label
var trip_label: Label
var left_stack: VBoxContainer

var _flood_plate: PanelContainer
var _hint_plate: PanelContainer = null


class Compass extends Control:
	## Compass rose turning with the heading, fixed bow mark at the top, wind arrow.
	var heading_deg: float = 0.0
	var wind_from_deg: float = 0.0
	var wind_speed: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(76, 76)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 5.0
		draw_circle(c, r + 3.0, Color(0.02, 0.03, 0.05, 0.9))
		draw_arc(c, r, 0.0, TAU, 64, UITheme.NAVY_EDGE, 2.0, true)
		var font: Font = ThemeDB.fallback_font
		for i in range(12):
			var b: float = deg_to_rad(float(i) * 30.0 - heading_deg)
			var dir: Vector2 = Vector2(sin(b), -cos(b))
			var tick: float = 9.0 if i % 3 == 0 else 5.0
			draw_line(c + dir * (r - tick), c + dir * r, UITheme.CREAM_DIM, 1.5)
		for i in range(4):
			var bn: float = deg_to_rad(float(i) * 90.0 - heading_deg)
			var dn: Vector2 = Vector2(sin(bn), -cos(bn))
			var letter: String = ["N", "E", "S", "W"][i]
			var col: Color = UITheme.DANGER if i == 0 else UITheme.CREAM
			# Letters scale with the dial, and sit well inside the ticks so they do not collide.
			var fs: int = maxi(9, int(round(r * 0.34)))
			var lp: Vector2 = c + dn * (r * 0.6)
			draw_string(font, lp + Vector2(-float(fs) * 0.35, float(fs) * 0.35), letter,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		# Bow mark: the ship points up the rose.
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.42), c + Vector2(-5, 6), c + Vector2(5, 6)]),
				UITheme.BRASS)
		# Wind arrow points where the wind blows to, relative to the bow.
		if wind_speed > 0.0:
			var blow: float = deg_to_rad(fposmod(wind_from_deg + 180.0, 360.0) - heading_deg)
			var wd: Vector2 = Vector2(sin(blow), -cos(blow))
			var tip: Vector2 = c + wd * (r * 0.4)
			var tail: Vector2 = c - wd * (r * 0.1)
			draw_line(tail, tip, UITheme.WARN, 3.0)
			var side: Vector2 = Vector2(-wd.y, wd.x)
			draw_colored_polygon(PackedVector2Array([tip, tip - wd * 10.0 + side * 6.0, tip - wd * 10.0 - side * 6.0]),
					UITheme.WARN)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


func _stack(preset: int, grow_h: int, grow_v: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", int(GAP))
	v.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	v.grow_horizontal = grow_h
	v.grow_vertical = grow_v
	add_child(v)
	return v


func _build() -> void:
	# Top left: ship readouts, state chips, and water on board (only when there is some).
	var left: VBoxContainer = _stack(Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	left_stack = left
	var p1: PanelContainer = UITheme.plate(LEFT_W)
	left.add_child(p1)
	var v1 := VBoxContainer.new()
	v1.add_theme_constant_override("separation", 2)
	p1.add_child(v1)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 14)
	v1.add_child(row1)
	speed_label = _row(row1, "Big")
	speed_label.clip_text = false
	heading_label = _row(row1, "Small")
	heading_label.clip_text = false
	heading_label.size_flags_vertical = Control.SIZE_SHRINK_END
	sea_label = _row(v1)
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 14)
	v1.add_child(row3)
	depth_label = _row(row3)
	depth_label.clip_text = false
	water_label = _row(row3)
	water_label.clip_text = false
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 4)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v1.add_child(chips)
	engine_label = _chip(chips)
	anchor_label = _chip(chips)
	dock_label = _chip(chips)
	# Deck selector right under the readouts: two rows of buttons.
	deck_plate = UITheme.plate(LEFT_W)
	deck_plate.name = "DeckPlate"
	left.add_child(deck_plate)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	deck_plate.add_child(dv)
	var deck_row_a := HBoxContainer.new()
	deck_row_a.add_theme_constant_override("separation", 4)
	dv.add_child(deck_row_a)
	_deck_btn(deck_row_a, "bridge", "Bridge")
	_deck_btn(deck_row_a, "main", "Main deck")
	_deck_btn(deck_row_a, "below", "Below deck")
	var deck_row_b := HBoxContainer.new()
	deck_row_b.add_theme_constant_override("separation", 4)
	dv.add_child(deck_row_b)
	_deck_btn(deck_row_b, "cutaway", "Cutaway")
	_deck_btn(deck_row_b, "ship", "Ship")
	_flood_plate = UITheme.plate(LEFT_W)
	_flood_plate.visible = false
	left.add_child(_flood_plate)
	flood_label = UITheme.wrap_label("", "Danger", LEFT_W - 20.0)
	_flood_plate.add_child(flood_label)

	# Top centre: compact compass with wind, the line stage at its natural width, the hint.
	var centre: VBoxContainer = _stack(Control.PRESET_CENTER_TOP, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	centre_stack = centre
	var p2: PanelContainer = UITheme.plate(CENTRE_W)
	centre.add_child(p2)
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 10)
	p2.add_child(h2)
	compass = Compass.new()
	h2.add_child(compass)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 2)
	h2.add_child(v2)
	compass_label = _row(v2, "Big")
	compass_label.clip_text = false
	wind_label = _row(v2, "Small")
	wind_label.clip_text = false
	_line_plate = UITheme.plate(0.0)
	centre.add_child(_line_plate)
	var v3 := VBoxContainer.new()
	_line_plate.add_child(v3)
	line_label = _row(v3, "Head")
	line_label.clip_text = false
	line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line_label.custom_minimum_size = Vector2(CENTRE_W - 16.0, 0)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trip_label = _row(v3, "Small")
	trip_label.clip_text = false
	trip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_plate = UITheme.plate(0.0)
	_hint_plate.visible = false
	centre.add_child(_hint_plate)
	hint_label = _row(_hint_plate)
	hint_label.clip_text = false
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size = Vector2(HINT_W, 0)

	# Top right: cash, stores and catch, date, clock and time speed.
	var right: VBoxContainer = _stack(Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	right_stack = right
	var p5: PanelContainer = UITheme.plate(RIGHT_W)
	right.add_child(p5)
	var v5 := VBoxContainer.new()
	p5.add_child(v5)
	var cash_row := HBoxContainer.new()
	cash_row.add_theme_constant_override("separation", 8)
	v5.add_child(cash_row)
	cash_label = _row(cash_row, "Big")
	cash_label.clip_text = false
	earned_label = _row(cash_row, "Small")
	earned_label.clip_text = false
	earned_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	earned_label.size_flags_vertical = Control.SIZE_SHRINK_END
	# The stores sit under the cash in the same plate: one frame, not two.
	var v6 := VBoxContainer.new()
	v5.add_child(v6)
	fuel_label = _wrap_row(v6)
	ice_label = _wrap_row(v6)
	bait_label = _wrap_row(v6)
	fish_label = _wrap_row(v6)
	var p7: PanelContainer = UITheme.plate(RIGHT_W)
	right.add_child(p7)
	var v7 := VBoxContainer.new()
	p7.add_child(v7)
	# Date and speed on the first row, day and clock on the second.
	var date_row := HBoxContainer.new()
	date_row.add_theme_constant_override("separation", 10)
	v7.add_child(date_row)
	date_label = _row(date_row, "Head")
	date_label.clip_text = false
	speed_mode_label = _wrap_row(date_row, "Small")
	speed_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock_label = _wrap_row(v7)


func _wrap_row(parent: Control, variation: String = "") -> Label:
	## A label that wraps inside the plate instead of pushing it wider.
	var l: Label = _row(parent, variation)
	l.clip_text = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _chip(parent: Control) -> Label:
	## A small state chip: a dark plate with one label.
	var c := PanelContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_theme_stylebox_override("panel", UITheme.box(Color(0.10, 0.15, 0.22, 0.95), UITheme.NAVY_DIM, 4, 3, 1))
	var l: Label = UITheme.label("", "Small")
	c.add_child(l)
	parent.add_child(c)
	return l


func _deck_btn(parent: Control, action: String, text: String) -> void:
	## One deck button. Toggle style so the current deck stays pressed in look; the state is set
	## from main each frame. Keyboard focus is off so Space and Tab stay with the fight and the sheet.
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	# Tighter than the theme's button: the deck plate is a small plate, so its buttons are 26 px tall.
	b.add_theme_stylebox_override("normal", UITheme.box(UITheme.BTN_BG, UITheme.NAVY_DIM, 4, 3, 1))
	b.add_theme_stylebox_override("hover", UITheme.box(UITheme.BTN_HOVER, UITheme.BRASS, 4, 3, 1))
	b.add_theme_stylebox_override("pressed", UITheme.box(UITheme.BTN_PRESSED, UITheme.BRASS, 4, 3, 1))
	b.add_theme_stylebox_override("focus", UITheme.box(UITheme.BTN_HOVER, UITheme.BRASS, 4, 3, 2))
	b.add_theme_stylebox_override("disabled", UITheme.box(Color(0.09, 0.10, 0.12, 0.85), Color(0.35, 0.35, 0.33), 4, 3, 1))
	b.pressed.connect(_on_deck_pressed.bind(action))
	parent.add_child(b)
	_deck_btns[action] = b


func deck_button(action: String) -> Button:
	## The button for an action: "bridge", "main", "below", "cutaway" or "ship". Null when unknown.
	return _deck_btns.get(action, null)


func _on_deck_pressed(action: String) -> void:
	if main == null:
		return
	if DECK_LEVELS.has(action):
		if main.has_method("set_view_level"):
			main.set_view_level(int(DECK_LEVELS[action]))
	elif action == "cutaway":
		if main.has_method("toggle_cutaway"):
			main.toggle_cutaway()
	elif action == "ship":
		if main.has_method("focus_ship"):
			main.focus_ship()


func deck_click(pos: Vector2, button: int) -> bool:
	## A mouse press on the deck plate. Returns true when the press is on the plate, so it does not
	## reach the world. A left press on a button runs that button's action.
	if deck_plate == null or not UITheme.hit(deck_plate, pos):
		return false
	if button == MOUSE_BUTTON_LEFT:
		for action in _deck_btns:
			var b: Button = _deck_btns[action]
			if UITheme.hit(b, pos) and not b.disabled:
				b.pressed.emit()
				break
	return true


func _sync_deck() -> void:
	## Highlights the current deck and the cutaway from main; greys a button main cannot act on.
	var has_view: bool = main != null and main.has_method("set_view_level")
	var has_cut: bool = main != null and main.has_method("toggle_cutaway")
	var has_ship: bool = main != null and main.has_method("focus_ship")
	var cur = null
	var rig = UITheme.prop(main, "rig")
	if rig != null:
		cur = UITheme.prop(rig, "view_level")
	for action in DECK_LEVELS:
		var b: Button = _deck_btns[action]
		b.set_pressed_no_signal(cur != null and int(cur) == int(DECK_LEVELS[action]))
		b.disabled = not has_view
	var cutaway_on: bool = main != null and ("cutaway" in main) and bool(main.get("cutaway"))
	var cut: Button = _deck_btns["cutaway"]
	cut.set_pressed_no_signal(cutaway_on)
	cut.disabled = not has_cut
	(_deck_btns["ship"] as Button).disabled = not has_ship


var _line_plate: PanelContainer = null
var centre_stack: VBoxContainer = null
var right_stack: VBoxContainer = null


func _row(parent: Control, variation: String = "") -> Label:
	var l: Label = UITheme.label("", variation)
	l.clip_text = true
	l.custom_minimum_size = Vector2(0, 0)
	parent.add_child(l)
	return l


func set_hint(text: String, on: bool) -> void:
	if hint_label == null:
		return
	hint_label.text = text
	_hint_plate.visible = on and text != ""


func hint_visible() -> bool:
	return _hint_plate != null and _hint_plate.visible


func sync(_delta: float) -> void:
	if speed_label == null:
		return
	_sync_deck()
	if g == null:
		return
	var w = g.world
	var kt: float = 10.0 * float(w.believed_speed) / maxf(1.0, float(w.max_speed))
	var heading: int = int(round(fposmod(rad_to_deg(float(w.believed_heading)), 360.0))) % 360
	speed_label.text = "SPD %.1f kn" % kt
	heading_label.text = "HDG %03d deg" % heading
	var sea: float = float(w.sea_state)
	var sea_word: String = "storm" if sea >= 0.75 else ("rough" if sea >= 0.55 else ("moderate" if sea >= 0.3 else "slight"))
	sea_label.text = "SEA %.2f %s, %s" % [sea, sea_word, g.weather.label().to_lower()]
	var dist: float = w.dist()
	depth_label.text = "DEPTH %d m" % int(w.bottom_m(dist))
	water_label.text = "WATER %.1f C" % float(w.surface_temp(dist))
	var eng: String = g.engine_status()
	if g.fuel <= 0.0:
		eng = "NO FUEL"
	engine_label.text = "ENGINE %s" % eng
	engine_label.theme_type_variation = "Danger" if (eng == "TRIPPED" or eng == "NO FUEL") else "Label"
	anchor_label.text = "ANCHOR DOWN" if g.anchor_deployed else "ANCHOR UP"
	var dock: String = "AT SEA"
	if g.docked():
		dock = "ALONGSIDE"
	elif w.dock_state != null:
		dock = "COMING ALONGSIDE"
	dock_label.text = "DOCK %s" % dock
	# Water on board is shown only when there is some.
	var deck: float = float(g.ship.flood)
	var bilge: float = float(g.ship.engine_flood)
	var holdw: float = float(g.ship.hold_flood)
	var wet: bool = maxf(deck, maxf(bilge, holdw)) > 0.01
	_flood_plate.visible = wet
	if wet:
		var bad: bool = maxf(deck, maxf(bilge, holdw)) >= 0.4 or String(g.ship.flood_state) in ["FLOODED", "CRITICAL"]
		flood_label.theme_type_variation = "Danger" if bad else "Warn"
		flood_label.text = "WATER ON BOARD: deck %s, bilge %s, hold %s" % [
			UITheme.pct(deck), UITheme.pct(bilge), UITheme.pct(holdw)]
	# Compass and wind.
	compass.heading_deg = float(heading)
	compass.wind_from_deg = _wind_from_deg(g)
	compass.wind_speed = float(g.weather.wind)
	compass.queue_redraw()
	compass_label.text = "COMPASS %03d" % heading
	wind_label.text = "WIND from %s %d kn" % [g.weather.wind_from(), g.weather.wind_kt()]
	line_label.text = line_stage_text(g)
	var trip: String = String(g.line.trip_hud())
	trip_label.text = trip
	trip_label.visible = trip != ""
	# Stores.
	cash_label.text = UITheme.yen(g.cash)
	earned_label.text = "earned %s" % UITheme.yen(g.earned)
	fuel_label.text = "Fuel %d/%d L (%s)" % [int(round(g.fuel)), int(Data.FUEL_CAP), UITheme.pct(g.fuel / Data.FUEL_CAP)]
	ice_label.text = "Ice %d of %d" % [int(round(g.ice)), int(Data.ICE_CAP)]
	bait_label.text = "Bait %d, using %s" % [int(round(g.bait_total())), g.bait_sel]
	var value: float = 0.0
	for c in g.hold:
		value += float(c.sale_value()) * float(g.market)
	fish_label.text = "Fish %d, about %s" % [g.hold.size(), UITheme.yen(value)]
	date_label.text = w.calendar_date_text()
	clock_label.text = w.clock_text()
	var speed_x: int = _timescale()
	if g.auction_active:
		speed_mode_label.text = "Speed x%d  PAUSED" % speed_x
	else:
		speed_mode_label.text = "Speed x%d" % speed_x


func _timescale() -> int:
	if orders != null and orders.get("timescale") != null:
		return int(orders.get("timescale"))
	return int(g.timescale)


static func _wind_from_deg(game) -> float:
	var a: float = float(game.weather.wind_dir)
	return fposmod(rad_to_deg(atan2(cos(a), -sin(a))) + 180.0, 360.0)


static func line_stage_text(game) -> String:
	## The stage of the longline in plain words: "Soaking, 14 hooks out".
	var ln = game.line
	var n: int = ln.pts.size()
	var text: String
	if ln.fight != null:
		text = "Fighting %s, %d hooks in the water" % [UITheme.with_article(str(ln.fight.name)), n]
	elif ln.phase == Data.SETTING:
		text = "Setting, %d hooks out" % n
	elif ln.phase == Data.SOAKING:
		text = "Soaking, %d hooks out" % n
	elif ln.phase == Data.HAULING:
		text = "Hauling, %d hooks left" % n
	else:
		text = "Line in, no hooks out"
	return text
