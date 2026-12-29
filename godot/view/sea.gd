class_name SeaView
extends Node3D
## Sea surface for the 3D view. sea.gdshader evaluates the four WaveField components from game.py
## (lines 603-639) per vertex from world position. height_at() does the same on the CPU.
## Parent is assumed to be the world root (identity transform).

const SNAP := 16.0          ## mesh origin snaps to this, the largest cell size, so LOD rings stay aligned
const LEVELS := 5           ## rings of cells; ring k has cell 2^k m, outer half-size 80 * 2^k m
const CELL0 := 1.0          ## innermost cell size in metres (about 1 m within 80 m)
const HALF0 := 80.0         ## half-size of the innermost square in metres
const FADE_NEAR := 400.0    ## wave amplitude fades to zero between these distances from the centre
const FADE_FAR := 520.0
const G := 200.0
## Python COMPONENTS: (wavelength px, amplitude px, direction offset rad, phase rad)
const COMPONENTS := [[1600.0, 46.0, 0.0, 0.0], [900.0, 26.0, 0.5, 1.7], [520.0, 14.0, -0.8, 4.1], [300.0, 7.0, 1.7, 2.6]]

var _center := Vector3.ZERO
var _time := 0.0
var _strength := 0.4
var _base_angle := 2.2
var _wind := 0.0
var _daylight := 1.0
var _mat: ShaderMaterial = null
var _mesh_inst: MeshInstance3D = null
var _cut_node: Node3D = null     # the cutaway trench: walls and floor, moved with the ship
var _cut_len := -1.0
const CUT_W := 12.0              # trench width, from the centreline out to starboard (m)
const CUT_FLOOR := -4.6          # trench floor, ship space (m); the keel is at -3.2
const CUT_MARGIN := 2.0          # the trench runs this far past each end of the hull (m)
const CUT_TOP := -1.5            # the water surface in ship space (Data.WATERLINE_Y)


func _ready() -> void:
	_ensure()


func _ensure() -> void:
	if _mat != null:
		return
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://view/sea.gdshader")
	_mat.set_shader_parameter("ripple_a", _ripple_tex(0.05, 11))
	_mat.set_shader_parameter("ripple_b", _ripple_tex(0.03, 47))
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _build_mesh()
	_mesh_inst.material_override = _mat
	_mesh_inst.extra_cull_margin = 6.0
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_inst)


func _ripple_tex(freq: float, seed_value: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	n.seed = seed_value
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 3.0
	return t


## Square rings. Level k covers the square of half-size 80*2^k with cells of 2^k m, minus the square
## of half-size 80*2^(k-1) that the finer level covers. Each level has 160 x 160 cells in its grid, so
## the boundary of ring k matches the inner edge of ring k+1 exactly (2 coarse cells per fine pair).
func _build_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for lv in LEVELS:
		var h: float = CELL0 * pow(2.0, lv)
		var b: float = HALF0 * pow(2.0, lv)
		var inner: float = b * 0.5 if lv > 0 else 0.0
		var n := int(round(2.0 * b / h))
		var verts := PackedVector3Array()
		verts.resize((n + 1) * (n + 1))
		for j in n + 1:
			for i in n + 1:
				verts[j * (n + 1) + i] = Vector3(-b + i * h, 0.0, -b + j * h)
		var idx := PackedInt32Array()
		for j in n:
			for i in n:
				var cx: float = -b + (i + 0.5) * h
				var cz: float = -b + (j + 0.5) * h
				if lv > 0 and absf(cx) < inner and absf(cz) < inner:
					continue
				var p00 := j * (n + 1) + i
				var p10 := p00 + 1
				var p01 := p00 + (n + 1)
				var p11 := p01 + 1
				idx.append(p00)
				idx.append(p01)
				idx.append(p11)
				idx.append(p00)
				idx.append(p11)
				idx.append(p10)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Moves the mesh with the centre (snapped to SNAP) and sets the wave and colour uniforms.
## time in seconds; strength scales the wave amplitude; base_angle is the swell direction in radians;
## wind and daylight are 0..1.
func sync(center: Vector3, time: float, strength: float, base_angle: float, wind: float, daylight: float) -> void:
	_ensure()
	_center = center
	_time = time
	_strength = strength
	_base_angle = base_angle
	_wind = clampf(wind, 0.0, 1.0)
	_daylight = clampf(daylight, 0.0, 1.0)
	position = Vector3(snappedf(center.x, SNAP), 0.0, snappedf(center.z, SNAP))

	var dk := PackedVector4Array()
	var wp := PackedVector4Array()
	for i in COMPONENTS.size():
		var c: Array = COMPONENTS[i]
		var wl: float = c[0] * Data.WORLD_SCALE
		var k: float = TAU / wl
		var omega: float = sqrt(G * k)
		var amp: float = c[1] * Data.WORLD_SCALE * _strength
		var d := Vector2.RIGHT.rotated(_base_angle + c[2])
		dk.append(Vector4(amp, k, d.x, d.y))
		wp.append(Vector4(omega, c[3], 0.0, 0.0))
	var h_max := 0.0
	for c in COMPONENTS:
		h_max += float(c[1]) * Data.WORLD_SCALE * _strength * Data.U
	_mat.set_shader_parameter("h_max", h_max)
	_mat.set_shader_parameter("comp_dk", dk)
	_mat.set_shader_parameter("comp_wp", wp)

	_mat.set_shader_parameter("time", _time)
	_mat.set_shader_parameter("view_center", _center)
	_mat.set_shader_parameter("strength", _strength)
	_mat.set_shader_parameter("wind", _wind)
	_mat.set_shader_parameter("daylight", _daylight)
	_mat.set_shader_parameter("ripple_amp", 0.16 + 0.22 * _wind + 0.1 * _strength)

	# Colours are sRGB inputs (source_color). 
	var deep := Color(0.10, 0.20, 0.24).lerp(Color(0.09, 0.22, 0.26), _daylight)
	var shallow := Color(0.16, 0.34, 0.34).lerp(Color(0.13, 0.38, 0.38), _daylight)
	_mat.set_shader_parameter("deep_color", deep)
	_mat.set_shader_parameter("shallow_color", shallow)
	_mat.set_shader_parameter("wind_dir", Vector2(cos(_base_angle), sin(_base_angle)))


## Sun direction (pointing towards the sun), sun colour, sky colour and horizon colour, from SkyWeather.
func set_light(sun_dir: Vector3, sun_color: Color, sky_color: Color, horizon_color: Color, sun_energy: float = 1.0) -> void:
	_ensure()
	_mat.set_shader_parameter("sun_energy", sun_energy)
	_mat.set_shader_parameter("sun_dir", sun_dir.normalized())
	_mat.set_shader_parameter("sun_color", sun_color)
	_mat.set_shader_parameter("sky_color", sky_color)
	_mat.set_shader_parameter("horizon_color", horizon_color)


## xform is the ship's transform in world metres. length_m and beam_m are the hull size.
## When on is true, water inside the hull outline is removed and the wake is drawn.
func set_ship(xform: Transform3D, length_m: float, beam_m: float, on: bool) -> void:
	_ensure()
	_mat.set_shader_parameter("ship_xform_inv", Projection(xform.affine_inverse()))
	_mat.set_shader_parameter("ship_half", Vector2(length_m, beam_m))
	_mat.set_shader_parameter("hull_mask", 1.0 if on else 0.0)
	if _cut_node != null:
		_cut_node.global_transform = xform   # the sea node itself is moved to the ship centre, so set the world transform
		if not is_equal_approx(_cut_len, length_m):
			_build_cut(length_m)



## Starboard cutaway: the water is cut away from the centreline out to CUT_W metres, along the hull and
## a little past each end, so the hull down to the keel shows. The trench walls are dark blue, translucent
## with a thin light line at the surface. Off (the default) the sea is unchanged.
func set_cutaway(on: bool) -> void:
	_ensure()
	_mat.set_shader_parameter("cut_on", 1.0 if on else 0.0)
	_mat.set_shader_parameter("cut_w", CUT_W)
	_mat.set_shader_parameter("cut_margin", CUT_MARGIN)
	if on and _cut_node == null:
		_cut_node = Node3D.new()
		add_child(_cut_node)
		_build_cut(_cut_len if _cut_len > 0.0 else 33.0)
	if _cut_node != null:
		_cut_node.visible = on


func _build_cut(length_m: float) -> void:
	for c in _cut_node.get_children():
		c.queue_free()
	_cut_len = length_m
	var x := length_m + 2.0 * CUT_MARGIN
	var h := CUT_TOP - CUT_FLOOR
	var zc := CUT_W * 0.5
	# the floor runs under the hull to the port side too, so no ray through the open side ends in the sky
	_cut_box(Vector3(x, 0.2, 2.0 * CUT_W), Vector3(0.0, CUT_FLOOR - 0.1, 0.0), Color(0.03, 0.14, 0.27, 0.8), 0.0)
	var water := Color(0.03, 0.14, 0.27, 0.42)   # end walls only: the far long wall is left out so the rooms stay unfiltered
	_cut_box(Vector3(0.05, h, CUT_W), Vector3(0.5 * x, 0.5 * (CUT_TOP + CUT_FLOOR), zc), water, 0.0)
	_cut_box(Vector3(0.05, h, CUT_W), Vector3(-0.5 * x, 0.5 * (CUT_TOP + CUT_FLOOR), zc), water, 0.0)
	# thin surface line only where the water meets the cut: the far edge of the trench, inside the end walls
	var line := Color("#cdeeff")
	var lt := 0.04
	_cut_box(Vector3(x - 0.05, lt, lt), Vector3(0.0, CUT_TOP, CUT_W), line, 1.0)


func _cut_box(size: Vector3, pos: Vector3, col: Color, glow: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = col
	mi.material_override = m
	_cut_node.add_child(mi)
	return mi


## Ship speed 0..1 drives the wake size.
func set_ship_speed(speed: float) -> void:
	_ensure()
	_mat.set_shader_parameter("ship_speed", clampf(speed, 0.0, 1.0))


## Surface height in metres at a world (x, z) point, for the last synced time and strength.
func height_at(world_xz: Vector2) -> float:
	var p: Vector2 = world_xz / Data.U
	var h := 0.0
	for i in COMPONENTS.size():
		var c: Array = COMPONENTS[i]
		var wl: float = c[0] * Data.WORLD_SCALE
		var k: float = TAU / wl
		var omega: float = sqrt(G * k)
		var amp: float = c[1] * Data.WORLD_SCALE * _strength
		var d := Vector2.RIGHT.rotated(_base_angle + c[2])
		h += amp * sin(k * d.dot(p) - omega * _time + c[3])
	var dist := world_xz.distance_to(Vector2(_center.x, _center.z))
	var fade := 1.0 - Data.smooth(FADE_NEAR, FADE_FAR, dist)
	return h * Data.U * fade
