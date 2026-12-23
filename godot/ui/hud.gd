class_name Hud
extends Control
## HUD readouts. Top left: speed, heading, sea, depth, water temperature, engine, anchor, dock and
## water on board (only when there is water). Top centre: compass with wind, the line stage in
## words and the start hint. Top right: cash, stores and catch, date, clock and time speed.
## Every text is set from the simulation each frame. Nothing here takes the mouse.

const MARGIN := 12.0
const LEFT_W := 310.0
const RIGHT_W := 300.0
const CENTRE_W := 340.0

var g = null
var orders = null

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
		custom_minimum_size = Vector2(112, 112)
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
			draw_string(font, c + dn * (r - 20.0) + Vector2(-6.0, 6.0), letter,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		# Bow mark: the ship points up the rose.
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.62), c + Vector2(-7, 8), c + Vector2(7, 8)]),
				UITheme.BRASS)
		# Wind arrow points where the wind blows to, relative to the bow.
		if wind_speed > 0.0:
			var blow: float = deg_to_rad(fposmod(wind_from_deg + 180.0, 360.0) - heading_deg)
			var wd: Vector2 = Vector2(sin(blow), -cos(blow))
			var tip: Vector2 = c + wd * (r * 0.72)
			var tail: Vector2 = c - wd * (r * 0.18)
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
	v.add_theme_constant_override("separation", 8)
	v.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	v.grow_horizontal = grow_h
	v.grow_vertical = grow_v
	add_child(v)
	return v


func _build() -> void:
	# Top left: ship readouts.
	var left: VBoxContainer = _stack(Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	left_stack = left
	var p1: PanelContainer = UITheme.plate(LEFT_W)
	left.add_child(p1)
	var v1 := VBoxContainer.new()
	p1.add_child(v1)
	speed_label = _row(v1, "Big")
	heading_label = _row(v1)
	sea_label = _row(v1)
	depth_label = _row(v1)
	water_label = _row(v1)
	engine_label = _row(v1)
	anchor_label = _row(v1)
	dock_label = _row(v1)
	_flood_plate = UITheme.plate(LEFT_W, "")
	_flood_plate.visible = false
	left.add_child(_flood_plate)
	flood_label = UITheme.label("", "Danger")
	flood_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flood_plate.add_child(flood_label)

	# Top centre: compass, line stage, hint.
	var centre: VBoxContainer = _stack(Control.PRESET_CENTER_TOP, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	var p2: PanelContainer = UITheme.plate(CENTRE_W)
	centre.add_child(p2)
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 10)
	p2.add_child(h2)
	compass = Compass.new()
	h2.add_child(compass)
	var v2 := VBoxContainer.new()
	v2.custom_minimum_size = Vector2(190, 0)
	h2.add_child(v2)
	compass_label = _row(v2, "Big")
	wind_label = _row(v2)
	var p3: PanelContainer = UITheme.plate(CENTRE_W)
	centre.add_child(p3)
	var v3 := VBoxContainer.new()
	p3.add_child(v3)
	line_label = _row(v3, "Head")
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trip_label = _row(v3, "Small")
	trip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p4: PanelContainer = UITheme.plate(CENTRE_W + 180.0)
	p4.visible = false
	centre.add_child(p4)
	hint_label = UITheme.wrap_label("", "", CENTRE_W + 160.0)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p4.add_child(hint_label)
	_hint_plate = p4

	# Top right: cash, stores, date and clock.
	var right: VBoxContainer = _stack(Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var p5: PanelContainer = UITheme.plate(RIGHT_W)
	right.add_child(p5)
	var v5 := VBoxContainer.new()
	p5.add_child(v5)
	cash_label = _row(v5, "Big")
	earned_label = _row(v5, "Small")
	var p6: PanelContainer = UITheme.plate(RIGHT_W)
	right.add_child(p6)
	var v6 := VBoxContainer.new()
	p6.add_child(v6)
	fuel_label = _row(v6)
	ice_label = _row(v6)
	bait_label = _row(v6)
	fish_label = _row(v6)
	var p7: PanelContainer = UITheme.plate(RIGHT_W)
	right.add_child(p7)
	var v7 := VBoxContainer.new()
	p7.add_child(v7)
	date_label = _row(v7, "Head")
	clock_label = _row(v7)
	speed_mode_label = _row(v7)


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


func sync(_delta: float) -> void:
	if g == null or speed_label == null:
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
	earned_label.text = "Total earned %s" % UITheme.yen(g.earned)
	fuel_label.text = "Fuel %d of %d L  (%s)" % [int(round(g.fuel)), int(Data.FUEL_CAP), UITheme.pct(g.fuel / Data.FUEL_CAP)]
	ice_label.text = "Ice %d of %d" % [int(round(g.ice)), int(Data.ICE_CAP)]
	bait_label.text = "Bait %d, using %s" % [int(round(g.bait_total())), g.bait_sel]
	var value: float = 0.0
	for c in g.hold:
		value += float(c.sale_value()) * float(g.market)
	fish_label.text = "Fish in hold %d, about %s" % [g.hold.size(), UITheme.yen(value)]
	date_label.text = w.calendar_date_text()
	clock_label.text = w.clock_text()
	var speed_x: int = _timescale()
	if g.auction_active:
		speed_mode_label.text = "Speed x%d  PAUSED for the auction" % speed_x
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
		text = "Fighting a %s, %d hooks in the water" % [ln.fight.name, n]
	elif ln.phase == Data.SETTING:
		text = "Setting, %d hooks out" % n
	elif ln.phase == Data.SOAKING:
		text = "Soaking, %d hooks out" % n
	elif ln.phase == Data.HAULING:
		text = "Hauling, %d hooks left" % n
	else:
		text = "Line in, no hooks out"
	return text
