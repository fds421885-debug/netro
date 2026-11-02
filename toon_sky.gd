extends Node

# سكاي بوكس كرتوني على ستايل Spider-Verse. بيعمل Sky ويربطه بالـ WorldEnvironment لوحده.
# حط السكربت على Node اسمه ToonSky في المشهد الرئيسي.
# غيّر preset من الـ Inspector: Dusk (غروب) / Day (نهار) / Custom (ألوانك).

enum Preset { DUSK, DAY, CUSTOM }

@export var preset: Preset = Preset.DUSK
@export var world_environment: WorldEnvironment   # فاضي = يدور عليه لوحده أو يعمل واحد
@export var sun_light: DirectionalLight3D         # اسحب الـ DirectionalLight3D عشان الشمس تتحط في مكان الضوء
@export var shader: Shader                        # فاضي = يتلقط من res://toon_sky.gdshader

@export_group("Custom Colors (لما preset = Custom)")
@export var top_color := Color(0.16, 0.10, 0.40)
@export var mid_color := Color(0.36, 0.28, 0.80)
@export var low_color := Color(0.95, 0.35, 0.60)
@export var horizon_color := Color(1.0, 0.74, 0.35)
@export var ground_near_color := Color(0.22, 0.50, 0.62)
@export var ground_haze_color := Color(0.95, 0.62, 0.55)
@export var sun_color := Color(1.0, 0.85, 0.30)
@export var halo_color := Color(1.0, 0.55, 0.45)
@export var cloud_color := Color(1.0, 0.88, 0.90)
@export var cloud_shade_color := Color(0.72, 0.45, 0.78)

@export_group("Bands & Halftone")
@export_range(2.0, 14.0) var bands := 7.0
@export_range(2.0, 14.0) var ground_bands := 5.0
@export_range(0.3, 1.5) var gradient_power := 0.6
@export_range(0.0, 1.0) var halftone_amount := 1.0     # 0 = من غير نقط
@export var dots_per_height := 80.0                    # أكبر = نقط أصغر
@export_range(0.0, 0.95) var dot_start := 0.5

@export_group("Ink")
@export var line_color := Color(0.05, 0.05, 0.08)
@export_range(0.001, 0.05) var horizon_line_width := 0.004
@export var boil_fps := 8.0
@export_range(0.0, 0.1) var grain_amount := 0.02

@export_group("Sun")
@export var sun_direction := Vector3(0.4, 0.3, -0.8)   # بيتجاهله لو حطيت sun_light
@export_range(0.0, 0.5) var sun_size := 0.07
@export_range(0.0, 0.05) var sun_outline := 0.008
@export_range(0.0, 0.4) var sun_halo := 0.12

@export_group("Clouds")
@export var cloud_count := 9.0                         # لازم رقم صحيح
@export var cloud_rows := 1.3
@export var cloud_base_el := 0.10
@export_range(0.0, 1.0) var cloud_cover := 0.6         # أكبر = غيوم أكتر
@export_range(0.3, 1.5) var cloud_size := 1.0
@export var cloud_wind := 0.01
@export_range(0.0, 0.05) var cloud_outline := 0.012
@export_range(0.0, 0.05) var cloud_wobble := 0.012
@export_range(0.0, 0.3) var cloud_shade_h := 0.07
@export_range(0.0, 1.0) var cloud_shade_dots := 1.0

@export_group("Fog")
@export var use_fog := false
@export var fog_density := 0.004

@export_group("Misc")
@export var live_update := true

var _mat: ShaderMaterial


func _ready() -> void:
	if shader == null and ResourceLoader.exists("res://toon_sky.gdshader"):
		shader = load("res://toon_sky.gdshader")
	if shader == null:
		push_warning("toon_sky: حط toon_sky.gdshader في res:// أو اسحبه في خانة shader")
		return

	if world_environment == null:
		world_environment = _find_world_env(get_tree().root)
	if world_environment == null:
		world_environment = WorldEnvironment.new()
		add_child(world_environment)

	var env := world_environment.environment
	if env == null:
		env = Environment.new()
		world_environment.environment = env

	_mat = ShaderMaterial.new()
	_mat.shader = shader

	var sky := Sky.new()
	sky.sky_material = _mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.fog_enabled = use_fog
	if use_fog:
		env.fog_light_color = _palette()["horizon"]
		env.fog_density = fog_density
		env.fog_sky_affect = 0.0

	_push()


func _process(_delta: float) -> void:
	if _mat == null:
		return
	if live_update or sun_light != null:
		_push()


func _find_world_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n
	for c in n.get_children():
		var r := _find_world_env(c)
		if r != null:
			return r
	return null


func _palette() -> Dictionary:
	match preset:
		Preset.DUSK:
			return {
				"top": Color(0.16, 0.10, 0.40), "mid": Color(0.36, 0.28, 0.80),
				"low": Color(0.95, 0.35, 0.60), "horizon": Color(1.0, 0.74, 0.35),
				"ground_near": Color(0.22, 0.50, 0.62), "ground_haze": Color(0.95, 0.62, 0.55),
				"sun": Color(1.0, 0.85, 0.30), "halo": Color(1.0, 0.55, 0.45),
				"cloud": Color(1.0, 0.88, 0.90), "cloud_shade": Color(0.72, 0.45, 0.78),
			}
		Preset.DAY:
			return {
				"top": Color(0.20, 0.45, 0.92), "mid": Color(0.35, 0.65, 0.98),
				"low": Color(0.60, 0.85, 1.0), "horizon": Color(0.95, 0.98, 1.0),
				"ground_near": Color(0.50, 0.76, 0.66), "ground_haze": Color(0.80, 0.92, 0.88),
				"sun": Color(1.0, 0.92, 0.45), "halo": Color(1.0, 0.95, 0.70),
				"cloud": Color(1.0, 1.0, 1.0), "cloud_shade": Color(0.70, 0.80, 0.95),
			}
	return {
		"top": top_color, "mid": mid_color, "low": low_color, "horizon": horizon_color,
		"ground_near": ground_near_color, "ground_haze": ground_haze_color,
		"sun": sun_color, "halo": halo_color,
		"cloud": cloud_color, "cloud_shade": cloud_shade_color,
	}


func _push() -> void:
	var sd := sun_direction
	if sun_light != null:
		sd = sun_light.global_transform.basis.z    # الضوء بيشع في اتجاه -Z، فالشمس في اتجاه +Z

	var p: Dictionary = _palette()
	_mat.set_shader_parameter("top_color", p["top"])
	_mat.set_shader_parameter("mid_color", p["mid"])
	_mat.set_shader_parameter("low_color", p["low"])
	_mat.set_shader_parameter("horizon_color", p["horizon"])
	_mat.set_shader_parameter("ground_near_color", p["ground_near"])
	_mat.set_shader_parameter("ground_haze_color", p["ground_haze"])
	_mat.set_shader_parameter("sun_color", p["sun"])
	_mat.set_shader_parameter("halo_color", p["halo"])
	_mat.set_shader_parameter("cloud_color", p["cloud"])
	_mat.set_shader_parameter("cloud_shade_color", p["cloud_shade"])

	_mat.set_shader_parameter("bands", bands)
	_mat.set_shader_parameter("ground_bands", ground_bands)
	_mat.set_shader_parameter("gradient_power", gradient_power)
	_mat.set_shader_parameter("halftone_amount", halftone_amount)
	_mat.set_shader_parameter("dots_per_height", dots_per_height)
	_mat.set_shader_parameter("dot_start", dot_start)

	_mat.set_shader_parameter("line_color", line_color)
	_mat.set_shader_parameter("horizon_line_width", horizon_line_width)
	_mat.set_shader_parameter("boil_fps", boil_fps)
	_mat.set_shader_parameter("grain_amount", grain_amount)

	_mat.set_shader_parameter("sun_dir", sd)
	_mat.set_shader_parameter("sun_size", sun_size)
	_mat.set_shader_parameter("sun_outline", sun_outline)
	_mat.set_shader_parameter("sun_halo", sun_halo)

	_mat.set_shader_parameter("cloud_count", roundf(cloud_count))
	_mat.set_shader_parameter("cloud_rows", cloud_rows)
	_mat.set_shader_parameter("cloud_base_el", cloud_base_el)
	_mat.set_shader_parameter("cloud_cover", cloud_cover)
	_mat.set_shader_parameter("cloud_size", cloud_size)
	_mat.set_shader_parameter("cloud_wind", cloud_wind)
	_mat.set_shader_parameter("cloud_outline", cloud_outline)
	_mat.set_shader_parameter("cloud_wobble", cloud_wobble)
	_mat.set_shader_parameter("cloud_shade_h", cloud_shade_h)
	_mat.set_shader_parameter("cloud_shade_dots", cloud_shade_dots)
