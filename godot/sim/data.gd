class_name Data
## Constants and maths helpers shared by the whole simulation. Values come from game.py; do not retune here.

const BELOW := -1
const MAIN := 0
const WHEELHOUSE := 1

# Sailor modes and roles, and longline phases. Kept here so files compile independently.
enum {ABOARD, SWIMMING, CLIMBING, DEAD, SHORE, RESCUE_BOAT}
enum {DECKHAND, VETERAN, CAPTAIN}
enum {IDLE, SETTING, SOAKING, HAULING}
const ROLE_NAMES := ["deckhand", "veteran", "captain"]

# Heights in metres in the ship's local 3D frame (view only). Deck planks are y = 0.
const LEVEL_Y := {-1: -2.4, 0: 0.0, 1: 2.4}
const WATERLINE_Y := -1.5
const RAIL_H := 0.9

const U := 0.02                       # metres per simulation unit (view only)
const WORLD_SCALE := 3.0
const HARBOUR := Vector2.ZERO
const GRADES = [[0.88, "Sashimi", 1.5], [0.72, "A", 1.15], [0.5, "B", 0.8], [0.3, "C", 0.5], [0.0, "Scrap", 0.2]]
const AIR_TEMP = 22.0
const ICE_CAP = 300.0                 # was 100: a 3-day trip with 4-5 sets needs more than the old 100
const ICE_PRICE = 20                  # was 30
const SPECIES = {
	"albacore": 0.35,
	"yellowfin": 0.55,
	"bigeye": 0.7,
	"swordfish": 0.9,
	"blue shark": 0.6,
}
const DAY_LEN = 600.0
# The grounds lie far offshore (was 35 nm at design (3900, 5200), about 6500 units). Same bearing, 180 nm.
const NM_DESIGN := 185.2                   # design units per nautical mile (navigation.py)
const GROUND_NM := 180.0                   # the grounds, nautical miles from the harbour (was 35)
const GROUND_BEARING := Vector2(0.6, 0.8)  # unit vector from the harbour: the old grounds' bearing
const FISH_GROUND := GROUND_BEARING * GROUND_NM * NM_DESIGN   # design units; World.fishing_ground() scales it
const GROUND_RADIUS := 6000.0              # design units: inside this of the grounds she is on them and may set
const NEAR_HARBOUR := 5200.0               # design units: inside this she is leaving or entering harbour (was 5200 in longline)
const SCHOOL_RING := [1400.0, 4300.0]     # design units round the grounds where schools spawn (was 4000-9000 round the harbour)
const TRIP_DAYS := 3                       # days out for one captain's trip (key L)
const HAUL_GRACE_S := 150.0             # a haul this far past the time to turn home is cut away (6 game hours)
const HATCH_LOOSE_S := 10.0                # a hatch left open by the crew is dogged after this long
const STORM_SEA := 0.6                     # wave strength from which the storm rule holds: no bucket line, no new set
const STORM_OVER := 0.5                    # and below which work starts again
const PASSAGE_S_PER_UNIT := 0.0075         # game seconds per design unit steamed (about 9 game hours for 180 nm)
const TIMESCALES := [1, 3, 6, 12]          # key T cycles these; 12 only on passage
const START_HOUR = 6.5
const DEPTH_M = 0.4
const SLACK_MIN = 1.05
const SLACK_MAX = 1.5
const ECO = {
	"albacore": [120, 90, 16, 5, 1.5, 1.0],
	"yellowfin": [90, 80, 21, 5, 1.1, 0.9],
	"bigeye": [260, 110, 10, 5, 0.9, 1.3],
	"swordfish": [300, 130, 9, 6, 0.5, 3.0],
	"blue shark": [70, 110, 17, 7, 1.0, 1.8],
}
const HABITAT = {
	"albacore": [40, 200],
	"yellowfin": [40, 200],
	"bigeye": [150, 450],
	"swordfish": [150, 450],
	"blue shark": [0, 1],
}
const BAITS = {
	"squid": 60,
	"saury": 35,
	"mackerel": 25,
}
const BAIT_AFF = {
	"albacore": {
		"saury": 1.0,
		"mackerel": 0.8,
		"squid": 0.6,
	},
	"yellowfin": {
		"saury": 1.0,
		"squid": 0.8,
		"mackerel": 0.7,
	},
	"bigeye": {
		"squid": 1.1,
		"saury": 0.7,
		"mackerel": 0.6,
	},
	"swordfish": {
		"squid": 1.4,
		"mackerel": 0.6,
		"saury": 0.4,
	},
	"blue shark": {
		"mackerel": 1.2,
		"saury": 1.0,
		"squid": 0.8,
	},
}
const BAIT_CAP = 150.0                # was 60: one set uses up to 24 hooks, one bait each
const BAIT_FILL = 150.0               # was 40 (the bait topped up at the quay)
const FUEL_CAP = 4000.0               # was 700: the passage is 800 L each way at 0.024 L per design unit
const FUEL_PRICE = 6                  # was 18: fuel is the big cost of a 3-day trip (about 2000 L)
const TOW_TRIGGER_FUEL_FRACTION = 0.05
const TOW_TRIGGER_DRIFT_HOURS = 6.0
const TOW_TRIGGER_DRIFT_SECONDS = 150.0
const TOW_ADRIFT_SPEED = 8.0
const GAFFS = 8                        # was 3: scaled for a 3-day trip like the ice, bait and fuel
const GAFF_PRICE = 300
const TOW_FEE = 6000
const FISH_SIZE = {
	"albacore": 0.84,
	"yellowfin": 1.0,
	"bigeye": 1.15,
	"swordfish": 1.36,
	"blue shark": 1.3,
}
const LAYOUT = {
	"wheelhouse": [0.1, -0.15, 0.14, 0.3],
	"wheelhouse_stations": {
		"helm": [0.22, 0.0],
		"throttle": [0.178, 0.075],
		"compass": [0.178, -0.075],
		"radio": [0.136, -0.075],
	},
	"hauler": [-0.34, 0.37, 0.04, 0.12],
	"lifeboat": [0.0, -0.47, 0.12, 0.12],
	"bait_boxes": [[-0.46, -0.4, 0.06, 0.2], [-0.46, 0.2, 0.06, 0.2]],
	"hatches": [[-0.13, -0.14, 0.075, 0.28], [-0.065, -0.14, 0.075, 0.28]],
	"table": [-0.15, -0.35, 0.06, 0.1],
	"hose_station": [-0.105, -0.205],
	"engine_hatch": [-0.285, -0.12, 0.07, 0.24],
	"post": [0.3, 0.0],
	"openings": [[0.0, 0.3, 0.14, 0.5]],
	"companionway": [0.022, -0.085, 0.05, 0.17],
	"below": {
		"aft_stores": [-0.47, -0.42, 0.085, 0.84],
		"engine_room": [-0.385, -0.45, 0.19, 0.9],
		"ice_hold": [-0.195, -0.45, 0.215, 0.9],
		"casing": [-0.355, -0.31, 0.12, 0.21],
		"crew_quarters": [0.02, -0.45, 0.315, 0.9],
		"forepeak": [0.335, -0.2, 0.135, 0.4],
		"bunks": [[0.08, -0.26, 0.07, 0.14], [0.08, 0.12, 0.07, 0.14], [0.16, -0.26, 0.07, 0.14], [0.16, 0.12, 0.07, 0.14], [0.24, -0.26, 0.07, 0.14], [0.24, 0.12, 0.07, 0.14]],
		"bunk_stands": [[0.115, -0.05], [0.115, 0.05], [0.195, -0.05], [0.195, 0.05], [0.275, -0.05], [0.275, 0.05]],
		"generator": [-0.355, 0.17, 0.05, 0.14],
		"switchboard": [-0.24, 0.12, 0.045, 0.22],
		"bulkheads": [[-0.385, 0.0, 96.0], [-0.195, null, 0.0], [0.02, null, 0.0], [0.335, 0.0, 96.0]],
		"ice_bins": [[-0.185, -0.42, 0.19, 0.23], [-0.185, 0.19, 0.19, 0.23]],
		"stores_racks": [[-0.455, -0.4, 0.055, 0.16], [-0.455, 0.24, 0.055, 0.16]],
	},
	"links": [["wheelhouse ladder", "wall", 0, [0.12, 0.205, 0, 0], 1, [0.12, 0.095, 0, 0]], ["engine ladder", "hatch", 0, [-0.25, 0.0, 0, 0], -1, [-0.25, 0.0, 0, 0]], ["hold ladder", "hatch", 0, [-0.0925, 0.06, 0, 0], -1, [-0.0925, 0.06, 0, 0]], ["crew companionway", "hatch", 0, [0.047, 0.0, 0, 0], -1, [0.047, 0.0, 0, 0]]],
	"marker_levels": {
		"engine": -1,
		"captain_post": 1,
	},
	"forepeak": {
		"bitts": [[0.41, -0.11], [0.41, 0.11]],
		"anchor": [0.445, 0.0],
	},
	"markers": {
		"stern_set": [-0.5, 0.0, 50, 0],
		"haul_station": [-0.32, 0.3, 0, 0],
		"captain_post": [0.22, 0.0, 0, 0],
		"bow_lookout": [0.4, 0.0, 0, 0],
		"rest_spot": [-0.05, -0.25, 0, 0],
		"table_stand": [-0.12, -0.155, 0, 0],
		"landing": [-0.32, 0.3, 35, -10],
		"engine": [-0.215, -0.17, 0, 0],
		"hatch_1": [-0.0925, -0.08, 0, 0],
		"hatch_2": [-0.0275, -0.08, 0, 0],
	},
}


static func smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func rect_has(r: Rect2, p: Vector2) -> bool:
	return r.position.x <= p.x and p.x <= r.end.x and r.position.y <= p.y and p.y <= r.end.y

static func shortest_angle(target: float, current: float) -> float:
	return fposmod(target - current + PI, TAU) - PI

static func closest_on_seg(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(p, a, b)

static func in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	# Even-odd rule by hand: Geometry2D.is_point_in_polygon answers "inside" for some points well outside
	# that are level with a corner (see docs/known-issues.md).
	var inside := false
	var j: int = poly.size() - 1
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside

static func grade_of(q: float) -> Array:
	## [name, multiplier]
	for g in GRADES:
		if q >= g[0]:
			return [g[1], g[2]]
	return [GRADES[-1][1], GRADES[-1][2]]

static func choices(items: Array, weights: Array):
	## random.choices(items, weights)[0]
	var tot := 0.0
	for w in weights:
		tot += w
	var r := randf() * tot
	for i in items.size():
		r -= weights[i]
		if r <= 0.0:
			return items[i]
	return items[-1]

## Simulation plane (x, y down) to 3D (x, z), in metres.
static func v3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x * U, h, p.y * U)
