class_name GameUI
extends CanvasLayer
## The game interface: HUD readouts, crew bar and message log, speech bubbles, order menu, fight
## panel, chart (C), auction and settlement, the vessel sheet (F1), the controls strip (F5),
## the game over panel and the start hint. It reads main.game, main.orders and main.rig and never
## changes the simulation except through orders, a menu option's call, or the auction methods of Game.
##
## Input: handle_input returns true when a panel used the event. Panels that do not need the mouse
## pass it through, so clicks reach the 3D scene.

const HINT_TIME := 60.0
const HINT_TEXT := "L starts an automatic fishing trip. Click a man to give him orders."
const STRIP_TEXT := "L auto fishing  P set  J haul  C chart\nF1 sheet  1-7 duty  Tab next man\nX Z Space in a fight  F5 hide"

var main = null
var game = null
var orders = null
var rig = null

var hud: Hud
var crew_panel: CrewPanel
var bubbles: CrewBubbles
var fight: FightPanel
var chart: ChartPanel
var sheet: SheetPanel
var auction: AuctionPanel
var menu: OrderMenu
var game_over_box: PanelContainer
var game_over_reason: Label
var new_season_btn: Button
var strip: PanelContainer

var _root: Control
var _ui_time: float = 0.0
var _strip_on: bool = true


func setup(p_main) -> void:
	main = p_main
	_refresh_refs()


func _init() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.get_theme()
	add_child(_root)

	hud = Hud.new()
	_root.add_child(hud)
	crew_panel = CrewPanel.new()
	_root.add_child(crew_panel)
	fight = FightPanel.new()
	fight.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	fight.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(fight)
	bubbles = CrewBubbles.new()
	_root.add_child(bubbles)

	strip = UITheme.plate(0.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip_label: Label = UITheme.label(STRIP_TEXT, "Small")
	strip.add_child(strip_label)
	hud.left_stack.add_child(strip)
	strip.visible = _strip_on

	chart = ChartPanel.new()
	_centre(chart)
	_root.add_child(chart)
	sheet = SheetPanel.new()
	_centre(sheet)
	_root.add_child(sheet)
	auction = AuctionPanel.new()
	_centre(auction)
	_root.add_child(auction)
	menu = OrderMenu.new()
	_root.add_child(menu)
	_build_game_over()


func _centre(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func _build_game_over() -> void:
	game_over_box = UITheme.plate(520.0, "PaperPanel")
	game_over_box.visible = false
	_centre(game_over_box)
	_root.add_child(game_over_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	game_over_box.add_child(v)
	v.add_child(UITheme.label("The season is over", "InkHead"))
	game_over_reason = UITheme.wrap_label("", "InkLabel", 480.0)
	v.add_child(game_over_reason)
	new_season_btn = Button.new()
	new_season_btn.theme_type_variation = "PaperButton"
	new_season_btn.text = "New season"
	new_season_btn.pressed.connect(_on_new_season)
	v.add_child(new_season_btn)


func _refresh_refs() -> void:
	if main == null:
		return
	game = UITheme.prop(main, "game")
	orders = UITheme.prop(main, "orders")
	rig = UITheme.prop(main, "rig")


# --- public API

func show_menu(screen_pos: Vector2, menu_dict: Dictionary) -> void:
	## Order menu at a screen position. Options: {label, enabled, reason, call}.
	if game != null and bool(game.auction_active):
		return
	menu.show_at(screen_pos, menu_dict)


func close_menu() -> void:
	menu.close()


func panel_open() -> bool:
	return menu.is_open() or chart.is_open() or sheet.is_open() or auction.is_open() or game_over_box.visible


func open_chart() -> bool:
	if game == null or bool(game.auction_active):
		return false
	menu.close()
	sheet.close()
	chart.open(game, orders)
	return true


func close_chart() -> void:
	chart.close()


func open_sheet(tab: int = 0) -> void:
	menu.close()
	chart.close()
	sheet.open(tab)


func close_sheet() -> void:
	sheet.close()


func set_strip_visible(on: bool) -> void:
	_strip_on = on
	if strip != null:
		strip.visible = on


func strip_visible() -> bool:
	return _strip_on


func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed:
			return false
		return _on_key(k)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return false
		return _on_mouse(mb.position)
	return false


func sync(delta: float) -> void:
	_ui_time += delta
	_refresh_refs()
	if game == null:
		return
	if bool(game.auction_active):
		chart.close()
		sheet.close()
		menu.close()
	hud.g = game
	hud.orders = orders
	hud.sync(delta)
	crew_panel.sync(game, orders)
	bubbles.sync(main, game)
	fight.sync(game)
	chart.sync(game, orders, delta)
	sheet.sync(game, delta)
	auction.sync(game)
	_sync_game_over()
	var hint_on: bool = _ui_time < HINT_TIME and crew_panel.picks == 0 and not panel_open() and not bool(game.game_over)
	hud.set_hint(HINT_TEXT, hint_on)


func _sync_game_over() -> void:
	var over: bool = bool(game.game_over)
	if over and not game_over_box.visible:
		game_over_reason.text = str(game.game_over_reason) if str(game.game_over_reason) != "" else "The vessel is lost."
	game_over_box.visible = over and not bool(game.auction_active)
	var can_restart: bool = main != null and main.has_method("new_game")
	new_season_btn.visible = can_restart


func _on_new_season() -> void:
	if main != null and main.has_method("new_game"):
		main.new_game()


# --- input routing

func _on_key(k: InputEventKey) -> bool:
	var code: int = int(k.keycode)
	var repeat: bool = k.echo
	if code == KEY_ESCAPE:
		if menu.is_open():
			menu.close()
			return true
		if chart.is_open():
			chart.close()
			return true
		if sheet.is_open():
			sheet.close()
			return true
		if auction.summary_open():
			return auction.handle_summary_key(code)
		return false
	if game != null and bool(game.auction_active):
		if repeat:
			return true
		return auction.handle_key(code, game)
	if auction.summary_open():
		if repeat:
			return true
		return auction.handle_summary_key(code)
	if game_over_box.visible:
		return false
	if chart.is_open():
		if repeat:
			return true
		return chart.handle_key(code)
	if sheet.is_open():
		if repeat:
			return true
		if code == KEY_F1:
			sheet.close()
			return true
		return sheet.handle_key(code)
	if code == KEY_F5 and not repeat:
		set_strip_visible(not _strip_on)
		return true
	if code == KEY_F1 and not repeat:
		open_sheet(0)
		return true
	if code == KEY_C and not repeat:
		if chart.is_open():
			chart.close()
			return true
		return open_chart()
	return false


func _on_mouse(pos: Vector2) -> bool:
	if menu.is_open() and not menu.contains_point(pos):
		# A click elsewhere closes the menu; the click itself still reaches the scene.
		menu.close()
	for c in [menu, chart, sheet, auction, game_over_box]:
		var ctrl: Control = c
		if UITheme.hit(ctrl, pos):
			return true
	return crew_panel.contains_point(pos)
