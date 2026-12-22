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
