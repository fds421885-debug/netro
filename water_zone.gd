extends Node3D

# نظام البحر الكامل: ماء كوميكس + رذاذ + خسارة + رجوع للمضمار.
# حط السكربت على Node3D جديد في المشهد الرئيسي (مثلا WaterZone) واسحب العربية في خانة car.
# لازم toon_water.gdshader في res:// (و ink_outline.gdshader اختياري لخطوط الرذاذ).
#
# التسلسل لما العربية تنزل تحت water_level:
#  1) رذاذ كوميكس (تاج مدبب + قطرات + دائرة) + دوائر في الماء + كلمة SPLASH! + هزة كاميرا
#  2) العربية تغرق وتميل مقدمتها وتبطأ بسرعة (مقاومة الماء)
#  3) الشاشة تغمق، والعربية ترجع للمضمار في نص عرضه، عند نقطة قبل السقوط بمسافة، ويكمل السباق

signal car_fell
signal car_respawned

@export var car: CharacterBody3D
@export var camera: Camera3D                    # فاضي = الكاميرا الحالية
@export var sun_light: DirectionalLight3D       # اختياري: مسار لمعان الشمس يتبع الضوء
@export var water_shader: Shader                # فاضي = res://toon_water.gdshader
@export var ink_shader: Shader                  # فاضي = res://ink_outline.gdshader (لخطوط الرذاذ)

@export_group("Water")
@export var water_level := -5.0                 # ارتفاع سطح البحر (Y). لازم يكون تحت المضمار
@export var outer_radius := 2000.0
@export_range(0.0, 1.5) var wave_height := 0.3
@export_range(0.02, 1.0) var pattern_scale := 0.09
@export var flow_speed := 0.25
@export_range(2.0, 6.0) var bands := 3.0
@export_range(1.0, 16.0) var line_density := 4.0
@export_range(0.5, 4.0) var line_px := 1.7
@export var dots_per_meter := 1.3
@export_range(0.5, 0.95) var foam_level := 0.74
@export var deep_color := Color(0.10, 0.17, 0.42)
@export var mid_color := Color(0.16, 0.45, 0.68)
@export var light_color := Color(0.45, 0.80, 0.86)
@export var foam_color := Color(0.97, 0.97, 1.0)
@export var ink_color := Color(0.05, 0.04, 0.11)
@export var haze_color := Color(0.72, 0.56, 0.62)   # خليه قريب من لون الأفق في السما
@export var sun_color := Color(1.0, 0.82, 0.35)
@export var sky_reflect := Color(0.78, 0.45, 0.70)  # لون انعكاس السما قرب الأفق
@export_range(0.0, 1.0) var reflect_amount := 0.55
@export var haze_start := 40.0
@export var haze_end := 520.0

@export_group("Fall")
@export var trigger_offset := 0.3               # الوقوع لما Y العربية < water_level + هذا الرقم
@export var sink_time := 1.1                    # مدة الغرق قبل التغميق
@export var water_drag := 3.5                   # مقاومة الماء (أكبر = تبطأ أسرع)
@export var fade_out_time := 0.35
@export var fade_in_time := 0.5
@export var fade_color := Color(0.10, 0.06, 0.22)
@export var caption := "SPLASH!"
@export var caption_color := Color(1.0, 0.9, 0.2)
@export var shake_impact := 14.0                # قوة هزة الكاميرا (0 = إلغاء)

@export_group("Respawn")
@export var respawn_back_distance := 12.0       # الرجوع لنقطة قبل السقوط بهذي المسافة (متر)
@export var respawn_height := 0.6
@export var center_on_track := true             # يحط العربية في نص عرض المضمار
@export var max_half_width := 14.0
@export var track_group := ""                   # اختياري: اسم Group للمضمار (يساعد في حساب العرض لو حواليه أرض)
@export var snap_camera := true
@export var record_interval := 0.1

enum State { PLAY, SINK, WAIT }

const RESET_ZERO := ["speed", "forward_speed", "stop_timer", "drift_amount", "drift_time",
		"boost_timer", "_landing_timer", "_auto_drift_timer", "_wobble_vel", "_air_time",
		"_pitch_pos", "_pitch_vel", "_roll_pos", "_roll_vel", "_squat", "_body_drop",
		"_bounce_pos", "_bounce_vel", "steer_value", "_wall_time"]
const RESET_FALSE := ["drifting", "drift_requested", "drift_auto", "reverse_mode", "_grounded"]

var _state := State.PLAY
var _t := 0.0
var _water: MeshInstance3D
var _mat: ShaderMaterial
var _ripples: Array[Vector4] = [Vector4(0, 0, -1000, 0), Vector4(0, 0, -1000, 0),
		Vector4(0, 0, -1000, 0), Vector4(0, 0, -1000, 0)]
var _ripple_i := 0

var _hist: Array = []
var _acc := 0.0
var _rec_t := 0.0
var _start_pos := Vector3.ZERO
var _start_fwd := Vector3.FORWARD
var _sink_vel := Vector3.ZERO
var _sink_t := 0.0
var _grace := 0.0
var _camera_far_done := false

var _ink_mat: ShaderMaterial
var _fade_rect: ColorRect
var _label: Label


func _ready() -> void:
	add_to_group("water_zone")   # ink_edges يقرأ منه مستوى الماء عشان يرسم رغوة الشاطئ
	if water_shader == null and ResourceLoader.exists("res://toon_water.gdshader"):
		water_shader = load("res://toon_water.gdshader")
	if ink_shader == null and ResourceLoader.exists("res://ink_outline.gdshader"):
		ink_shader = load("res://ink_outline.gdshader")
	if water_shader == null:
		push_warning("water_zone: حط toon_water.gdshader في res:// أو اسحبه في خانة water_shader")
		return

	_build_water()
	_build_ui()
	if ink_shader != null:
		_ink_mat = ShaderMaterial.new()
		_ink_mat.shader = ink_shader
		_ink_mat.set_shader_parameter("line_color", Color(0.05, 0.05, 0.08))
		_ink_mat.set_shader_parameter("thickness", 0.04)
		_ink_mat.set_shader_parameter("wobble", 0.12)
		_ink_mat.set_shader_parameter("smooth_amount", 0.5)

	if car != null:
		_start_pos = car.global_position
		_start_fwd = _flat_forward()
	else:
		push_warning("water_zone: اسحب العربية في خانة car")


# ---------------------------------------------------------------- الماء
func _build_water() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = water_shader
	_push_params()

	_water = MeshInstance3D.new()
	_water.name = "ToonWater"
	_water.mesh = _build_disc(1.5, outer_radius, 44, 96)
	_water.material_override = _mat
	_water.top_level = true
	_water.extra_cull_margin = 16384.0
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.add_to_group("no_outline")   # لازم قبل add_child عشان ink_outline_all ما يلمسه
	_water.add_to_group("no_toon")
	add_child(_water)
	_water.global_position = Vector3(0.0, water_level, 0.0)


# قرص بحلقات تتباعد بشكل هندسي: كثيف قريب من الكاميرا وخفيف بعيد
func _build_disc(inner: float, outer: float, rings: int, segs: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	var k := pow(outer / inner, 1.0 / float(rings - 1))
	for i in rings:
		var r := inner * pow(k, float(i))
		for s in segs:
			var a := TAU * float(s) / float(segs)
			verts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for s in segs:
		idx.append_array([0, 1 + (s + 1) % segs, 1 + s])
	for i in rings - 1:
		for s in segs:
			var s1 := (s + 1) % segs
			var a0 := 1 + i * segs + s
			var a1 := 1 + i * segs + s1
			var b0 := 1 + (i + 1) * segs + s
			var b1 := 1 + (i + 1) * segs + s1
			idx.append_array([a0, a1, b0, a1, b1, b0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3(-outer, -10.0, -outer), Vector3(outer * 2.0, 20.0, outer * 2.0))
	return m


func _push_params() -> void:
	_mat.set_shader_parameter("wave_height", wave_height)
	_mat.set_shader_parameter("pattern_scale", pattern_scale)
	_mat.set_shader_parameter("flow_speed", flow_speed)
	_mat.set_shader_parameter("bands", bands)
	_mat.set_shader_parameter("line_density", line_density)
	_mat.set_shader_parameter("line_px", line_px)
	_mat.set_shader_parameter("foam_level", foam_level)
	_mat.set_shader_parameter("deep_color", deep_color)
	_mat.set_shader_parameter("mid_color", mid_color)
	_mat.set_shader_parameter("light_color", light_color)
	_mat.set_shader_parameter("foam_color", foam_color)
	_mat.set_shader_parameter("ink_color", ink_color)
	_mat.set_shader_parameter("haze_color", haze_color)
	_mat.set_shader_parameter("sun_color", sun_color)
	_mat.set_shader_parameter("sky_reflect", sky_reflect)
	_mat.set_shader_parameter("reflect_amount", reflect_amount)
	_mat.set_shader_parameter("haze_start", haze_start)
	_mat.set_shader_parameter("haze_end", haze_end)
	_mat.set_shader_parameter("dots_per_meter", dots_per_meter)


func _process(delta: float) -> void:
	if _mat == null:
		return
	_t += delta
	_mat.set_shader_parameter("u_time", _t)

	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera != null and not _camera_far_done:
		_camera_far_done = true
		if camera.far < outer_radius * 1.05:
			camera.far = outer_radius * 1.05

	# القرص يتبع الكاميرا (الأمواج محسوبة بإحداثيات العالم فمفيش انزلاق)
	var c := camera.global_position if camera != null else (car.global_position if car != null else Vector3.ZERO)
	_water.global_position = Vector3(c.x, water_level, c.z)

	if sun_light != null:
		_mat.set_shader_parameter("sun_dir", sun_light.global_transform.basis.z)


# ---------------------------------------------------------------- اللعب والسقوط
func _physics_process(delta: float) -> void:
	if car == null or _mat == null:
		return
	_grace = maxf(_grace - delta, 0.0)

	match _state:
		State.PLAY:
			_record(delta)
			if _grace <= 0.0 and car.global_position.y < water_level + trigger_offset:
				_on_fall()
		State.SINK:
			_sink_t += delta
			_sink_vel.y -= 14.0 * delta
			_sink_vel *= exp(-water_drag * delta)
			car.global_position += _sink_vel * delta
			if _sink_t < 0.6:
				var sgn := 1.0 if bool(car.get("invert_direction")) else -1.0
				car.rotate_object_local(Vector3.RIGHT, sgn * 0.9 * delta)


func _record(delta: float) -> void:
	_rec_t += delta
	if _rec_t < record_interval or not _car_on_ground():
		return
	_rec_t = 0.0
	var p := car.global_position
	if not _hist.is_empty():
		var last: Dictionary = _hist.back()
		var lp: Vector3 = last["pos"]
		_acc += Vector2(p.x - lp.x, p.z - lp.z).length()
	_hist.append({"pos": p, "fwd": _flat_forward(), "acc": _acc})
	if _hist.size() > 600:
		_hist.pop_front()


# العربية بقت بتمسك الأرض بأشعة الكفرات، فنسأل العربية نفسها
func _car_on_ground() -> bool:
	if car.has_method("is_grounded"):
		return bool(car.call("is_grounded"))
	return car.is_on_floor()


func _flat_forward() -> Vector3:
	var f: Vector3
	if car.has_method("get_forward"):
		f = car.call("get_forward")
	else:
		f = -car.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.001 else Vector3.FORWARD


func _on_fall() -> void:
	_state = State.SINK
	_sink_t = 0.0
	car_fell.emit()

	var vel := car.velocity
	_sink_vel = vel * 0.55
	car.set_physics_process(false)

	var strength := clampf(absf(vel.y) / 22.0 + Vector2(vel.x, vel.z).length() / 70.0, 0.45, 1.5)
	var pos := car.global_position
	pos.y = water_level
	_spawn_splash(pos, strength)
	_add_ripple(pos, strength)
	_pop_caption()
	if shake_impact > 0.0 and car.has_signal("landed"):
		car.emit_signal("landed", shake_impact * strength)

	await get_tree().create_timer(sink_time).timeout
	await _fade(1.0, fade_out_time)
	_respawn()
	_state = State.PLAY
	_grace = 1.0
	await _fade(0.0, fade_in_time)


func _respawn() -> void:
	var pos := _start_pos
	var fwd := _start_fwd
	if not _hist.is_empty():
		var chosen: Dictionary = _hist[0]
		var end_acc: float = _hist.back()["acc"]
		for i in range(_hist.size() - 1, -1, -1):
			if end_acc - float(_hist[i]["acc"]) >= respawn_back_distance:
				chosen = _hist[i]
				break
		pos = chosen["pos"]
		fwd = chosen["fwd"]

	if center_on_track:
		pos = _center_on_track(pos, fwd)
	pos.y += respawn_height

	var look_dir := -fwd if bool(car.get("invert_direction")) else fwd
	car.global_transform = Transform3D(Basis.looking_at(look_dir, Vector3.UP), pos)
	car.velocity = Vector3.ZERO
	_reset_car_state()
	car.set_physics_process(true)
	if car.has_method("reset_physics_interpolation"):
		car.call("reset_physics_interpolation")

	if snap_camera and camera != null:
		if camera.get("_dir") != null:
			camera.set("_dir", fwd)
		var dist = camera.get("distance")
		var hgt = camera.get("height")
		if dist != null and hgt != null:
			camera.global_position = pos - fwd * float(dist) + Vector3.UP * float(hgt)
			var lh = camera.get("look_height")
			camera.look_at(pos + Vector3.UP * (float(lh) if lh != null else 0.8), Vector3.UP)

	# بعد الرجوع نبدأ التسجيل من جديد من نقطة الرجوع
	_hist.clear()
	_acc = 0.0
	_start_pos = pos
	_start_fwd = fwd
	car_respawned.emit()


func _reset_car_state() -> void:
	for n in RESET_ZERO:
		if car.get(n) != null:
			car.set(n, 0.0)
	for n in RESET_FALSE:
		if car.get(n) != null:
			car.set(n, false)
	if car.get("drift_level") != null:
		car.set("drift_level", 0)
	if car.get("confirmed_dir") != null:
		car.set("confirmed_dir", 0)
	if car.get("single_dir") != null:
		car.set("single_dir", 0)
	if car.get("boost_mult_now") != null:
		car.set("boost_mult_now", 1.0)
	if car.has_signal("drift_changed"):
		car.emit_signal("drift_changed", false)
	if car.has_signal("drift_level_changed"):
		car.emit_signal("drift_level_changed", 0)


# نص المضمار: نطلق أشعة للأسفل يمين ويسار ونحسب أين تنتهي الأرض
func _center_on_track(pos: Vector3, fwd: Vector3) -> Vector3:
	var right := fwd.cross(Vector3.UP).normalized()
	var space := get_world_3d().direct_space_state
	var base := _ray_down(space, pos)
	if base.is_empty():
		return pos
	var base_y: float = base["position"].y
	var lo := _extent(space, pos, -right, base_y)
	var hi := _extent(space, pos, right, base_y)
	return pos + right * (hi - lo) * 0.5


func _extent(space: PhysicsDirectSpaceState3D, pos: Vector3, dir: Vector3, base_y: float) -> float:
	var d := 0.0
	while d < max_half_width:
		var nd := d + 0.5
		var hit := _ray_down(space, pos + dir * nd)
		if hit.is_empty():
			break
		if absf(float(hit["position"].y) - base_y) > 0.8:
			break
		if track_group != "":
			var col = hit["collider"]
			if not (col is Node and (col as Node).is_in_group(track_group)):
				break
		d = nd
	return d


func _ray_down(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	var from := p + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0)
	q.exclude = [car.get_rid()]
	return space.intersect_ray(q)


# ---------------------------------------------------------------- الرذاذ
func _add_ripple(pos: Vector3, strength: float) -> void:
	_ripples[_ripple_i] = Vector4(pos.x, pos.z, _t, strength)
	_mat.set_shader_parameter("ripple%d" % _ripple_i, _ripples[_ripple_i])
	_ripple_i = (_ripple_i + 1) % 4


func _splash_material(color: Color, transparent := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif _ink_mat != null:
		m.next_pass = _ink_mat
	return m


func _fx_mesh(mesh: Mesh, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("no_outline")
	mi.add_to_group("no_toon")
	parent.add_child(mi)
	return mi


func _spawn_splash(pos: Vector3, strength: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos

	# تاج رذاذ مدبب (قرون بيضاء بحدود حبر)
	var crown_mat := _splash_material(Color(0.93, 0.99, 1.0))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.30
	cone.height = 1.0
	cone.radial_segments = 4
	cone.rings = 1
	cone.material = crown_mat
	var n := 14
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.25
		var outward := Vector3(cos(a), 0.0, sin(a))
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = outward * (0.5 + 0.6 * strength)
		var axis := Vector3.UP.cross(outward).normalized()
		holder.basis = Basis(axis, 0.28 + randf() * 0.25)
		var mi := _fx_mesh(cone, holder)
		mi.position.y = 0.5
		var h := (1.2 + randf() * 1.4) * (0.7 + 0.6 * strength)
		holder.scale = Vector3(0.2, 0.01, 0.2)
		var tw := create_tween()
		tw.tween_property(holder, "scale", Vector3(1.0, h, 1.0), 0.16) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.15)
		tw.tween_property(holder, "scale", Vector3(0.1, 0.01, 0.1), 0.35) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# قطرات
	var drop := SphereMesh.new()
	drop.radius = 0.14
	drop.height = 0.28
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = _splash_material(Color(0.93, 0.99, 1.0))
	var ps := CPUParticles3D.new()
	ps.mesh = drop
	ps.amount = int(22.0 * strength) + 10
	ps.one_shot = true
	ps.explosiveness = 1.0
	ps.lifetime = 1.2
	ps.direction = Vector3.UP
	ps.spread = 55.0
	ps.initial_velocity_min = 6.0 * strength
	ps.initial_velocity_max = 14.0 * strength
	ps.gravity = Vector3(0.0, -28.0, 0.0)
	ps.scale_amount_min = 0.5
	ps.scale_amount_max = 1.4
	root.add_child(ps)
	ps.emitting = true

	# دائرة بيضاء تتسع على السطح وتختفي
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 8
	var ring_mat := _splash_material(Color(1, 1, 1, 0.9), true)
	torus.material = ring_mat
	var ring := _fx_mesh(torus, root)
	ring.scale = Vector3(1.0, 0.06, 1.0)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(9.0 * strength, 0.06, 9.0 * strength), 0.7) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rt.tween_property(ring_mat, "albedo_color:a", 0.0, 0.7)

	get_tree().create_timer(1.8).timeout.connect(root.queue_free)


# ---------------------------------------------------------------- الواجهة
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(fade_color.r, fade_color.g, fade_color.b, 0.0)
	layer.add_child(_fade_rect)

	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 120)
	_label.add_theme_color_override("font_color", caption_color)
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.10))
	_label.add_theme_constant_override("outline_size", 26)
	_label.modulate.a = 0.0
	layer.add_child(_label)


func _pop_caption() -> void:
	if caption == "" or _label == null:
		return
	_label.text = caption
	_label.modulate.a = 1.0
	_label.scale = Vector2.ZERO
	_label.rotation = deg_to_rad(-8.0)
	_label.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	var tw := create_tween()
	tw.tween_property(_label, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.55)
	tw.tween_property(_label, "modulate:a", 0.0, 0.25)


func _fade(to_alpha: float, time: float) -> void:
	_fade_rect.color = Color(fade_color.r, fade_color.g, fade_color.b, _fade_rect.color.a)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", to_alpha, time)
	await tw.finished
