extends Node3D

# دخان التفحيط الكرتوني: أبيض، مليان، وبيطلع من الكفرات نفسها زي العربيات الحقيقية.
# مع خط حبر أسود حوالين كل فقاعة (يحتاج ink_outline.gdshader).

@export var car: CharacterBody3D
@export var left_wheel: Node3D
@export var right_wheel: Node3D
@export var wheel_radius := 0.35

@export_group("Tire")
@export var tire_width := 0.35              # عرض الكفر: الدخان بيطلع على العرض ده
@export var back_offset := 0.12             # الدخان يبدأ ورا نقطة التلامس بالمسافة دي
@export var outward_bias := 0.25            # ميل الدخان لبرا ناحية جنب الكفر (0 = بالظبط ورا)
@export var up_bias := 0.35                 # ميل الدخان لفوق (0 = لزق في الأرض)

@export_group("Smoke")
@export var amount := 64                    # كل ما زاد، الدخان ورا الكفر أكتر تواصل (من غير فراغات)
@export var puff_lifetime := 0.9
@export var puff_size := 0.45
@export var spread_speed := 1.8
@export var rise_speed := 0.6
@export var min_speed := 5.0
@export var brake_smoke := true

@export_group("Cloud")
@export var cloud_enabled := true
@export var cloud_amount := 14
@export var cloud_lifetime := 1.5
@export var cloud_size := 1.0

@export_group("Heat")
@export var heat_time := 2.0
@export var heat_size_mult := 1.5
@export var heat_cool_time := 1.5

@export_group("Camera Fade")
@export var fade_near := true
@export var fade_min_distance := 1.2
@export var fade_max_distance := 4.0

@export_group("Style")
@export var smoke_color := Color(1.0, 1.0, 1.0)
@export var pop_shrink_start := 0.55

@export_group("Outline")
@export var outline_enabled := true               # خط الحبر الأسود حوالين الفقاعات
@export var outline_shader: Shader                # اسحب ink_outline.gdshader (أو خليه في res://)
@export var outline_color := Color(0.05, 0.05, 0.08)
@export var outline_thickness := 0.04
@export var outline_wobble := 0.2

@export_group("Bursts")
@export var boost_burst_enabled := false   # الانفجار اللي بعد ما تخلص تفحيط (مقفول)
@export var landing_dust_enabled := true
@export var landing_min_impact := 5.0

var _smoke: Array[CPUParticles3D] = []
var _cloud: Array[CPUParticles3D] = []
var _burst: Array[CPUParticles3D] = []
var _mesh: SphereMesh
var _grow_curve: Curve
var _pop_curve: Curve
var _heat := 0.0


func _ready() -> void:
	_build_shared()
	for i in 2:
		_smoke.append(_make_emitter(0))
		_cloud.append(_make_emitter(1))
		_burst.append(_make_emitter(2))

	if car != null:
		if car.has_signal("boost_started"):
			car.connect("boost_started", _on_boost_started)
		if car.has_signal("landed"):
			car.connect("landed", _on_landed)


func _build_shared() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = smoke_color
	mat.disable_receive_shadows = true
	if fade_near:
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		mat.distance_fade_min_distance = fade_min_distance
		mat.distance_fade_max_distance = fade_max_distance

	if outline_enabled:
		var sh := outline_shader
		if sh == null and ResourceLoader.exists("res://ink_outline.gdshader"):
			sh = load("res://ink_outline.gdshader")
		if sh != null:
			var om := ShaderMaterial.new()
			om.shader = sh
			om.set_shader_parameter("line_color", outline_color)
			om.set_shader_parameter("thickness", outline_thickness)
			om.set_shader_parameter("wobble", outline_wobble)
			om.set_shader_parameter("distance_scale", 0.0)
			om.set_shader_parameter("smooth_amount", 1.0)
			if fade_near:
				om.set_shader_parameter("fade_min", fade_min_distance)
				om.set_shader_parameter("fade_max", fade_max_distance)
			mat.next_pass = om
		else:
			push_warning("drift_smoke: ink_outline.gdshader مش موجود، الدخان بدون خط")

	_mesh = SphereMesh.new()
	_mesh.radius = 0.5
	_mesh.height = 1.0
	_mesh.radial_segments = 14
	_mesh.rings = 8
	_mesh.material = mat

	_grow_curve = Curve.new()
	_grow_curve.min_value = 0.0
	_grow_curve.max_value = 2.0
	_grow_curve.add_point(Vector2(0.0, 0.8))      # من أول لحظة كبير وهو لسه على الكفر
	_grow_curve.add_point(Vector2(0.12, 1.0))
	_grow_curve.add_point(Vector2(pop_shrink_start, 1.15))
	_grow_curve.add_point(Vector2(1.0, 0.0))

	_pop_curve = Curve.new()
	_pop_curve.min_value = 0.0
	_pop_curve.max_value = 2.0
	_pop_curve.add_point(Vector2(0.0, 0.2))
	_pop_curve.add_point(Vector2(0.2, 1.2))
	_pop_curve.add_point(Vector2(0.6, 1.0))
	_pop_curve.add_point(Vector2(1.0, 0.0))


# kind: 0 = دخان الكفر، 1 = سحابة، 2 = انفجار
func _make_emitter(kind: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _mesh
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.randomness = 0.7
	p.color = smoke_color

	match kind:
		0:
			# شريط رفيع على عرض الكفر: زي دخان بيطلع من الاحتكاك
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(tire_width * 0.5, 0.04, 0.1)
			p.amount = amount
			p.lifetime = puff_lifetime
			p.one_shot = false
			p.explosiveness = 0.0
			p.scale_amount_curve = _grow_curve
			p.direction = Vector3(0, 0, -1)    # بيتظبط كل فريم حسب الحركة
			p.spread = 22.0
			p.initial_velocity_min = spread_speed * 0.5
			p.initial_velocity_max = spread_speed
			p.gravity = Vector3(0, rise_speed, 0)
			p.damping_min = 1.5
			p.damping_max = 3.0
			p.scale_amount_min = puff_size * 0.7
			p.scale_amount_max = puff_size * 1.3
		1:
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(tire_width * 0.6, 0.06, 0.15)
			p.amount = cloud_amount
			p.lifetime = cloud_lifetime
			p.one_shot = false
			p.explosiveness = 0.0
			p.scale_amount_curve = _grow_curve
			p.direction = Vector3(0, 0, -1)
			p.spread = 45.0
			p.initial_velocity_min = spread_speed * 0.15
			p.initial_velocity_max = spread_speed * 0.5
			p.gravity = Vector3(0, rise_speed * 0.5, 0)
			p.damping_min = 0.8
			p.damping_max = 1.6
			p.scale_amount_min = cloud_size * 0.7
			p.scale_amount_max = cloud_size * 1.3
		2:
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.25
			p.amount = 16
			p.lifetime = puff_lifetime * 0.9
			p.one_shot = true
			p.explosiveness = 1.0
			p.scale_amount_curve = _pop_curve
			p.direction = Vector3(0, 0.3, 0)
			p.spread = 180.0
			p.flatness = 0.8
			p.initial_velocity_min = spread_speed * 1.5
			p.initial_velocity_max = spread_speed * 3.0
			p.gravity = Vector3(0, rise_speed * 0.5, 0)
			p.damping_min = 3.0
			p.damping_max = 5.0
			p.scale_amount_min = puff_size * 1.0
			p.scale_amount_max = puff_size * 1.6

	add_child(p)
	return p


func _process(delta: float) -> void:
	if car == null or _smoke.is_empty():
		return

	var is_drifting: bool = car.get("drifting")
	var is_braking: bool = car.get("braking")
	var fwd_speed: float = car.get("forward_speed")
	var drift_amt: float = car.get("drift_amount")
	var fast := absf(fwd_speed) > min_speed

	var drift_on := is_drifting and fast
	var brake_on := brake_smoke and is_braking and absf(fwd_speed) > min_speed * 1.5
	var on := drift_on or brake_on

	if drift_on:
		_heat = move_toward(_heat, 1.0, delta / maxf(heat_time, 0.1))
	else:
		_heat = move_toward(_heat, 0.0, delta / maxf(heat_cool_time, 0.1))

	var size_k := lerpf(1.0, heat_size_mult, _heat)
	var dens := lerpf(0.9, 1.6, maxf(drift_amt, _heat)) if drift_on else 0.8

	# اتجاه الدخان: عكس حركة العربية (مخلوط مع اتجاه وشها)
	var fwd: Vector3 = car.call("get_forward")
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var vel := Vector3(car.velocity.x, 0.0, car.velocity.z)
	var sgn := 1.0 if fwd_speed >= 0.0 else -1.0
	var back := -fwd * sgn
	if vel.length() > 1.0:
		back = (-vel.normalized() * 0.6 + back * 0.4).normalized()
	var yaw: float = car.global_rotation.y

	for i in 2:
		var wheel: Node3D = left_wheel if i == 0 else right_wheel
		var side := 0.0
		var base_pos := car.global_position
		if wheel != null:
			base_pos = wheel.global_position - Vector3.UP * wheel_radius
			side = signf((wheel.global_position - car.global_position).dot(right))
		var pos := base_pos + back * back_offset
		var world_dir := (back + right * side * outward_bias + Vector3.UP * up_bias).normalized()

		var s := _smoke[i]
		var c := _cloud[i]
		for e in [s, c]:
			e.global_position = pos
			e.global_rotation = Vector3(0.0, yaw, 0.0)       # الشريط يتماشى مع عرض الكفر
			e.direction = e.global_transform.basis.inverse() * world_dir

		s.emitting = on
		c.emitting = on and cloud_enabled and (_heat > 0.15 or brake_on)
		s.speed_scale = dens
		c.speed_scale = lerpf(0.8, 1.3, _heat)
		s.scale_amount_min = puff_size * 0.7 * size_k
		s.scale_amount_max = puff_size * 1.3 * size_k
		c.scale_amount_min = cloud_size * 0.7 * size_k
		c.scale_amount_max = cloud_size * 1.3 * size_k

		_burst[i].global_position = base_pos


func _fire_burst() -> void:
	for p in _burst:
		p.restart()
		p.emitting = true


func _on_boost_started() -> void:
	if boost_burst_enabled:
		_fire_burst()


func _on_landed(impact: float) -> void:
	if landing_dust_enabled and impact >= landing_min_impact:
		_fire_burst()
