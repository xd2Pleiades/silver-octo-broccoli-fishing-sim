# Decisions

One entry per decision: date, what, why. If one changes, add a new entry and mark the old one replaced.

## Decided
- 2026-12-22: Remake the game in 3D in Godot 4.7. Requested by the user.
- 2026-12-22: The main session orchestrates and Haiku subagents do the bulk work. Requested by the user.

- 2026-12-23: The Godot game lives in `godot/`, beside the Python game, which stays as the
  reference. The core loop comes first: ship, crew, sea, longline, harbour and auction. Fleet
  radio, fleet rescues, the high-seas chart and career saves come later. Confirmed by the user.
- 2026-12-23: Simulation and picture are separate: `sim/` has no nodes and runs headless, `view/`
  and `ui/` only read it. Class and method names match `game.py`, so the two can be compared.
- 2026-12-23: Python results are stored in `godot/tests/golden.json` and the port must match them.
  `tools/make_godot_golden.py` regenerates the file.
- 2026-12-23: The `gl_compatibility` renderer, because it runs on old machines and can be checked
  in the cloud session. Forward+ would look better but cannot be rendered here.
- 2026-12-23: 1 game unit = 0.02 m, which makes the ship 33 m by 8.4 m.
- 2026-12-23: Autodock differs from Python on purpose. The original always fouls the coast from
  open sea and stops about 1,100 units off. In the remake she turns in open water, then is warped in.
- 2026-12-23: A tow simply arrives after a wait and takes the ship home. No escort vessel.

- 2026-12-29: The fishing grounds are 180 nm out and key L starts a three-day trip. Requested by the user
  ("fishing trips like this takes days on the open ocean"). Replaces the idea of raising `WORLD_SCALE`.
  Tank, ice and bait are larger than in Python to match. Speed x12 exists for the passage only.
- 2026-12-29: Long trips need rules the Python game does not have, because its rules were made for one
  short set: a fish strike wounds but cannot kill, the badly hurt are relieved and heal in their bunks,
  a crewman keeps their footing at the open stern unless a sea sweeps them off, and the ship does not
  leave a living swimmer. The sea can still kill.
- 2026-12-29: More long-trip rules, each from a traced loss (`sim/data.gd` has the limits). The captain sets
  the line running with the sea and hauls head to it; in a storm no set begins and nobody bails at the stern;
  a hatch the crew left open is dogged after 10 s; a haul six game hours past the time to go home is cut away.
- 2026-12-29: `wage` is yen per trip (as Python's comment says), so it builds up over `TRIP_DAYS`. Fuel costs 6
  and ice 20 yen (Python 18 and 30) because a trip burns about 2,000 L. She carries 8 gaffs (Python 3).
- 2026-12-29: RTS camera (WASD, screen edge, zoom to the cursor), so ship commands on those keys moved
  to Shift. Cutaway view, deck buttons and room signs. All requested by the user. Keys: `godot-controls.md`.
- 2026-12-29: The game opens maximised in a resizable window, at least 960 x 600. Requested by the user.
- 2026-12-29: The furnishing of the rooms is good enough for now. Said by the user.
