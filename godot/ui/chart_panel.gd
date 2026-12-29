class_name ChartPanel
extends PanelContainer
## Paper chart (key C): coast (world.land_w), berth, breakwater, the ship's believed position and
## heading, known hotspots (detected_by is set), depth tint and the staged route.
## Left click adds a waypoint; right click on a waypoint removes it; Enter commits through
## orders.set_route; Esc or C closes. Distance and arrival follow the Python chart rules:
## world units per nautical mile = 185.2 * scale, speed = max(0.7, 10 * max(speed, 175) / max_speed).

const MAP_W := 900.0
const MAP_H := 500.0
const VIEW_COAST := Rect2(-1200.0, -2600.0, 6400.0, 3800.0)
const GROUNDS_MARGIN := 6000.0       # world units round the harbour and the grounds on the grounds view
const BAR_NM_STEPS := [10.0, 20.0, 50.0, 100.0, 200.0]   # grounds scale bar: the largest that fits the map
const HIT_PX := 10.0
const NM_PER_DESIGN_UNIT := 185.2
const DEPTH_CELLS := 48
const REDRAW_EVERY := 0.5

var g = null
var orders = null

var _mode: String = "coast"
var _route: Array = []                 # Vector2 world points, in order
var _view: Rect2 = VIEW_COAST
var _k: float = 1.0
var _pad: Vector2 = Vector2.ZERO
var _map: MapView
var _mode_btn: Button
var _status: Label
var _redraw_t: float = 0.0


class MapView extends Control:
	var host = null

	func _init() -> void:
		custom_minimum_size = Vector2(ChartPanel.MAP_W, ChartPanel.MAP_H)
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func _draw() -> void:
		if host != null:
			host.paint(self)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
				if host != null:
					host.click(mb.position, mb.button_index)
				accept_event()


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = "PaperPanel"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title: Label = UITheme.label("Chart: the coast and the fishing grounds", "InkHead")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_mode_btn = Button.new()
	_mode_btn.theme_type_variation = "PaperButton"
	_mode_btn.text = "Show the grounds"
	_mode_btn.pressed.connect(_toggle_mode)
	head.add_child(_mode_btn)
	_map = MapView.new()
	_map.host = self
	v.add_child(_map)
	_status = UITheme.wrap_label("", "InkLabel", MAP_W)
	v.add_child(_status)
	v.add_child(UITheme.wrap_label("Left click: add a waypoint. Right click on a waypoint: remove it. Enter: set this course. Esc or C: close.",
			"InkSmall", MAP_W))
	_fit()


# --- state

func is_open() -> bool:
	return visible


func open(game, p_orders) -> void:
	g = game
	orders = p_orders
	_route = []
	if g != null:
		for p in g.world.route_waypoints:
			_route.append(Vector2(p))
	visible = true
	_refresh_status()
	_map.queue_redraw()


func close() -> void:
	visible = false


func sync(game, p_orders, delta: float) -> void:
	g = game
	orders = p_orders
	if not visible:
		return
	_redraw_t -= delta
	if _redraw_t <= 0.0:
		_redraw_t = REDRAW_EVERY
		_refresh_status()
		_map.queue_redraw()


func route_points() -> Array:
	return _route.duplicate()


func mode() -> String:
	return _mode


# --- mapping (map-local pixels <-> world coordinates)

static func grounds_view() -> Rect2:
	## The harbour and the fishing grounds (180 nm out, Data.FISH_GROUND) with a margin, in world units.
	var far: Vector2 = Data.FISH_GROUND * Data.WORLD_SCALE
	var lo := Vector2(-2.0 * GROUNDS_MARGIN, -2.0 * GROUNDS_MARGIN)     # more room above: the coast and harbour labels sit there
	var hi: Vector2 = far + Vector2(GROUNDS_MARGIN, GROUNDS_MARGIN)
	return Rect2(lo, hi - lo)


func _fit() -> void:
	_view = grounds_view() if _mode == "grounds" else VIEW_COAST
	_k = minf(MAP_W / _view.size.x, MAP_H / _view.size.y)
	_pad = (Vector2(MAP_W, MAP_H) - _view.size * _k) * 0.5


func local_of(p: Vector2) -> Vector2:
	## Map-local pixel for a world point.
	return (p - _view.position) * _k + _pad


func world_of(l: Vector2) -> Vector2:
	## World point under a map-local pixel.
	return (l - _pad) / _k + _view.position


func _toggle_mode() -> void:
	_mode = "coast" if _mode == "grounds" else "grounds"
	_mode_btn.text = "Show the coast" if _mode == "grounds" else "Show the grounds"
	_fit()
	_map.queue_redraw()


# --- input

func click(local: Vector2, button: int) -> void:
	## Mouse press on the map at a map-local position.
	if not visible:
		return
	var idx: int = _near(local)
	if button == MOUSE_BUTTON_RIGHT:
		if idx >= 0:
			_route.remove_at(idx)
			_after_edit()
		return
	if button == MOUSE_BUTTON_LEFT and idx < 0:
		_route.append(world_of(local))
		_after_edit()


func _near(local: Vector2) -> int:
	for i in range(_route.size()):
		if local_of(_route[i]).distance_to(local) <= HIT_PX:
			return i
	return -1


func _after_edit() -> void:
	_refresh_status()
	_map.queue_redraw()


func handle_key(code: int) -> bool:
	## Keys while the chart is open. Every key press is used, so the sea does not move underneath.
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		commit()
		return true
	if code == KEY_C or code == KEY_ESCAPE:
		close()
		return true
	return true


func commit() -> void:
	if orders != null:
		if _route.is_empty() and orders.has_method("clear_route"):
			orders.clear_route()
		elif not _route.is_empty() and orders.has_method("set_route"):
			orders.set_route(_route.duplicate())
	close()


# --- distance and time (Python chart rules)

func _units_per_nm() -> float:
	return NM_PER_DESIGN_UNIT * float(g.world.scale)


func route_nm() -> float:
	if g == null:
		return 0.0
	var prev: Vector2 = Vector2(g.world.believed_pos)
	var total: float = 0.0
	for p in _route:
		total += prev.distance_to(p)
		prev = p
	return total / _units_per_nm()


func speed_knots() -> float:
	var w = g.world
	return maxf(0.7, 10.0 * maxf(float(w.speed), 175.0) / maxf(1.0, float(w.max_speed)))


func _refresh_status() -> void:
	if g == null:
		_status.text = ""
		return
	var w = g.world
	var berth_nm: float = Vector2(w.believed_pos).distance_to(w.berth) / _units_per_nm()
	var kt: float = speed_knots()
	var text: String = "Berth is %.1f nm off. Speed %.1f kn." % [berth_nm, kt]
	if _route.is_empty():
		text = "No course set. Click the sea to plot one. " + text
	else:
		var nm: float = route_nm()
		var minutes: float = 60.0 * nm / kt
		text = "Course: %d point%s, %.1f nm to the last point, about %s at %.1f kn. %s" % [
			_route.size(), "" if _route.size() == 1 else "s", nm, _hm(minutes), kt, text]
	_status.text = text + " The position shown is the crew's estimate."


static func _hm(minutes: float) -> String:
	var total: int = int(round(minutes))
	return "%d h %02d min" % [total / 60, total % 60]


# --- painting (called from MapView._draw)

func paint(ci: CanvasItem) -> void:
	var font: Font = ThemeDB.fallback_font
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(MAP_W, MAP_H)), Color(0.86, 0.90, 0.88), true)
	if g == null:
		return
	var w = g.world
	# Depth tint: shallow is pale, deep is darker. Sampled on a grid over the view.
	var cell: float = _view.size.x / float(DEPTH_CELLS)
	var rows: int = int(ceil(_view.size.y / cell))
	var px: float = cell * _k + 1.0
	for r in range(rows):
		for c in range(DEPTH_CELLS):
			var wc: Vector2 = _view.position + Vector2((c + 0.5) * cell, (r + 0.5) * cell)
			var d: float = wc.distance_to(Data.HARBOUR) / float(w.scale)
			var depth: float = float(w.bottom_m(d))
			var t: float = Data.smooth(25.0, 700.0, depth)
			var col: Color = Color(0.80, 0.88, 0.86).lerp(Color(0.46, 0.60, 0.66), t)
			var tl: Vector2 = local_of(_view.position + Vector2(c * cell, r * cell))
			ci.draw_rect(Rect2(tl, Vector2(px, px)), col, true)
	# Coast.
	var land: PackedVector2Array = PackedVector2Array()
	for p in w.land_w:
		land.append(local_of(p))
	if land.size() >= 3:
		ci.draw_colored_polygon(land, Color(0.88, 0.82, 0.66))
		var outline: PackedVector2Array = land.duplicate()
		outline.append(land[0])
		ci.draw_polyline(outline, UITheme.INK_DIM, 1.5, true)
	# Breakwater and berth.
	ci.draw_line(local_of(w.bw_a), local_of(w.bw_b), UITheme.INK, 3.0, true)
	ci.draw_string(font, local_of(w.bw_b) + Vector2(6, 4), "Breakwater", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
	var bp: Vector2 = local_of(w.berth)
	ci.draw_arc(bp, 7.0, 0.0, TAU, 24, UITheme.INK, 2.0, true)
	ci.draw_string(font, bp + Vector2(10, 4), "Berth", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
	if _view.has_point(Data.HARBOUR):
		var hp: Vector2 = local_of(Data.HARBOUR)
		ci.draw_string(font, hp + Vector2(10, -6), "Harbour", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
	# The fishing grounds, when the view holds them.
	var fg: Vector2 = w.fishing_ground()
	if _view.has_point(fg):
		var fgp: Vector2 = local_of(fg)
		ci.draw_arc(fgp, 9.0, 0.0, TAU, 32, Color(0.18, 0.36, 0.70), 2.5, true)
		ci.draw_string(font, fgp + Vector2(-70, -14), "Fishing grounds, %d nm" % int(Data.GROUND_NM),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.14, 0.28, 0.58))
	# Known hotspots: only those a lookout has picked out.
	for spot in w.hotspots:
		if spot.detected_by == null:
			continue
		var sc: Vector2 = local_of(spot.pos())
		var rad: float = clampf(float(spot.radius) * _k, 8.0, 160.0)
		ci.draw_arc(sc, rad, 0.0, TAU, 48, Color(0.72, 0.26, 0.18, 0.85), 2.0, true)
		ci.draw_string(font, sc + Vector2(-60.0, -rad - 6.0), "Known fish: %s" % str(spot.species),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.60, 0.20, 0.14))
	# Staged route from the believed position.
	var prev: Vector2 = local_of(Vector2(w.believed_pos))
	for i in range(_route.size()):
		var lp: Vector2 = local_of(_route[i])
		ci.draw_line(prev, lp, Color(0.72, 0.18, 0.14), 2.5, true)
		ci.draw_circle(lp, 6.0, Color(0.72, 0.18, 0.14))
		ci.draw_string(font, lp + Vector2(8, -6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
		prev = lp
	# The ship: a triangle pointing along the believed heading.
	var sp: Vector2 = local_of(Vector2(w.believed_pos))
	var dir: Vector2 = Vector2.RIGHT.rotated(float(w.believed_heading))
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	ci.draw_colored_polygon(PackedVector2Array([sp + dir * 13.0, sp - dir * 8.0 + perp * 7.0, sp - dir * 8.0 - perp * 7.0]),
			Color(0.10, 0.10, 0.12))
	ci.draw_string(font, sp + Vector2(-40, 30), "Ship (estimate)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
	# Scale bar: 5 nm on the coast; on the grounds the largest round number of nm that fits the bar.
	var bar_nm: float = 5.0
	if _mode == "grounds":
		bar_nm = BAR_NM_STEPS[0]
		for step in BAR_NM_STEPS:
			if float(step) * _units_per_nm() * _k <= 200.0:
				bar_nm = float(step)
	var bar_px: float = bar_nm * _units_per_nm() * _k
	var by: float = MAP_H - 22.0
	ci.draw_line(Vector2(16, by), Vector2(16 + bar_px, by), UITheme.INK, 2.0, true)
	ci.draw_string(font, Vector2(16, by - 6.0), "%d nm" % int(bar_nm), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
	# North arrow.
	ci.draw_line(Vector2(MAP_W - 30, 50), Vector2(MAP_W - 30, 20), UITheme.INK, 2.0, true)
	ci.draw_string(font, Vector2(MAP_W - 36, 66), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.INK)
