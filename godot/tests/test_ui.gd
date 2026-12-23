extends "res://tests/test_base.gd"
## Headless checks for the game interface. A real Game, a stub main and a stub orders. The UI is
## added to the scene tree root so its controls exist; nothing here waits for frames.

class StubOrders extends RefCounted:
	var timescale: int = 1
	var routes: Array = []
	var cleared: int = 0
	var selected = null

	func set_route(points: Array) -> void:
		routes.append(points.duplicate())

	func clear_route() -> void:
		cleared += 1

	func select(s) -> void:
		selected = s


class StubMain extends Node3D:
	var game = null
	var orders = null
	var rig = null
	var crew_view = null
	var new_games: int = 0

	func new_game() -> void:
		new_games += 1


func _tree_root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _setup(with_orders: bool = true) -> Array:
	## Returns [ui, main, game, orders]. The UI is in the tree; drop it with _drop().
	var g = load("res://sim/game.gd").new()
	var orders = StubOrders.new() if with_orders else null
	var main := StubMain.new()
	main.game = g
	main.orders = orders
	var ui := GameUI.new()
	ui.setup(main)
	_tree_root().add_child(ui)
	return [ui, main, g, orders]


func _drop(ui: GameUI, main: StubMain) -> void:
	_tree_root().remove_child(ui)
	ui.free()
	main.free()


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


func _click(pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.button_index = button
	e.pressed = true
	return e


func _buttons(box: Node) -> Array:
	var out: Array = []
	for c in box.get_children():
		if c is Button:
			out.append(c)
	return out


func test_sync_runs_100_frames() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var g = parts[2]
	for i in range(100):
		g.update(1.0 / 60.0, {})
		ui.sync(1.0 / 60.0)
	check(ui.hud.speed_label.text != "", "speed readout is filled")
	check(ui.crew_panel._cards.size() == g.sailors.size(), "one crew card per sailor: %d" % ui.crew_panel._cards.size())
	_drop(ui, main)


func test_hud_matches_game() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var g = parts[2]
	g.cash = 12345
	g.world.believed_speed = 250.0
	g.world.max_speed = 500.0
	ui.sync(0.016)
	var kt: float = 10.0 * 250.0 / 500.0
	check(ui.hud.speed_label.text == "SPD %.1f kn" % kt, "speed text '%s'" % ui.hud.speed_label.text)
	check(ui.hud.cash_label.text == "\u00a512,345", "cash text '%s'" % ui.hud.cash_label.text)
	check(ui.hud.cash_label.text == UITheme.yen(g.cash), "cash text uses UITheme.yen")
	check(ui.hud.line_label.text.begins_with("Line in"), "line stage with no hooks: '%s'" % ui.hud.line_label.text)
	_drop(ui, main)


func test_menu_callable_and_disabled() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var hits: Array = [0, 0]
	var menu := {"title": "Takeda", "options": [
		{"label": "Haul", "enabled": true, "reason": "", "call": Callable(func(): hits[0] += 1)},
		{"label": "Set", "enabled": false, "reason": "No line", "call": Callable(func(): hits[1] += 1)},
	]}
	ui.show_menu(Vector2(300.0, 200.0), menu)
	check(ui.menu.is_open(), "menu opens")
	check(ui.menu.option_count() == 2, "two options")
	check(ui.panel_open(), "menu counts as a panel")
	var btns: Array = _buttons(ui.menu._list)
	check(btns.size() == 2, "two buttons")
	if btns.size() == 2:
		check((btns[1] as Button).disabled, "disabled option is greyed")
		(btns[1] as Button).pressed.emit()
		check(hits[1] == 0, "disabled option does not call")
		check(ui.menu.is_open(), "disabled press keeps the menu open")
		(btns[0] as Button).pressed.emit()
		check(hits[0] == 1, "enabled option calls its Callable once")
		check(not ui.menu.is_open(), "menu closes after a choice")
	ui.show_menu(Vector2(300.0, 200.0), menu)
	check(ui.handle_input(_key(KEY_ESCAPE)), "Esc closes the menu and is used")
	check(not ui.menu.is_open(), "menu closed by Esc")
	ui.show_menu(Vector2(300.0, 200.0), menu)
	var inside: Vector2 = UITheme.hit_rect(ui.menu).get_center()
	check(ui.handle_input(_click(inside)), "click on the menu is used by the menu")
	check(ui.menu.is_open(), "click on the menu keeps it open")
	check(not ui.handle_input(_click(Vector2(1000.0, 300.0))), "click elsewhere is not consumed")
	check(not ui.menu.is_open(), "click elsewhere closes the menu")
	_drop(ui, main)


func test_auction_key_one_sells_one() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var g = parts[2]
	var w = g.world
	w.ship_pos = w.berth
	w.speed = 0.0
	w.destination = null
	w.dock_state = null
	g.hold.clear()
	var Cat = load("res://sim/catch.gd")
	for i in range(3):
		var c = Cat.new("albacore", 2400.0, 0.9)
		c.bled = true
		c.gutted = true
		g.hold.append(c)
	var opened: bool = g._open_auction()
	check(opened and g.auction_active, "auction opens when docked with fish")
	ui.sync(0.016)
	check(ui.auction.is_open(), "auction panel shows")
	check(ui.panel_open(), "auction counts as a panel")
	var before: int = g.hold.size()
	var cash_before: int = g.cash
	check(ui.handle_input(_key(KEY_1)), "key 1 is used by the auction")
	check(g.hold.size() == before - 1, "key 1 sells one fish (%d -> %d)" % [before, g.hold.size()])
	check(g.cash > cash_before, "cash rises after the sale")
	check(ui.handle_input(_key(KEY_L)), "auction is modal: other keys are used")
	check(g.hold.size() == before - 1, "L does not sell")
	check(ui.handle_input(_key(KEY_A)), "A accepts all the rest")
	ui.sync(0.016)
	check(not g.auction_active, "accept-all closes the auction")
	check(ui.auction.summary_open(), "settlement summary is shown after the auction")
	var lines: Array = ui.auction.summary_lines()
	check(lines.size() == 7, "settlement summary has seven lines (%d)" % lines.size())
	check(str(lines[0]).begins_with("Sales: 3 fish"), "summary counts the three sales: '%s'" % str(lines[0]))
	check(ui.handle_input(_key(KEY_ENTER)), "Enter closes the settlement")
	check(not ui.auction.is_open(), "settlement closed")
	_drop(ui, main)


func test_chart_clicks_and_enter_set_route() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var orders = parts[3]
	ui.sync(0.016)
	check(ui.open_chart(), "chart opens")
	check(ui.chart.is_open() and ui.panel_open(), "chart is open and counts as a panel")
	var wp: Array = [Vector2(1200.0, -200.0), Vector2(2600.0, 900.0)]
	for p in wp:
		ui.chart.click(ui.chart.local_of(p), MOUSE_BUTTON_LEFT)
	check(ui.handle_input(_key(KEY_ENTER)), "Enter is used by the chart")
	check(orders.routes.size() == 1, "Enter calls set_route once")
	if orders.routes.size() == 1:
		var route: Array = orders.routes[0]
		check(route.size() == 2, "two waypoints sent")
		for i in range(mini(2, route.size())):
			var d: float = (route[i] as Vector2).distance_to(wp[i])
			check(d <= 100.0, "waypoint %d within 100 units of the click (%.2f)" % [i, d])
	check(not ui.chart.is_open(), "chart closes after Enter")
	# Right click on a waypoint removes it.
	ui.open_chart()
	ui.chart.click(ui.chart.local_of(wp[0]), MOUSE_BUTTON_LEFT)
	ui.chart.click(ui.chart.local_of(wp[0]), MOUSE_BUTTON_RIGHT)
	check(ui.chart.route_points().size() == 0, "right click on a waypoint removes it")
	ui.chart.click(ui.chart.local_of(wp[0]), MOUSE_BUTTON_LEFT)
	check(ui.handle_input(_key(KEY_ESCAPE)), "Esc closes the chart")
	check(not ui.chart.is_open(), "chart closed by Esc")
	_drop(ui, main)


func test_panel_open_for_each_panel() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var g = parts[2]
	ui.sync(0.016)
	check(not ui.panel_open(), "no panel at start (hint and strip are not panels)")
	ui.open_chart()
	check(ui.panel_open(), "chart panel_open")
	ui.open_chart()
	ui.handle_input(_key(KEY_C))
	check(not ui.chart.is_open() and not ui.panel_open(), "C closes the chart")
	ui.handle_input(_key(KEY_F1))
	check(ui.sheet.is_open() and ui.panel_open(), "F1 opens the sheet")
	check(ui.sheet.current_tab() == 0, "F1 opens the ship tab")
	ui.handle_input(_key(KEY_TAB))
	check(ui.sheet.current_tab() == 1, "Tab moves to the crew tab")
	ui.handle_input(_key(KEY_F1))
	check(not ui.sheet.is_open() and not ui.panel_open(), "F1 closes the sheet")
	ui.open_sheet(2)
	check(ui.sheet.current_tab() == 2 and ui.panel_open(), "help is the controls tab of the sheet")
	ui.handle_input(_key(KEY_ESCAPE))
	check(not ui.panel_open(), "Esc closes the sheet")
	g.game_over = true
	g.game_over_reason = "The boat foundered."
	ui.sync(0.016)
	check(ui.game_over_box.visible and ui.panel_open(), "game over panel shows")
	check(ui.game_over_reason.text == "The boat foundered.", "game over reason shown")
	check(ui.new_season_btn.visible, "New season button shown when main has new_game")
	ui.new_season_btn.pressed.emit()
	check(main.new_games == 1, "New season calls main.new_game")
	g.game_over = false
	ui.sync(0.016)
	check(not ui.game_over_box.visible, "game over hides when the flag clears")
	_drop(ui, main)


func test_strip_toggle_and_mouse_filter() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	check(ui.strip_visible(), "controls strip is on at first start")
	check(ui.handle_input(_key(KEY_F5)), "F5 is used")
	check(not ui.strip_visible(), "F5 hides the strip")
	ui.handle_input(_key(KEY_F5))
	check(ui.strip_visible(), "F5 shows the strip again")
	check(ui.hud.speed_label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD labels ignore the mouse")
	check(ui.fight.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fight panel ignores the mouse")
	check(ui.bubbles.mouse_filter == Control.MOUSE_FILTER_IGNORE, "bubbles ignore the mouse")
	check(not ui.handle_input(_click(Vector2(640.0, 400.0))), "a click on empty sea is not consumed")
	_drop(ui, main)


func test_fight_panel_follows_the_line() -> void:
	var parts: Array = _setup()
	var ui: GameUI = parts[0]
	var main: StubMain = parts[1]
	var g = parts[2]
	ui.sync(0.016)
	check(not ui.fight.visible, "no fight panel without a fish")
	var Fight = load("res://sim/fight.gd")
	var hook := {"name": "albacore", "pos": Vector2.ZERO}
	g.line.fight = Fight.new(hook)
	ui.sync(0.016)
	check(ui.fight.visible, "fight panel shows while a fish is on")
	check(not ui.panel_open(), "fight panel is not a modal panel")
	g.line.fight = null
	ui.sync(0.016)
	check(not ui.fight.visible, "fight panel hides after the fight")
	_drop(ui, main)
