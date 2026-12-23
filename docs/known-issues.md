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
