extends "res://tests/test_base.gd"
## Unit tests for the Game chain (game_state, game_shore, game_engine, game_deck, game).
## The Ship, World, Crew, Longline, Weather and Sailor classes belong to other workers and may not
## exist yet, so these tests drive game_deck.gd with the small stub objects below.

const GAME_DECK := "res://sim/game_deck.gd"
const GAME := "res://sim/game.gd"


class StubWaves extends RefCounted:
	var strength: float = 0.0


class StubShip extends RefCounted:
	var hatch_states: Dictionary = {"engine": false, "hold_1": false, "hold_2": false}
	var hold_flood: float = 0.0
	var engine_flood: float = 0.0
	var flood: float = 0.0
	var list_trim: float = 0.0
	var pump_flow: float = 0.0
	var slope: Vector2 = Vector2.ZERO
	var last_flood_report = null
	var open_edges: Array = []
	var wet: float = 0.0
	var bucket_count: int = 0
	var length: float = 400.0

	func hatch_is_open(key: String) -> bool:
		return bool(hatch_states.get(key, false))

	func wash_push(_p) -> Vector2:
		return Vector2.ZERO

	func on_deck(_p) -> bool:
		return true

	func collide(pos, vel, _radius, _level) -> Array:
		return [pos, vel]


class StubWorld extends RefCounted:
	var ship_pos: Vector2 = Vector2(100.0, 0.0)
	var believed_pos: Vector2 = Vector2(100.0, 0.0)
	var berth: Vector2 = Vector2.ZERO
	var scale: float = 3.0
	var max_speed: float = 40.0
	var speed: float = 0.0
	var throttle: float = 0.0
	var heading: float = 0.0
	var believed_heading: float = 0.0
	var destination = null
	var dock_state = null
	var dock_result: String = ""
	var rescue_to = null
	var zone: int = 0
	var time: float = 0.0
	var brake: bool = false
	var manual_helm: bool = false
	var requested_prop_direction: int = 1
	var route_waypoints: Array = []
	var route_origin = null
	var route_arrival_hold: bool = false
	var ocean_quick_target = null
	var waves = StubWaves.new()

	func hour() -> float:
		return 6.5

	func dist() -> float:
		return ship_pos.distance_to(berth)

	func cancel_dock() -> void:
		dock_state = null

	func reset_position_fix(_text) -> void:
		pass

	func speed_through_water() -> float:
		return speed

	func deck_of(p) -> Vector2:
		return Vector2(p)

	func deck_slope() -> Vector2:
		return Vector2.ZERO

	func fishing_ground() -> Vector2:
		return Vector2(300.0, 0.0)


class StubWeather extends RefCounted:
	var rain: float = 0.0
	var wind: float = 0.0

	func air_temp() -> float:
		return 22.0

	func update(_dt) -> void:
		pass


class StubCrew extends RefCounted:
	var said: Array = []
	var status: Dictionary = {}
	var alarm_target = null

	func say(text) -> void:
		said.append(str(text))

	func _mark(_name, _value) -> void:
		pass

	func update_sightings(_dt) -> void:
		pass


class StubLine extends RefCounted:
	var phase: int = Data.IDLE
	var pts: Array = []
	var fight = null
	var gaff = null
	var auto: bool = false
	var stage: String = "off"
	var dock_started: bool = false


class StubFish extends RefCounted:
	var name: String = "Bigeye"
	var bled: bool = true
	var gutted: bool = true
	var value: float = 10000.0
	var quality: float = 0.95
	var alive: bool = false
	var core: float = 5.0
	var deck_exposure: float = 0.0
	var grade_name: String = "Sashimi"

	func grade() -> String:
		return grade_name

	func sale_value() -> float:
		return value


class StubSailor extends RefCounted:
	var name: String = "Sailor"
	var role: int = Data.DECKHAND
	var mode: int = Data.ABOARD
	var level: int = Data.MAIN
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var ladder = null
	var deck_action = null
	var has_target: bool = false
	var path: Array = []
	var path_goal = null
	var level_goal = null
	var ordering: bool = false
	var order_hold: float = 0.0
	var think_t: float = 0.0
	var task: String = "idle"
	var duty: String = ""
	var working: bool = false
	var at_post: bool = false
	var at_engine: bool = false
	var sleeping_in_bunk: bool = false
	var keep_ashore: bool = false
	var selected: bool = false
	var owed: float = 0.0
	var wage: float = 2500.0
	var morale: float = 0.5
	var skill: float = 0.5
	var health: float = 1.0
	var fatigue: float = 0.0
	var dead_t: float = 0.0
	var hit_cd: float = 0.0
	var grip_mult: float = 1.0
	var lifeline = null
	var rescue_target = null
	var alert_target = null
	var auto_close_hatch = null
	var body_r: float = 6.0
	var radius: float = 6.0

	func _release() -> void:
		pass

	func _enter(_task) -> void:
		pass

	func add_morale(delta: float) -> void:
		morale += delta

	func order_to(_goal, _level) -> void:
		pass


func _make():
	## A Game (game_deck.gd) with stub objects: docked at the quay, a captain, a veteran and two deckhands.
	var g = load(GAME_DECK).new()
	g.ship = StubShip.new()
	g.world = StubWorld.new()
	g.world.zone = 0
	g.crew = StubCrew.new()
	g.line = StubLine.new()
	g.weather = StubWeather.new()
	var captain = StubSailor.new()
	captain.name = "Captain Ishida"
	captain.role = Data.CAPTAIN
	var veteran = StubSailor.new()
	veteran.name = "Takeda"
	veteran.role = Data.VETERAN
	var hand = StubSailor.new()
	hand.name = "Yamamoto"
	var hand2 = StubSailor.new()
	hand2.name = "Sato"
	g.sailors = [captain, veteran, hand, hand2]
	return g


func test_game_loads() -> void:
	var scr = load(GAME)
	check(scr != null, "game.gd parses and loads")
	check(load(GAME_DECK) != null, "game_deck.gd parses and loads")


func test_game_init_and_update_smoke() -> void:
	## Builds the real Game with the other workers' classes and runs a few frames of update().
	var g = load(GAME).new()
	check(g.sailors.size() == 6, "six sailors at start")
	check(g.helm_operator == g.sailors[0], "the captain holds the helm at start")
	var keys: Dictionary = {}
	for i in range(30):
		g.update(0.1, keys)
	check(g.world.time >= 0.0 and not g.game_over, "30 frames of update run without game over")


func test_auction() -> void:
	var g = _make()
	var first = StubFish.new()
	var second = StubFish.new()
	g.hold = [first, second]
	check(g._open_auction(), "auction opens while docked")
	var offers: Array = g.auction_offers
	check(not offers.is_empty() and offers[0][0] == "Sashimi Chef",
			"Sashimi Chef is the highest offer: %s" % str(offers))
	var price: int = offers[0][1]
	var before_cash: int = g.cash
	var before_earned: int = g.earned
	g._auction_sell_current(0)
	check(g.cash == before_cash + price, "cash rises by the sale price")
	check(g.earned == before_earned + price, "earned rises by the sale price")
	check(g.auction_active and g.hold.size() == 1, "auction stays open for the second fish")
	var chef_again: bool = false
	for o in g.auction_offers:
		if o[0] == "Sashimi Chef":
			chef_again = true
	check(not chef_again, "the chef does not offer on the second fish")

	var g2 = _make()
	g2.hold = [StubFish.new(), StubFish.new(), StubFish.new()]
	var wholesaler: bool = false
	for o2 in g2._auction_build_offers(g2.hold[0]):
		if o2[0] == "Wholesaler":
			wholesaler = true
	check(wholesaler, "three of a kind bring a Wholesaler offer")


func test_settle_buys_and_pays() -> void:
	var g = _make()
	g.cash = 100000
	g.ice = 0.0
	g.fuel = 0.0
	g.gaffs = 0
	g.bait = {"squid": 0.0, "saury": 0.0, "mackerel": 0.0}
	g.bait_sel = "saury"
	g.sailors[2].owed = 1000.0
	g.settle(false)
	near(g.ice, Data.ICE_CAP, 1e-6, "ice filled to target")
	near(g.fuel, Data.FUEL_CAP, 1e-6, "fuel filled to target")
	check(g.gaffs == Data.GAFFS, "gaffs restored to target")
	near(g.bait_total(), Data.BAIT_FILL, 1e-6, "bait topped up to target")
	near(g.sailors[2].owed, 0.0, 1e-6, "owed wages paid")
	# ice + fuel + gaffs + bait + wages, from the constants (was ice 100 x 30, fuel 700 x 18, bait 40: 18900)
	var cost: int = int(Data.ICE_CAP) * Data.ICE_PRICE + int(Data.FUEL_CAP) * Data.FUEL_PRICE + Data.GAFFS * Data.GAFF_PRICE \
			+ int(Data.BAIT_FILL) * Data.BAITS["saury"] + 1000
	check(g.cash == 100000 - cost, "cash fell by the exact cost %d, got %d" % [cost, g.cash])


func test_ice() -> void:
	var g = _make()
	g.ice = 50.0
	g._ice(10.0)
	check(g.ice < 50.0, "ice melts")
	g.ice = 0.05
	g.hold_temp = 0.5
	g._ice(10.0)
	check(g.ice == 0.0, "ice runs out")
	check(g.ice_warn == 2, "ice_warn moves to 2 when the ice runs out")
	var warm_before: float = g.hold_temp
	g._ice(60.0)
	check(g.hold_temp > warm_before, "hold temperature rises once there is no ice")


func test_take_bait() -> void:
	var g = _make()
	g.bait = {"squid": 5.0, "saury": 0.0, "mackerel": 0.0}
	g.bait_sel = "saury"
	var got = g.take_bait()
	check(got[0] == "squid", "falls back to the fullest box")
	near(g.bait["squid"], 4.0, 1e-6, "one unit taken from the fullest box")
	g.bait = {"squid": 0.0, "saury": 0.0, "mackerel": 0.0}
	var empty = g.take_bait()
	check(empty[0] == null and empty[1] == 0.0, "empty boxes give a bare hook [null, 0.0]")


func test_engine_trip_and_restore() -> void:
	var g = _make()
	g.cooling_intake = 5.0
	g.update_engine_room(0.1, null)
	check(not g.engine_ok, "cooling-water failure trips the engine")
	near(g.engine_power, 0.0, 1e-9, "a tripped engine gives no power")
	var eng = g.sailors[2]
	eng.at_engine = true
	g.engine_oil = 60.0
	g.cooling_intake = 60.0
	g.shaft_seal = 60.0
	g.ship.engine_flood = 0.0
	g.update_engine_room(0.1, eng)
	check(g.engine_ok, "an engineer at the station restores the engine")
	check(g.engine_power > 0.0, "the restored engine has power")


func test_fuel_and_tow() -> void:
	var g = _make()
	g.world.zone = 2
	g._engine_on = true
	g.fuel = 500.0
	g.world.speed = 0.0
	g._logistics(10.0)
	var stopped_burn: float = 500.0 - g.fuel
	g.fuel = 500.0
	g.world.speed = g.world.max_speed
	g._logistics(10.0)
	var full_burn: float = 500.0 - g.fuel
	check(full_burn > stopped_burn, "fuel falls faster at full speed (%f vs %f)" % [full_burn, stopped_burn])

	g._engine_on = false
	g.fuel = 0.0
	g.world.speed = 0.0
	g.world.ship_pos = Vector2(100.0, 0.0)
	g.world.berth = Vector2.ZERO
	g._logistics(1.0)
	check(g.tow_request_active, "a tow is requested at zero fuel")
	var before_cash: int = g.cash
	check(g.tow_in(), "tow_in starts the tow")
	check(g.cash == before_cash - Data.TOW_FEE, "tow_in charges TOW_FEE")
	for i in range(40):
		g._update_tow_transit(1.0)
	check(not g.tow_transit_active, "the tow finishes")
	check(g.world.ship_pos.distance_to(g.world.berth) < 0.001, "_update_tow_transit brings ship_pos to the berth")


func test_helm_refuses_deckhand_accepts_veteran() -> void:
	var g = _make()
	var hand = g.sailors[2]
	var veteran = g.sailors[1]
	check(not g._set_helm_operator(hand), "a deckhand is refused at the helm")
	check(g.helm_operator == null, "the helm stays unmanned")
	check(g._set_helm_operator(veteran), "the veteran is accepted at the helm")
	check(g.helm_operator == veteran, "the veteran holds the helm")


func test_hatch_open_and_close() -> void:
	var g = _make()
	var hand = g.sailors[2]
	var index: int = g.pick_hatch()
	check(index == 0, "pick_hatch chooses the first hatch when both are closed")
	var key: String = "hold_%d" % (index + 1)
	check(g._start_hatch_action(hand, key, false), "opening the hatch starts")
	check(hand.deck_action != null, "the deck action is set while the hatch is worked")
	g._finish_deck_action(hand)
	check(g.ship.hatch_is_open(key), "the hatch opens")
	check(hand.deck_action == null, "the deck action clears when it finishes")
	check(g._start_hatch_action(hand, key, false), "dogging the hatch starts")
	g._finish_deck_action(hand)
	check(not g.ship.hatch_is_open(key), "the hatch is dogged shut")
