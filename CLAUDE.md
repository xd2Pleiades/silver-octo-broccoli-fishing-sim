# Japanese Deep Sea Fishing Simulator 1962

A crew-management fishing sim set on a longliner out of Hakodate, starting 1 April 1962.
The existing game is top-down 2D in Python/Pygame. The current goal is to remake it in 3D
in Godot 4.7, in `godot/`. The Python game is the reference for rules and numbers.

## Start and end of every session
- Start: read this file, `docs/progress.md`, `docs/decisions.md` and `docs/known-issues.md`.
- End: update `docs/progress.md`. Add new decisions to `docs/decisions.md` and new gotchas to
  `docs/known-issues.md`. Then run the `reflect` skill and propose skill edits, with the
  evidence from this session. Apply them only after the user approves.

## How work is done
- The main session is the orchestrator. It plans, writes briefs and checks results. It does
  not do bulk work itself when a worker can do it.
- Workers are subagents on Haiku: `builder` writes code, `reviewer` checks a diff against its brief.
- Every brief states:
  - Goal: the result wanted, and why.
  - Read: the files to read, with line ranges for `game.py`.
  - Done when: a check that can be run or seen.
- Before accepting any worker's output, the orchestrator runs its check itself. If it fails,
  the work goes back with the failure output. Never pass on a worker's report unchecked.
- Two builders never edit the same file at the same time.

## Checks
Python setup: `pip install -r fishing_sim/requirements.txt`

One test module:
```bash
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy python3 -m unittest fishing_sim.tests.test_v13v1_01_hotspots
```

All tests, four at a time (about 2 minutes):
```bash
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
ls fishing_sim/tests/test_*.py | xargs -n1 basename -s .py | xargs -P4 -I{} sh -c 'python3 -m unittest fishing_sim.tests.{} >/tmp/{}.log 2>&1 || echo "FAILED {}"'
```
Compare failures with the baseline in `docs/known-issues.md`.

Godot: there is no project yet. Add its run and test commands here with the first Godot task.

## Folder map
- `run_fishing_sim.py`: starts the Python game.
- `fishing_sim/core/game.py`: 17,778 lines holding most of the game (ship, world, longline,
  crew, weather, UI). Search it and read ranges, never the whole file.
- `fishing_sim/systems/`: separate systems such as radio, rescue, hotspots, navigation and flooding.
- `fishing_sim/world/`: fleet traffic, weather grid, coordinates and career saves.
- `fishing_sim/entities/`, `fishing_sim/ui/`: small modules; most logic is still in `game.py`.
- `fishing_sim/tests/`: unittest suite. Some tests check source text, not behaviour.
- `tools/`: benchmarks, release gate and sharded test runner.
- `docs/`: controls, roadmaps, changelogs, and the three working docs named above.
- `saves/`: career save. `cache/errors/`: crash reports from the Python game.
- `godot/`: the 3D remake (not created yet).
- `.claude/agents/`, `.claude/skills/`: workers and skills.
