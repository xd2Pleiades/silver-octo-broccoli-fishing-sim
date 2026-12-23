# Progress

Update at the end of every session. Newest entry first.

## Now
- Goal: remake the game in 3D in Godot 4.7, core loop first.
- State: the core loop is playable in `godot/`: sail, set, soak, haul, return, auction, sail
  again. All 16 Godot test files pass (about 80 seconds, four at a time).
- Next: agree what comes after the core loop, then brief it.
- Not started: sound, saves, fleet radio, fleet rescues, high-seas chart.

## Log

### 2026-12-23
- Ported the rules to `godot/sim/`, checked against values from the Python game.
- Built the 3D ship, crew, harbour, sea, weather and interface, and joined them in `main.tscn`.
- Played the real scene by key presses: a full automatic trip reached the auction and sold 4 fish.
- Soak runs of 2,500 game seconds: seeds 12 and 13 finished 4 trips each. Seed 11's first haul was
  slow, not stuck; that run ended on the way home with 3 men left.
- Cut the HUD from 48.7% to 29.3% of the screen. Fixed the mainline, lifeline, bunks, hooked and
  carried fish, deck water and storm light from close-up pictures.

### 2026-12-22
- Read the ship layout, sailing, longline, crew, weather, engine, auction and supply code in `game.py`.
- Ran the Python game headless and captured two screenshots.
- Downloaded Godot 4.7.2 in the cloud session and ran `--version`. Rendering is not tested.
- Ran the full Python suite: 787 tests, 5 failures (see `known-issues.md`).
- Set up the orchestrator-and-workers system.
