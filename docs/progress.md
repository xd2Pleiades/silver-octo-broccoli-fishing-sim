# Progress

Update at the end of every session. Newest entry first.

## Now
- Goal: remake the game in 3D in Godot 4.7, core loop first.
- State: the core loop is playable in `godot/`: a three-day trip to grounds 180 nm out, several sets, the
  passage home, auction, sail again. RTS camera, cutaway of the decks and rooms, resizable window.
- Next: agree what comes after the core loop, then brief it.
- Not started: sound, saves, fleet radio, fleet rescues, high-seas chart.

## Log

### 2026-12-29
- RTS camera, ship button and full key list; land sinks below the horizon; window opens maximised and resizes.
- Decks, furnished rooms and a cutaway view. The user accepted the furnishing as it is.
- Grounds moved to 180 nm. The first version lost 4 of 6 men on every unseen seed. Causes found by tracing
  each death and each flooded second: fish strikes that killed, men sliding off the open stern, hauling with
  the stern to the sea, a bucket line at the stern in a storm, and a hold hatch left open for good.
- Trips now pay one trip's wages for one trip; before they paid one and a half.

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
