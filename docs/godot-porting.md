# Porting rules for the Godot game

Every worker reads this first. The Godot project is in `godot/`, Godot 4.7, GDScript only.

## Layers
- `godot/sim/`: the simulation. `extends RefCounted`, no nodes, no drawing, no input events. It
  must run headless.
- `godot/view/`: 3D nodes that read the simulation and never change it.
- `godot/ui/`: HUD and panels. They read the simulation and call its public methods.

## The Python names are the interface
Several workers port parts of `game.py` at once and never see each other's code. The parts fit
together only because class, method and attribute names stay exactly as in Python, including a
leading underscore. Do not rename, and do not invent an alternative. The exceptions are:

| Python | GDScript |
|---|---|
| `V(x, y)` | `Vector2(x, y)`; it is a value type, so copies need no `V(...)` |
| rect tuple `(x, y, w, h)` | `Rect2` |
| `v.rotate_rad(a)` | `v.rotated(a)` |
| `Level.BELOW / MAIN / WHEELHOUSE` | `Data.BELOW / Data.MAIN / Data.WHEELHOUSE` (-1, 0, 1) |
| `Sailor.ABOARD`, `Sailor.CAPTAIN`, `Longline.HAULING`, ... | `Data.ABOARD`, `Data.CAPTAIN`, `Data.HAULING`, ... |
| module constants such as `ICE_CAP`, `LAYOUT` | `Data.ICE_CAP`, `Data.LAYOUT` |
| `clamp, lerp, smoothstep, in_poly, rect_has, closest_on_seg, shortest_angle, grade_of` | `clampf`, `lerpf`, `Data.smooth`, `Data.in_poly`, `Data.rect_has`, `Data.closest_on_seg`, `Data.shortest_angle`, `Data.grade_of` |
| `random.uniform / random / gauss / choice / choices` | `randf_range` / `randf` / `randfn` / `.pick_random()` / `Data.choices` |
| `@property` | a method with the same name: `speed_through_water()`, `roller_state()` |
| `Weather.set(kind)` | `Weather.set_kind(kind)` (`set` is taken by Godot) |
| `keys[pygame.K_SPACE]` | `keys.get("space", false)`; names: space left right up down q e x z comma period |
| small dataclasses and dicts | `Dictionary` with the same keys, unless a class is listed below |
| set | `Array`, or `Dictionary` used as a set where the size matters |
| `None` | `null` |

## Files and classes
`class_name` in brackets. `g` is the Game object, passed to constructors as in Python and left untyped.
- `data.gd` [Data]: constants and helpers. Read it; do not edit it.
- `nav_map.gd` [NavMap], `ship.gd` [Ship], `flooding.gd` [FloodingModel], `hull_waves.gd` [HullWaveInteraction]
- `wave_field.gd` [WaveField], `weather.gd` [Weather], `hotspot.gd` [Hotspot], `world.gd` [World]
- `catch.gd` [Catch], `fish_table.gd` [FishTable] (Python `Table`), `fish_item.gd` [FishItem],
  `patch.gd` [Patch], `fight.gd` [Fight], `gear.gd` [Gear], `longline.gd` [Longline]
- `sailor.gd` [Sailor], `crew.gd` [Crew]
- `game_state.gd`, `game_shore.gd`, `game_engine.gd`, `game_deck.gd`, `game.gd` [Game]: one object
  split over an inheritance chain, in that order. A method defined in a later file, or in another
  worker's file, is called as `me.method()`, where `me` is an untyped variable set to `self`.

To use a class another worker owns, call `load("res://sim/fish_item.gd").new(...)` at run time and
keep the variable untyped. That way your file compiles before theirs exists.

## Left out of the core loop
Do not port, and delete calls to: fleet traffic, ship and shore radio, broadcasts, crew
conversations, notebook and gut book, crew reports, chart reports, career saves, high-seas phase,
Coast Guard escort, the rescue launch (boat), seabird flocks, the bucket line's radio talk, hose
wash, diagnostics, and every `draw` method. `radio_operator` stays `null`. Man-overboard uses the
lifeline and the ship turning back, never the launch. Messages go through `g.crew.say(text)` and
`g.record_log_entry(text)`.

## GDScript traps
- `%` on negative floats keeps the sign: use `fposmod(x, TAU)`.
- `5 / 2` is 2 with integers. Constants copied from Python may be integers: use `float(x)` or `2.0`.
- Constant arrays and dictionaries in `Data` are read-only: `.duplicate(true)` before changing them.
- Lambdas capture local variables by value.
- `dict.x` fails if the key is missing: use `dict.get("x", default)`.
- Do not remove items from an array while looping over it; loop over `.duplicate()` or filter.
- Type everything you own, but leave `g`, `me` and other workers' objects untyped.
- `var x := untyped_value` is a parse error. Write `var x = ...` or `var x: float = ...`.

## 3D frame
1 unit = `Data.U` (0.02 m). Simulation (x, y) becomes 3D (x, z), and y is up. `Data.v3(p, height)`
converts. The ship node sits at `Data.v3(ship_pos)` with `rotation.y = -heading`. Bow is +x and
starboard is +z. Deck planks are at local y = 0, the waterline at `Data.WATERLINE_Y`, and floors at
`Data.LEVEL_Y[level]`. A sailor is 1.75 m tall. Wave heights from `WaveField` are in units too.

## Checks
- `godot/test.sh ship` runs the tests in `godot/tests/test_*.gd` whose file name contains `ship`.
  It must end with `RESULT: PASS`.
- `godot/shot.sh res://view/demo_x.tscn /path/out.png` renders a demo scene. The scene's script
  saves the image to `OS.get_cmdline_user_args()[0]` and quits. Look at the image with Read.
- `godot/tests/golden.json` holds reference values from the Python game, made by
  `tools/make_godot_golden.py`. If a value does not match, the port is wrong. Never edit the
  golden file or loosen a tolerance given in a brief.
- Tests extend `res://tests/test_base.gd` and use `check`, `near` and `golden()`. JSON numbers are
  floats and JSON keys are strings.

## Playable layer: who offers what

`main.gd` (Node3D, scene `res://main.tscn`) owns `game` (Game), `orders` (Orders), `rig` (CameraRig), the
views and `ui` (GameUI). Input goes: open panel in `ui` first, then `main` (camera, clicks), then `orders.key`.

**`sim/orders.gd` [Orders], headless.** `Orders.new(game)`
- `selected` : sailor or null (same object as `game.selected()`); `select(s)`, `select_next()`
- `deck_menu(pos: Vector2, level: int, target_sailor = null) -> Dictionary` `{title: String, options: Array}`;
  each option is `{label: String, enabled: bool, reason: String, call: Callable}`
- `move_order(pos: Vector2, level: int) -> bool` sends the selected sailor there
- `sea_order(world_pos: Vector2) -> bool` steers for a point on the water
- `set_route(points: Array)`, `clear_route()`
- `key(name: String) -> bool` runs a command by the key name in docs/CONTROLS.md ("l", "p", "7"...);
  false when it is not a command
- `timescale` : 1, 3, 6 or 12, changed by key "t"; 12 only on passage, and events drop it to 1
- `update(dt)` once per simulation step: crew lookouts spotting fish

**`view/camera_rig.gd` [CameraRig, Node3D].** `camera: Camera3D`, `view_level: int` (-1, 0, 1),
`follow(ship_xform: Transform3D, delta)`, `handle_input(event) -> bool`, `focus_ship()`,
`follow_node(node)`, `edge_scroll: bool`. The pan offset is kept in the ship's frame, so the view sails with her.

**Levels and cutaway.** `main.set_view_level(level)`, `main.toggle_cutaway()`, `main.focus_ship()` are what the
keys and HUD buttons call. They set `ShipModel.set_cutaway(on)`, `SeaView.set_cutaway(on)` and
`CrewView.show_all_levels`. `view/ship_interior.gd` holds the furniture; it is drawn only below deck or in cutaway.

**`view/crew_view.gd` [CrewView], `view/line_view.gd` [LineView], `view/deck_view.gd` [DeckView].** Node3D with
`setup(game)` and `sync(delta, ship_xform: Transform3D, sea: SeaView)`

**`ui/game_ui.gd` [GameUI, CanvasLayer].** `setup(main)`, `sync(delta)`,
`handle_input(event) -> bool` (true when a panel used it), `show_menu(screen_pos: Vector2, menu: Dictionary)`,
`panel_open() -> bool`. It reads `main.game`, `main.orders`, `main.rig` and never changes the simulation except
through `orders`, a menu option's `call`, or the auction methods of Game.
