extends Node3D
## Demo for the sea and sky. User args: output png path, then mood (noon, dawn, storm, fog, night).
## Renders about 1.5 s of frames, saves the viewport to the png and quits.

class FakeWeather extends RefCounted:
	var cloud := 0.0
	var rain := 0.0
	var fog := 0.0
	var wind := 0.0
	var storm := 0.0
	var wind_dir := 0.0
	var flash := 0.0

const MOODS := {
	"noon": {"hour": 12.0, "daylight": 1.0, "cloud": 0.3, "rain": 0.0, "fog": 0.0, "wind": 0.2, "storm": 0.0, "wind_dir": 0.6, "flash": 0.0, "strength": 0.3, "speed": 0.5},
	"dawn": {"hour": 6.2, "daylight": 0.45, "cloud": 0.5, "rain": 0.0, "fog": 0.0, "wind": 0.3, "storm": 0.0, "wind_dir": 0.6, "flash": 0.0, "strength": 0.35, "speed": 0.5},
	"storm": {"hour": 23.0, "daylight": 0.05, "cloud": 1.0, "rain": 1.0, "fog": 0.0, "wind": 0.95, "storm": 1.0, "wind_dir": 1.2, "flash": 0.5, "strength": 0.9, "speed": 0.3},
	"gale": {"hour": 14.0, "daylight": 1.0, "cloud": 1.0, "rain": 0.7, "fog": 0.0, "wind": 0.9, "storm": 0.8, "wind_dir": 1.2, "flash": 0.0, "strength": 0.85, "speed": 0.4},
	"fog": {"hour": 9.0, "daylight": 0.85, "cloud": 0.8, "rain": 0.0, "fog": 0.85, "wind": 0.08, "storm": 0.0, "wind_dir": 0.0, "flash": 0.0, "strength": 0.12, "speed": 0.2},
	"night": {"hour": 1.0, "daylight": 0.0, "cloud": 0.15, "rain": 0.0, "fog": 0.0, "wind": 0.15, "storm": 0.0, "wind_dir": 0.3, "flash": 0.0, "strength": 0.3, "speed": 0.5},
}

const FRAME_DT := 1.0 / 60.0
const FRAMES := 24

var _sea: SeaView = null
var _sky: SkyWeather = null
var _cam: Camera3D = null
var _weather := FakeWeather.new()
var _out := "/tmp/sea_demo.png"
var _mood := "noon"
var _t := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_mood = args[1]
	if not MOODS.has(_mood):
		push_error("demo_sea: unknown mood " + _mood)
		get_tree().quit(1)
		return

	_sky = SkyWeather.new()
	add_child(_sky)
	_sea = SeaView.new()
	add_child(_sea)

	# Stand-in ship: 33 m long, 8 m wide, 2 m tall, its bottom at the waterline (y = -1.5).
	var ship := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(33.0, 2.0, 8.0)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.55, 0.2, 0.15)
	sm.roughness = 0.8
	bm.material = sm
	ship.mesh = bm
	ship.position = Vector3(0.0, -0.5, 0.0)
	add_child(ship)

	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 5000.0
	add_child(_cam)
	_cam.position = Vector3(-40.0, 6.0, 12.0)
	_cam.look_at(Vector3(120.0, 0.0, -20.0), Vector3.UP)
	_cam.make_current()

	_sea.set_ship(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, 0.0)), 33.0, 8.0, true)
	_run()


func _run() -> void:
	var m: Dictionary = MOODS[_mood]
	_weather.cloud = m.cloud
	_weather.rain = m.rain
	_weather.fog = m.fog
	_weather.wind = m.wind
	_weather.storm = m.storm
	_weather.wind_dir = m.wind_dir
	_weather.flash = m.flash
	for i in FRAMES:
		_sky.sync(FRAME_DT, m.hour, m.daylight, _weather, _cam.position)
		_sea.sync(_cam.position, _t, m.strength, 2.2, m.wind, m.daylight)
		_sea.set_light(_sky.sun_dir, _sky.sun_color, _sky.sky_color, _sky.horizon_color, _sky.sun_energy)
		_sea.set_ship_speed(m.speed)
		_t += FRAME_DT
		await get_tree().process_frame
	# CPU check for height_at: five points within the un-faded zone, printed with the time used.
	var pts := [Vector2(-40, 12), Vector2(-10, 0), Vector2(20, -15), Vector2(-60, 40), Vector2(100, 30)]
	for p in pts:
		print("HEIGHT ", p.x, " ", p.y, " ", _t, " ", m.strength, " ", _sea.height_at(p))
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var err := img.save_png(_out)
	print("demo_sea: saved ", _out, " err=", err)
	get_tree().quit(0 if err == OK else 1)
