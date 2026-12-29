# Known issues and gotchas

## Test baseline (2026-12-22): 787 tests, 5 failures
- `test_v13_2_03_docs_layout`, `test_v13_2_13_release_hardening`,
  `test_v13_2_15_raft_beacon_merge`: require every `.md` file to be in `docs/`. They already
  failed on files in `fishing_sim/` and `cache/`. `CLAUDE.md` and `.claude/` also break this
  rule and have to live where they are.
- `test_v13v1_06_waypoint_plotting`, `test_v13v1_17_phase3_4`: look for exact source lines
  that have since changed in `game.py`.

## Gotchas
- `test_v13_1_32_cohesion` takes nearly 2 minutes alone. Most other modules take seconds.
- Pygame is not preinstalled in cloud sessions. Headless runs need `SDL_VIDEODRIVER=dummy`.
- Version numbers disagree: the README says 13.2.15 input with internal version 13.2.13, and
  the window title says 13.2.11.
- `cache/errors/` has three crash reports from older builds: a `NameError` in
  `draw_level_view` and two `UnboundLocalError`s in `_update_radio`. Not checked against current code.
- There is no `.gitignore`. 115 `.pyc` files and a 14 MB Pygame wheel are committed.

## Python game bugs found while porting
- Autodock from open sea never reaches the berth (see `decisions.md`). Not fixed in Python.
- A deckhand's sighting range is `2500 * skill` units, so a green hand sees less far than the ship
  is long. Only skilled men on deck find schools. Copied as it is.

## Godot gotchas
- Two workers' tests can both pass while the parts do not fit: the HUD was empty in the real game
  because `main.gd` never called `ui.sync()`. Only `demo_play` showed it.
- A test that needs nodes must wait for a live tree. `run_tests.gd` waits one frame first.
- Calls through untyped variables are not checked until they run. `spot.pos` without `()` passed
  every test and would have crashed at the first school found.
- The cloud session draws with the CPU at 1 to 4 frames a second. Run at most two renders at once,
  and do not judge the frame rate from it.
- `ObjectDB instances leaked at exit` in the tests comes from the `Game` and its parts holding each
  other. It is harmless for one game but `new_game()` leaves the old one in memory.
- `line.pts` changes direction: while setting, the newest point is last; while hauling, the head is
  first. While soaking the line is not attached to the ship.
- `SailorModel` has its origin at the feet. For a man lying down, shift by `LIE_MID_M`.
- `demo_main` shots that wait for an event can run into the night. Set the hour again before drawing.
- In the `line_haul` and `hooked` shots the rope doubles back past the float, because the shot moves
  only the head of the line. `test_main` checks the real line for this.
- The headless `_process` mean rose from about 2.5 to 5.5 ms with the interface and the new rope and
  spray. Real frame rate has not been measured on a machine with a graphics card.
- A crewman whose position leaves the deck falls in, with no message. At the open stern that happened in
  calm water when everyone rushed to a swimmer (Python has the same flaw). Trace deaths before blaming the sea:
  log position, task, tilt and `wash_push` at each fall.
- Judge a trip change on seeds the builder has not seen. The first long-trip version looked mixed on its own
  seeds and lost 4 of 6 crew on every one of 8 fresh ones.
- Layers under a closed deck still cost draw calls. Showing `below` in the normal view cost about 500.
- `shot.sh` fixes the screen at 1280 x 800. The game itself starts maximised.
- Clamping with `minf(0.90, health + x)` lowers anyone above 0.90. Guard a healing cap with an `if`.
- `Geometry2D.is_point_in_polygon` says "inside" for some points well outside that are level with a corner.
  Use `Data.in_poly`, which counts edges itself.
- A crewman keeps `auto_close_hatch` only while he stays on that errand. Called to other work, he left the
  hatch open; one open hold hatch lets in as much as the pump takes out. `_dog_loose_hatches` shuts it now.
- When she floods, log stage, heading against the waves, and every key of `ship.hatch_states` before touching
  the pump or the drains. The keys are `engine`, `hold_1` and `hold_2`; asking for `hold` just says closed.
- Do not measure a swimmer's height from sea level zero. Compare with `SeaView.height_at`.
- `log_entries` drops its oldest lines at `LOG_LIMIT`, so a saved size is no bookmark. Use `log_total`. A
  three-day trip fills the log, and the settlement then showed every cost as zero. Only `demo_play` showed it.
- Easing the camera's focus in world space leaves it 12 m behind a ship at x12. Carry it with her instead.
