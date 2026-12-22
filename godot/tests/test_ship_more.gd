extends "res://tests/test_base.gd"
## Ladder choice, hull frame and hull waves against Python.
func v(a) -> Vector2: return Vector2(a[0], a[1])

func test_links_and_frame() -> void:
	var s = Ship.new()
	var m: Dictionary = golden()["ship_more"]
	for r in m["next_link"]:
		var k = s.next_link(int(r[0]), int(r[2]), v(r[1]), v(r[3]))
		check((k.name if k else null) == r[4], "next_link %s: %s" % [r, k.name if k else null])
	for r in m["hull_frame"]:
		var o: Array = s.hull_frame(v(r[0]))
		for i in 3:
			check(o[i].distance_to(v(r[1][i])) < 0.01, "hull_frame %s [%d]: %s" % [r, i, o[i]])

func test_strikes() -> void:
	var m: Dictionary = golden()["ship_more"]
	var wf := WaveField.new(3.0)
	wf.strength = 1.3
	wf.base_angle = 0.9
	var hw = HullWaveInteraction.new(1650.0, 420.0)
	var got := []
	for i in 2400:
		wf.time = i * 0.05
		for k in hw.update(0.05, Vector2(9000 + i * 10, 9000), 0.4, wf.height, 0.8, 0.1):
			got.append([i, k.zone, k.kind, k.energy, k.local_x, k.local_y])
	check(got.size() == m.strikes.size(), "strike count %d, want %d" % [got.size(), m.strikes.size()])
	for i in mini(got.size(), m.strikes.size()):
		var a = got[i]
		var b = m.strikes[i]
		check(absf(a[0] - b[0]) <= 1 and a[1] == b[1] and a[2] == b[2] and absf(a[3] - b[3]) < 0.02 and absf(a[4] - b[4]) < 1.0, "strike %s, want %s" % [a, b])
