# Decisions

One entry per decision: date, what, why. If one changes, add a new entry and mark the old one replaced.

## Decided
- 2026-12-22: Remake the game in 3D in Godot 4.7. Requested by the user.
- 2026-12-22: The main session orchestrates and Haiku subagents do the bulk work. Requested by the user.

## Assumed until the user confirms
- The Godot game lives in `godot/`, and the Python game stays as the reference.
- The core loop comes first: ship, crew, sea, longline, harbour and auction. Fleet radio,
  rescues, the high-seas chart and full career saves come later.

## Proposed, not decided
- Scale: 1 game unit = 0.02 m, which makes the ship 33 m by 8.4 m.
- Map: raise `WORLD_SCALE` from 3 to about 8. At 3, the fishing grounds are only about 390 m
  from the harbour in 3D, so the town would be visible while fishing. This changes trip
  time and fuel use, so both need rebalancing.
