#!/usr/bin/env python3
"""Export reference values from the Python game to godot/tests/golden.json.

Run from the project root:
  SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy python3 tools/make_godot_golden.py
"""
import json, math, random, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.dont_write_bytecode = True
from fishing_sim.core import game as G
from pygame.math import Vector2 as V

random.seed(1962)
g = G.Game()
s, w = g.ship, g.world
L = G.Level
xy = lambda p: [round(p[0], 5), round(p[1], 5)]
out = {}
out["ship"] = {
    "hull": [xy(p) for p in s.hull],
    "markers": {k: xy(p) for k, p in s.markers.items()},
    "stations": {k: xy(p) for k, p in s.wheelhouse_stations.items()},
    "links": [[k.name, k.kind, [[int(l), xy(p)] for l, p in k.ends.items()]] for k in s.links],
    "n_walls": len(s.walls), "n_open_edges": len(s.open_edges), "n_solids": len(s.solids),
    "bunk_stands": [xy(p) for p in s.bunk_stands],
    "below_solids": [list(map(lambda v: round(v, 4), r)) for r in s.below_solids],
    "nearest_hull": [[xy(p), xy(s.nearest_hull_point(V(p)))] for p in [(0, 300), (900, 10), (-400, -500), (100, 60)]],
}
pts = {0: [(-750, 0), (-528, 126), (-198, -65), (660, 0), (-82, -105), (198, 86)], -1: [(-355, -71), (-412, 0), (190, -21), (321, 21), (600, 0)], 1: [(198, 39), (363, 0), (224, -31)]}
paths = []
for lv, ps in pts.items():
    for a in ps:
        for b in ps:
            if a != b:
                nav = s.maps[L(lv)]
                p = s.find_path(V(a), V(b), L(lv))
                n, q = 0.0, V(a)
                for r in p: n += q.distance_to(r); q = V(r)
                paths.append([lv, a, b, bool(nav.connected(V(a), V(b))), len(p), round(n, 1)])
out["paths"] = paths
wf = w.waves; wf.strength, wf.base_angle, wf.time = 0.7, 1.9, 33.0
out["waves"] = [[x, y, round(wf.height(V(x, y)), 5)] for x in (-900, 0, 1234) for y in (-500, 77, 2600)]
w.waves.strength, w.waves.base_angle, w.waves.time = 0.4, 2.2, 0.0
w.time = 1234.5
out["world"] = {"time": 1234.5, "hour": w.hour(), "day": w.day_number(), "date": w.calendar_date_text(), "daylight": w.daylight(),
    "column": [[d, w.surface_temp(d), w.thermocline(d), w.bottom_m(d), [w.temp_at(m, d) for m in (10, 90, 260)]] for d in (200, 1500, 4000, 7000)],
    "current": [[m, xy(w.current(m))] for m in (0, 60, 300)],
    "blocked": [[xy(V(p)), h, bool(w.blocked(V(p), h))] for p in [(1050, -360), (0, -1000), (0, -1100), (3600, -1200), (8000, 9000), (700, -500)] for h in (0.0, 1.2)],
    "land_w": [xy(p) for p in w.land_w], "berth": xy(w.berth), "ship_start": xy(w.ship_pos)}
w.time = 0.0
# Straight run at fixed throttle: propulsion, drift and acceleration, no randomness involved in ship_pos.
def sail(keys_down, secs, **kw):
    g2 = G.Game(); w2 = g2.world
    w2.ship_pos = V(9000, 12000); w2.auto_weather = False; w2.sea_state = 0.3
    g2.weather.wind = 0.4; g2.weather.wind_dir = 1.0
    for k, v in kw.items(): setattr(w2, k, v)
    class K:
        def __getitem__(self, k): return k in keys_down
    for _ in range(int(secs * 20)): w2.update(0.05, K(), True, True, 1.0)
    return [xy(w2.ship_pos), round(w2.heading, 5), round(w2.speed, 4), round(w2.throttle, 5), w2.prop_direction]
import pygame
out["sail"] = {"ahead_20s": sail({pygame.K_UP}, 20), "ahead_right_20s": sail({pygame.K_UP, pygame.K_RIGHT}, 20),
    "astern_25s": sail({pygame.K_DOWN}, 25), "autopilot_60s": sail(set(), 60, destination=V(20000, 16000)),
    "drift_30s": sail(set(), 30)}
f = []
for env, cool, hold, deck, steps in [(22, False, False, True, 200), (0.5, True, True, False, 600), (8, False, False, False, 300)]:
    for cut in (False, True):
        c = G.Catch("bigeye", 5200, 0.95); c.bled = c.gutted = cut; c.alive = not cut
        for _ in range(steps): c.tick(0.5, env, cool, hold, deck)
        f.append([env, cool, hold, deck, steps, cut, c.core, c.quality, c.grade(), c.sale_value()])
out["fish"] = f
ln = g.line; bw = []
for t in (0.0, 350.0):
    w.time = t
    for z in (100, 300, 700):
        for d in (2000, 6000):
            for bait in ("squid", "saury", None):
                w.hotspots = []
                bw.append([t, z, d, bait, ln.bite_weights({"z": float(z), "bait": bait, "fresh": 0.8, "pos": V(0, d * w.scale)}, d)])
out["bite_weights"] = bw
from fishing_sim.systems import gear_handling as gh
out["gear"] = {"slip": [[a, p, n, c, gh.calculate_hauler_slip(a, p, n, c)] for a in (0.2, 0.9, 1.5) for p in (0.5, 1.0) for n in (1, 2) for c in (50.0, 100.0)],
    "wear": [[a, st, gh.line_wear_per_second(a, st)] for a in (0.3, 1.2) for st in (gh.ROLLER_WORKING, gh.ROLLER_BYPASSED, gh.ROLLER_JAMMED)],
    "snag": [[a, st, c, gh.roller_snag_rate(a, st, c)] for a in (0.3, 1.2) for st in (gh.ROLLER_WORKING, gh.ROLLER_BYPASSED) for c in (30.0, 100.0)]}
out["gear_states"] = [gh.ROLLER_WORKING, gh.ROLLER_BYPASSED, gh.ROLLER_JAMMED]
wx = g.weather; ww = []
for kind in wx.ORDER:
    wx.cloud, wx.rain, wx.fog, wx.wind, wx.storm = wx.KINDS[kind]
    w.time = 300.0
    ww.append([kind, wx.bite_mod(), wx.air_temp(), wx.visibility_km(), wx.wind_kt()])
out["weather"] = ww
(ROOT / "godot/tests/golden.json").write_text(json.dumps(out, indent=0))
print("ok", len(json.dumps(out)))
