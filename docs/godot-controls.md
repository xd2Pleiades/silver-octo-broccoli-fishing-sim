# Controls in the Godot game

The full list of keys and mouse actions for the 3D game in `godot/`. The short list on screen and the
F1 sheet's Controls tab come from one table, `GameUI.CONTROL_ROWS` in `godot/ui/game_ui.gd`. When a key
changes, change it there, then update this file.

## On screen

- **Start hint** (top centre, first minute or until the first order): three lines. Line 1 how to move,
  line 2 how to see the decks, line 3 L and F5. It ends after the first order or after 60 seconds.
- **Key strip** (under the deck plate, left): ten keys. It goes with the hint. F5 brings it back.
- **Deck plate** (under the left readouts): Bridge, Main deck, Below deck, Cutaway, Ship. The current deck
  is pressed in look. Clicking a button does the same as its key.
- **Duty keys** (above the crew bar, right): shown for 8 seconds after you pick a man.

## Moving the view

| Keys | Action |
|---|---|
| WASD or the screen edge | Move the view |
| Wheel | Zoom |
| Middle or right drag | Turn the view |
| F | Back to the ship |
| Double click a man | Follow him |

## Decks

| Keys | Action |
|---|---|
| Q / E | Deck up / down |
| G | Cutaway on or off |
| Shift+Q / Shift+E | The selected man climbs up / down |
| K | Change bait |
| M | Work the stern roller |
| F11 | Full screen on or off |
| Deck plate buttons | Bridge, Main deck, Below deck, Cutaway, Ship |

## Crew and orders

| Keys / mouse | Action |
|---|---|
| Left click a man | Select him |
| Right click the deck or a station | Send the selected man there |
| Tab | Next man |
| 1 to 7 | Duty for the selected man: 1 setting, 2 hauling, 3 cleaning fish, 4 rest, 5 dressing fish, 6 engine watch, 7 helm watch |

## Fishing and ship

| Keys | Action |
|---|---|
| L | Automatic fishing trip, on or off |
| P | One manual set |
| J | Haul now |
| Shift+A | Anchor |
| Shift+D | Go alongside |
| Arrow keys | Steer, when the helm is manned |
| T | Time speed |
| C | Chart (see below) |

## Fights

| Keys | Action |
|---|---|
| X | Tighten the line |
| Z | Ease the line |
| Space | Brake |

Keep the needle in the green.

## Chart (C)

| Keys / mouse | Action |
|---|---|
| Left click | Add a waypoint |
| Right click a waypoint | Remove it |
| Enter | Set the course and close |
| C or Esc | Close without setting |

## Auction and settlement (at the quay)

| Keys | Action |
|---|---|
| 1 to 4 | Sell one fish to that buyer |
| K | Keep the current fish |
| A | Accept all the rest |
| Enter, Space or Esc | Close the settlement |

While the auction is open, other keys are ignored.

## Panels

| Keys | Action |
|---|---|
| F1 | Vessel sheet: Ship and catch, Crew, Controls. Tab and the left and right arrows switch tabs |
| Esc | Close the open panel |
| F5 | Show or hide the key strip |

## Not in the list

- Keys from the Python game that the Godot game does not have yet are not listed here.
- Time speed: the key T cycles the speed. The on-screen readout handles x12; the cycle itself is set by
  `godot/sim/orders.gd`.
