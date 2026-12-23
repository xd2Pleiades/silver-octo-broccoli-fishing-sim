class_name SkyWeather
extends Node3D
## Sun and moon, sky dome, fog, rain and lightning. sync() reads a weather object with the fields
## cloud, rain, fog, wind, storm, flash (0..1) and wind_dir (radians).
## Sun path: sunrise at hour 6 in the east (+x), noon overhead, sunset at hour 18 in the west (-x).

const FOG_CLEAR_M := 10000.0   ## visibility in clear weather
const FOG_FULL_M := 180.0      ## visibility in full fog
const RAIN_AMOUNT := 6000
const NOON_SUN := Color(1.0, 0.97, 0.9)
const DAWN_SUN := Color(1.0, 0.6, 0.35)
const MOON := Color(0.35, 0.42, 0.6)

## Read by the sea and the demo. sun_dir points towards the sun.
var sun_dir := Vector3(0.0, 1.0, 0.3).normalized()
var sun_color := NOON_SUN
var sky_color := Color(0.22, 0.45, 0.78)
var horizon_color := Color(0.72, 0.82, 0.88)

var sun_energy := 1.0        ## 0 when cloud or night hides the sun

var _env: Environment = null
var _sky_mat: ShaderMaterial = null
var _sun: DirectionalLight3D = null
var _moon: DirectionalLight3D = null
var _rain: CPUParticles3D = null
var _drift := Vector2.ZERO


func _ready() -> void:
	_ensure()


func _ensure() -> void:
	if _env != null:
		return
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://view/sky.gdshader")
	var cn := FastNoiseLite.new()
	cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cn.fractal_type = FastNoiseLite.FRACTAL_FBM
	cn.fractal_octaves = 5
	cn.frequency = 0.006
	var ct := NoiseTexture2D.new()
	ct.noise = cn
	ct.width = 512
	ct.height = 512
	ct.seamless = true
	_sky_mat.set_shader_parameter("cloud_noise", ct)

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.0004
	_env.fog_light_color = horizon_color
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 300.0
	add_child(_sun)
	_moon = DirectionalLight3D.new()
	_moon.shadow_enabled = false
	add_child(_moon)

	_rain = CPUParticles3D.new()
	_rain.emitting = false
	_rain.local_coords = false
	_rain.amount = 8
	_rain.lifetime = 1.0
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(60.0, 8.0, 60.0)
	_rain.direction = Vector3(0.0, -1.0, 0.0)
	_rain.spread = 4.0
	_rain.initial_velocity_min = 14.0
	_rain.initial_velocity_max = 16.0
	_rain.gravity = Vector3.ZERO
	_rain.particle_flag_align_y = true
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 1.0)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.8, 0.85, 0.9, 0.25)
	q.material = qm
	_rain.mesh = q
	add_child(_rain)


## delta in seconds; hour 0..24; daylight 0..1; weather as described above; camera_pos in world metres.
func sync(delta: float, hour: float, daylight: float, weather, camera_pos: Vector3) -> void:
	_ensure()
	var cloud: float = weather.cloud
	var rain: float = weather.rain
	var fog: float = weather.fog
	var wind: float = weather.wind
	var storm: float = weather.storm
	var wdir: float = weather.wind_dir
	var flash: float = weather.flash
	daylight = clampf(daylight, 0.0, 1.0)

	# Sun angle: 0 at hour 6 (east horizon), PI/2 at noon, PI at hour 18 (west horizon).
	var a := (hour - 6.0) / 12.0 * PI
	var el := sin(a)
	sun_dir = Vector3(cos(a), el, 0.3).normalized()
	var warm := 1.0 - smoothstep(0.0, 0.35, el)
	sun_color = MOON.lerp(NOON_SUN.lerp(DAWN_SUN, warm), smoothstep(-0.12, 0.1, el))
	var sun_k := smoothstep(-0.05, 0.2, el) * (1.0 - 0.6 * cloud)
	sun_energy = sun_k * (1.0 - clampf(rain + 0.8 * fog, 0.0, 1.0))
	_sun.light_color = sun_color
	_sun.light_energy = 1.2 * sun_k * (1.0 - 0.9 * clampf(rain + storm + 0.8 * fog, 0.0, 1.0))
	_sun.basis = Basis.looking_at(-sun_dir, Vector3.UP)

	# Moon: opposite the sun, from above the horizon, dim at night, flashes with lightning.
	var moon_dir := Vector3(-cos(a), maxf(0.3, -el), 0.3).normalized()
	_moon.basis = Basis.looking_at(-moon_dir, Vector3.UP)
	_moon.light_color = MOON
	_moon.light_energy = 0.7 * (1.0 - daylight) * (1.0 - 0.5 * cloud) + 2.0 * flash

	# Sky colours: blue day, warm at dawn and dusk, dim moonlit grey-blue night; grey in overcast and rain.
	var warm_hor := Color(0.72, 0.82, 0.88).lerp(Color(0.95, 0.6, 0.4), warm * 0.8)
	var zen := Color(0.12, 0.14, 0.2).lerp(Color(0.22, 0.45, 0.78), daylight)
	var hor := Color(0.2, 0.22, 0.28).lerp(warm_hor, daylight)
	var overcast := clampf(0.5 * cloud + 0.5 * rain, 0.0, 1.0)
	var grey := Color(0.4, 0.43, 0.46).lerp(Color(0.16, 0.18, 0.24), 1.0 - daylight)
	sky_color = zen.lerp(grey, overcast * 0.7)
	horizon_color = hor.lerp(grey, overcast * 0.7)
	# Storm cloud shuts out the light.
	var gloom := 1.0 - 0.4 * clampf(storm + 0.3 * rain, 0.0, 1.0)
	sky_color = Color(sky_color.r * gloom, sky_color.g * gloom, sky_color.b * gloom)
	horizon_color = Color(horizon_color.r * gloom, horizon_color.g * gloom, horizon_color.b * gloom)

	if flash > 0.0:
		sky_color = sky_color.lerp(Color(0.5, 0.56, 0.7), flash * 0.4)
		horizon_color = horizon_color.lerp(Color(0.5, 0.56, 0.7), flash * 0.4)

	_sky_mat.set_shader_parameter("zenith_color", sky_color)
	_sky_mat.set_shader_parameter("horizon_color", horizon_color)
	_sky_mat.set_shader_parameter("sun_color", sun_color)
	_sky_mat.set_shader_parameter("sun_dir", sun_dir)
	_sky_mat.set_shader_parameter("cloud", cloud)
	_sky_mat.set_shader_parameter("rain", rain)
	_sky_mat.set_shader_parameter("storm", storm)
	_sky_mat.set_shader_parameter("flash", flash)
	_sky_mat.set_shader_parameter("daylight", daylight)
	_drift += Vector2(cos(wdir), sin(wdir)) * (0.004 + 0.02 * wind) * delta
	_sky_mat.set_shader_parameter("drift", _drift)

	# Fog: visibility falls from 10 km to 120 m as fog rises; rain adds some haze.
	var fog_eff := clampf(fog + 0.25 * rain + 0.1 * storm, 0.0, 1.0)
	var vis := FOG_CLEAR_M * pow(FOG_FULL_M / FOG_CLEAR_M, fog_eff)
	_env.fog_sky_affect = clampf(fog * 1.1, 0.0, 1.0)
	_env.fog_density = 3.9 / vis
	_env.fog_light_color = horizon_color
	_env.ambient_light_energy = 0.5 + 0.25 * daylight + 1.0 * flash
	# Storm cloud overhead is nearly black, so the deck would be too: use flat grey light instead.
	_env.ambient_light_sky_contribution = 1.0 - 0.85 * storm
	_env.ambient_light_color = Color(0.2, 0.23, 0.3).lerp(Color(0.62, 0.68, 0.74), daylight)

	# Rain: slanted by the wind, around the camera.
	var slant := wind * 0.35
	_rain.direction = Vector3(cos(wdir) * slant, -1.0, sin(wdir) * slant).normalized()
	_rain.initial_velocity_min = 12.0 + 6.0 * storm
	_rain.initial_velocity_max = 14.0 + 6.0 * storm
	_rain.position = Vector3(camera_pos.x, camera_pos.y + 8.0, camera_pos.z)
	var amt := maxi(8, int(RAIN_AMOUNT * rain))
	if absi(amt - _rain.amount) > 150:
		_rain.amount = amt
	_rain.emitting = rain > 0.02
