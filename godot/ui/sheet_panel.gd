class_name SheetPanel
extends PanelContainer
## The vessel sheet (F1) on paper. Three tabs: Ship and catch, Crew, Controls. The Controls tab
## is the help for a new player: the keys and a short guide to running a trip.

const WIDTH := 880.0
const HEIGHT := 580.0
const TEXT_W := 820.0
const REFRESH := 0.25
const HOLD_LIST_MAX := 18

const CONTROL_LINES := [
	"L: start or stop the automatic fishing trip (three days out, then home).",
	"P: one manual set.   J: haul now.   M: stern roller.   K: cycle the bait.",
	"Click a man to select him. Right click the deck or a station to send him there.",
	"1 longline setting   2 hauling   3 cleaning fish   4 rest   5 dressing fish   6 engine watch   7 helm watch",
	"C: the chart. Left click adds a waypoint, right click on one removes it, Enter sets the course, Esc closes.",
	"Arrow keys steer when the helm is manned. Space: brake. A: anchor. D: go alongside. T: speed x1, x3, x6.",
	"During a fish fight: hold X to tighten the line, Z to ease it, Space to brake. Keep the needle in the green.",
	"At the quay: keys 1 to 4 sell a fish to that buyer, K keeps it, A accepts all. Enter or Space closes the settlement.",
	"F1: this sheet (Tab, left and right switch tabs).   F5: show or hide the short key strip.",
]
const GUIDE_LINES := [
	"Running a trip, first time:",
	"1. Press L. The captain takes her out, the crew sets the line, soaks it and hauls it.",
	"2. Watch the readouts. Fuel, ice and bait are on the right; the line stage is at the top.",
	"3. Give a man a job by clicking him and pressing a duty key (1 to 7), or right click the deck to send him.",
	"4. When the trip is over she comes alongside. The fish block opens: sell each fish to a buyer.",
	"5. The settlement pays the crew, buys ice, fuel and bait, and the next trip can start.",
]

const TAB_NAMES := ["Ship and catch", "Crew", "Controls"]

var g = null
var _tab: int = 0
var _tab_btns: Array = []
var _pages: Array = []
var _ship_box: VBoxContainer
var _crew_grid: GridContainer
var _refresh_t: float = 0.0


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = "PaperPanel"
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	for i in range(TAB_NAMES.size()):
		var b := Button.new()
		b.theme_type_variation = "PaperButton"
		b.text = TAB_NAMES[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(200, 36)
		b.pressed.connect(_select.bind(i))
		bar.add_child(b)
		_tab_btns.append(b)
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.custom_minimum_size = Vector2(WIDTH - 24.0, HEIGHT - 80.0)
	root.add_child(pages)

	var s1 := ScrollContainer.new()
	s1.name = "Ship and catch"
	s1.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.add_child(s1)
	_pages.append(s1)
	_ship_box = VBoxContainer.new()
	_ship_box.custom_minimum_size = Vector2(TEXT_W, 0)
	_ship_box.add_theme_constant_override("separation", 6)
	s1.add_child(_ship_box)

	var s2 := ScrollContainer.new()
	s2.name = "Crew"
	s2.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.add_child(s2)
	_pages.append(s2)
	var crew_box := VBoxContainer.new()
	crew_box.add_theme_constant_override("separation", 8)
	s2.add_child(crew_box)
	_crew_grid = GridContainer.new()
	_crew_grid.columns = 8
	_crew_grid.add_theme_constant_override("h_separation", 16)
	_crew_grid.add_theme_constant_override("v_separation", 6)
	crew_box.add_child(_crew_grid)

	var s3 := ScrollContainer.new()
	s3.name = "Controls"
	s3.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.add_child(s3)
	_pages.append(s3)
	var help := VBoxContainer.new()
	help.custom_minimum_size = Vector2(TEXT_W, 0)
	help.add_theme_constant_override("separation", 6)
	s3.add_child(help)
	for line in GUIDE_LINES:
		help.add_child(UITheme.wrap_label(line, "InkHead" if line.ends_with(":") else "InkLabel", TEXT_W))
	help.add_child(UITheme.label("", "InkSmall"))
	help.add_child(UITheme.label("Keys", "InkHead"))
	for line in CONTROL_LINES:
		help.add_child(UITheme.wrap_label(line, "InkLabel", TEXT_W))
	_select(0)


func is_open() -> bool:
	return visible


func open(tab: int = 0) -> void:
	visible = true
	_select(tab)
	_refresh_t = 0.0


func _select(i: int) -> void:
	_tab = clampi(i, 0, _pages.size() - 1)
	for k in range(_pages.size()):
		(_pages[k] as Control).visible = (k == _tab)
		(_tab_btns[k] as Button).button_pressed = (k == _tab)


func close() -> void:
	visible = false


func current_tab() -> int:
	return _tab


func handle_key(code: int) -> bool:
	## TAB and the left and right arrows switch tabs; every other key press is used by the sheet.
	var n: int = _pages.size()
	if code == KEY_TAB or code == KEY_RIGHT:
		_select((_tab + 1) % n)
	elif code == KEY_LEFT:
		_select((_tab + n - 1) % n)
	return true


func sync(game, delta: float) -> void:
	g = game
	if not visible or g == null:
		return
	_refresh_t -= delta
	if _refresh_t > 0.0:
		return
	_refresh_t = REFRESH
	_refresh_ship()
	_refresh_crew()


func _clear(box: Node) -> void:
	for c in box.get_children():
		c.queue_free()
		box.remove_child(c)


func _refresh_ship() -> void:
	_clear(_ship_box)
	var ship = g.ship
	var w = g.world
	var lines: Array = [
		"Fuel %d of %d litres (%s). Ice %d of %d. Hold at %.1f C." % [int(round(g.fuel)), int(Data.FUEL_CAP),
				UITheme.pct(g.fuel / Data.FUEL_CAP), int(round(g.ice)), int(Data.ICE_CAP), float(g.hold_temp)],
		"Bait: %d in the boxes, using %s. Gaffs: %d of %d." % [int(round(g.bait_total())), g.bait_sel, g.gaffs, Data.GAFFS],
		"Cash %s. Total earned so far %s." % [UITheme.yen(g.cash), UITheme.yen(g.earned)],
		"Water: on deck %s, in the engine bilge %s, in the ice hold %s. Hull state: %s." % [
				UITheme.pct(float(ship.flood)), UITheme.pct(float(ship.engine_flood)),
				UITheme.pct(float(ship.hold_flood)), str(ship.flood_state).capitalize()],
		"Engine: %s. Line: %s." % [g.engine_status().capitalize(), Hud.line_stage_text(g).replace("\n", " ")],
		"Roller: %s. Wind %s %d kn. Sea %.2f. %s." % [g.line.roller_state(), g.weather.wind_from(),
				g.weather.wind_kt(), float(w.sea_state), g.weather.label()],
	]
	for line in lines:
		_ship_box.add_child(UITheme.wrap_label(str(line), "InkLabel", TEXT_W))
	_ship_box.add_child(UITheme.label("In the hold", "InkHead"))
	if g.hold.is_empty():
		_ship_box.add_child(UITheme.label("The hold is empty.", "InkLabel"))
	var value: float = 0.0
	for c in g.hold:
		value += float(c.sale_value()) * float(g.market)
	var shown: int = 0
	for c in g.hold:
		if shown >= HOLD_LIST_MAX:
			break
		_ship_box.add_child(UITheme.label("%s: grade %s, quality %s, about %s" % [
				str(c.name).capitalize(), str(c.grade()), UITheme.pct(float(c.quality)),
				UITheme.yen(float(c.sale_value()) * float(g.market))], "InkLabel"))
		shown += 1
	if g.hold.size() > shown:
		_ship_box.add_child(UITheme.label("and %d more." % (g.hold.size() - shown), "InkSmall"))
	if not g.hold.is_empty():
		_ship_box.add_child(UITheme.label("Estimated value of the catch: about %s at the market index x%.2f." % [
				UITheme.yen(value), float(g.market)], "InkSmall"))


func _refresh_crew() -> void:
	_clear(_crew_grid)
	for head in ["Name", "Role", "Task", "Health", "Tired", "Morale", "Skill", "Owed"]:
		_crew_grid.add_child(UITheme.label(head, "InkHead"))
	for s in g.sailors:
		if int(s.mode) == Data.DEAD:
			continue
		_crew_grid.add_child(UITheme.label(str(s.name), "InkLabel"))
		_crew_grid.add_child(UITheme.label(String(Data.ROLE_NAMES[int(s.role)]).capitalize(), "InkLabel"))
		_crew_grid.add_child(UITheme.label(CrewPanel.task_words(s), "InkLabel"))
		_crew_grid.add_child(UITheme.label(UITheme.pct(float(s.health)), "InkLabel"))
		_crew_grid.add_child(UITheme.label(UITheme.pct(float(s.fatigue)), "InkLabel"))
		_crew_grid.add_child(UITheme.label(UITheme.pct(float(s.morale)), "InkLabel"))
		_crew_grid.add_child(UITheme.label(UITheme.pct(float(s.skill)), "InkLabel"))
		_crew_grid.add_child(UITheme.label(UITheme.yen(float(s.owed)), "InkLabel"))
