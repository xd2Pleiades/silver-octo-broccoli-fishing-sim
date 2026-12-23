# Progress

Update at the end of every session. Newest entry first.

## Now
- Goal: remake the game in 3D in Godot 4.7, core loop first.
- State: the core loop runs in `godot/`: sail, set, soak, haul, return, auction, sail again.
- In progress: HUD covers too much of the ship (target under 30%); mainline crossing the deck,
  spray, deck wash and loose fish need better pictures.
- Next: finish those, run the whole Godot suite, then agree what comes after the core loop.
- Not started: sound, saves, fleet radio, fleet rescues, high-seas chart.

## Log

### 2026-12-23
- Ported the rules to `godot/sim/`, checked against values from the Python game.
- Built the 3D ship, crew, harbour, sea, weather and interface, and joined them in `main.tscn`.
- Played the real scene by key presses: a full automatic trip reached the auction and sold 4 fish.
- Soak runs of 2,500 game seconds: seeds 12 and 13 finished 4 trips each. Seed 11's first haul was
  slow, not stuck; that run ended at the start of the return with 3 men left.

### 2026-12-22
- Read the ship layout, sailing, longline, crew, weather, engine, auction and supply code in `game.py`.
- Ran the Python game headless and captured two screenshots.
- Downloaded Godot 4.7.2 in the cloud session and ran `--version`. Rendering is not tested.
- Ran the full Python suite: 787 tests, 5 failures (see `known-issues.md`).
- Set up the orchestrator-and-workers system.
