class_name AuctionPanel
extends PanelContainer
## The fish block, shown while game.auction_active. One fish at a time with its grade, value and
## condition; the offers as buttons 1-4 (K keeps the fish, A accepts all). The auction is modal:
## every key press is used while it is open. When it closes, a settlement summary (sales, wages,
## fuel, ice, bait, gaffs) is shown until it is dismissed. Amounts come from the log lines that
## game_shore.gd writes during the settlement.

const WIDTH := 720.0
const MAX_OFFERS := 4

var _was_active: bool = false
var _log_mark: int = 0
var _summary_open: bool = false
var _summary_lines: Array = []
var _game_ref = null
var _sig: String = ""
var _summary_shown: bool = false

var _fish_box: VBoxContainer
var _offer_box: VBoxContainer
var _offer_hint: Label
var _total_label: Label
var _keep_btn: Button
var _accept_btn: Button
var _summary_box: VBoxContainer
var _continue_btn: Button
var _built: bool = false


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = "PaperPanel"
	custom_minimum_size = Vector2(WIDTH, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(UITheme.label("Fish block: the auction", "InkHead"))

	_fish_box = VBoxContainer.new()
	_fish_box.add_theme_constant_override("separation", 4)
	v.add_child(_fish_box)

	_offer_hint = UITheme.label("Offers. Press 1 to 4 to sell to that buyer.", "InkSmall")
	v.add_child(_offer_hint)
	_offer_box = VBoxContainer.new()
	_offer_box.add_theme_constant_override("separation", 6)
	v.add_child(_offer_box)

	_total_label = UITheme.label("", "InkLabel")
	v.add_child(_total_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_keep_btn = Button.new()
	_keep_btn.theme_type_variation = "PaperButton"
	_keep_btn.text = "K  Keep this fish for another session"
	_keep_btn.pressed.connect(_on_keep)
	row.add_child(_keep_btn)
	_accept_btn = Button.new()
	_accept_btn.theme_type_variation = "PaperButton"
	_accept_btn.text = "A  Accept all remaining offers"
	_accept_btn.pressed.connect(_on_accept)
	row.add_child(_accept_btn)

	_summary_box = VBoxContainer.new()
	_summary_box.add_theme_constant_override("separation", 5)
	_summary_box.visible = false
	v.add_child(_summary_box)
	_continue_btn = Button.new()
	_continue_btn.theme_type_variation = "PaperButton"
	_continue_btn.text = "Continue (Enter)"
	_continue_btn.pressed.connect(close_summary)
	v.add_child(_continue_btn)
	_continue_btn.visible = false
	_built = true


# --- state

func is_open() -> bool:
	return visible


func summary_open() -> bool:
	return _summary_open


func close_summary() -> void:
	_summary_open = false
	visible = false


func summary_lines() -> Array:
	return _summary_lines.duplicate()


func sync(game) -> void:
	if not _built or game == null:
		return
	_game_ref = game
	var active: bool = bool(game.auction_active)
	if active and not _was_active:
		_log_mark = int(game.log_total)
		_summary_open = false
		_sig = ""
	if _was_active and not active:
		_summary_lines = settlement_lines(game, _log_mark)
		_summary_open = true
		_summary_shown = false
	_was_active = active
	if active:
		_show_auction(game)
	elif _summary_open:
		_show_summary()
	else:
		visible = false


func _show_auction(game) -> void:
	visible = true
	_summary_box.visible = false
	_continue_btn.visible = false
	_fish_box.visible = true
	_offer_box.visible = true
	_offer_hint.visible = true
	_keep_btn.visible = true
	_accept_btn.visible = true
	var n: int = game.hold.size()
	var idx: int = int(game.auction_index)
	_total_label.text = "Sold so far: %d fish for %s. Fish still in the hold: %d." % [
		int(game.auction_session_sold), UITheme.yen(float(game.auction_session_total)), n]
	if idx >= n:
		return
	var fish = game.hold[idx]
	# Rebuild the buttons only when the fish or its offers change, so a click is never lost.
	var sig: String = "%d|%d|%s|%d" % [idx, (game.auction_offers as Array).size(), str(fish.name), int(game.auction_session_sold)]
	if sig == _sig:
		return
	_sig = sig
	for c in _fish_box.get_children():
		c.queue_free()
	for c in _offer_box.get_children():
		c.queue_free()
	_fish_box.add_child(UITheme.label("Fish %d of %d in the hold: %s, grade %s" % [idx + 1, n,
			str(fish.name).capitalize(), str(fish.grade())], "InkLabel"))
	var condition: String = "bled and dressed" if (fish.bled and fish.gutted) else ("bled, not dressed" if fish.bled else "not bled")
	_fish_box.add_child(UITheme.label("Quality %s. Condition: %s. Core %.1f C. Value about %s." % [
		UITheme.pct(float(fish.quality)), condition, float(fish.core), UITheme.yen(float(fish.sale_value()))], "InkSmall"))
	var offers: Array = game.auction_offers
	if offers.is_empty():
		_offer_box.add_child(UITheme.label("No buyers for this fish today. Keep it or accept all.", "InkLabel"))
	for i in range(mini(MAX_OFFERS, offers.size())):
		var offer: Array = offers[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_offer_box.add_child(row)
		var b := Button.new()
		b.theme_type_variation = "PaperButton"
		b.text = "%d  %s   %s" % [i + 1, str(offer[0]), UITheme.yen(float(offer[1]))]
		b.custom_minimum_size = Vector2(300, 36)
		b.pressed.connect(_on_sell.bind(i))
		row.add_child(b)
		row.add_child(UITheme.label(str(offer[2]), "InkSmall"))
	if offers.size() > MAX_OFFERS:
		_offer_box.add_child(UITheme.label("%d more offers are not shown; only the best four can be taken with the keys." %
				(offers.size() - MAX_OFFERS), "InkSmall"))


func _show_summary() -> void:
	visible = true
	_fish_box.visible = false
	_offer_box.visible = false
	_offer_hint.visible = false
	_keep_btn.visible = false
	_accept_btn.visible = false
	_total_label.text = ""
	_summary_box.visible = true
	_continue_btn.visible = true
	if _summary_shown:
		return
	_summary_shown = true
	for c in _summary_box.get_children():
		c.queue_free()
	_summary_box.add_child(UITheme.label("Settlement at the quay", "InkLabel"))
	for line in _summary_lines:
		_summary_box.add_child(UITheme.wrap_label(str(line), "InkLabel", WIDTH - 40.0))


# --- actions (the same ones the keys use)

func _on_sell(i: int) -> void:
	if _game_ref != null:
		_game_ref._auction_sell_current(i)


func _on_keep() -> void:
	if _game_ref != null:
		_game_ref._auction_keep_current()


func _on_accept() -> void:
	if _game_ref != null:
		_game_ref._auction_accept_all()


func handle_key(code: int, game) -> bool:
	## While the auction is open every key press is used. Returns true.
	_game_ref = game
	if game == null or not bool(game.auction_active):
		return true
	if code >= KEY_1 and code <= KEY_4:
		var i: int = code - KEY_1
		if i < (game.auction_offers as Array).size():
			game._auction_sell_current(i)
	elif code == KEY_K:
		game._auction_keep_current()
	elif code == KEY_A:
		game._auction_accept_all()
	return true


func handle_summary_key(code: int) -> bool:
	if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE or code == KEY_ESCAPE:
		close_summary()
	return true


# --- settlement lines

static func settlement_lines(game, mark: int) -> Array:
	## Settlement amounts for this quay visit, read from the lines game_shore.gd writes.
	var log: Array = game.log_entries
	# mark is a count of entries ever written: a long trip fills the log, and it drops its oldest lines.
	var from: int = clampi(log.size() - (int(game.log_total) - mark), 0, log.size())
	var wages: int = 0
	var fuel: int = 0
	var ice: int = 0
	var bait: int = 0
	var gear: int = 0
	var rx_wage := RegEx.create_from_string("Crew paid (\\d+) yen")
	var rx_fuel := RegEx.create_from_string("Fuel: took on \\d+ litres for (\\d+) yen")
	var rx_ice := RegEx.create_from_string("Ice: loaded \\d+ units for (\\d+) yen")
	var rx_bait := RegEx.create_from_string("Bait: \\d+ \\S+ for (\\d+) yen")
	var rx_gear := RegEx.create_from_string("Gear: \\d+ new gaffs? for (\\d+) yen")
	for i in range(from, log.size()):
		var t: String = str(log[i]["text"])
		var m = rx_wage.search(t)
		if m != null:
			wages += int(m.get_string(1))
		m = rx_fuel.search(t)
		if m != null:
			fuel += int(m.get_string(1))
		m = rx_ice.search(t)
		if m != null:
			ice += int(m.get_string(1))
		m = rx_bait.search(t)
		if m != null:
			bait += int(m.get_string(1))
		m = rx_gear.search(t)
		if m != null:
			gear += int(m.get_string(1))
	var out: Array = []
	out.append("Sales: %d fish for %s." % [int(game.auction_session_sold), UITheme.yen(float(game.auction_session_total))])
	out.append("Crew wages paid: %s." % UITheme.yen(float(wages)))
	out.append("Fuel taken on: %s." % UITheme.yen(float(fuel)))
	out.append("Ice loaded: %s." % UITheme.yen(float(ice)))
	out.append("Bait bought: %s." % UITheme.yen(float(bait)))
	out.append("New gaffs: %s." % UITheme.yen(float(gear)))
	out.append("Cash now: %s. Fish kept in the hold: %d." % [UITheme.yen(float(game.cash)), game.hold.size()])
	return out
