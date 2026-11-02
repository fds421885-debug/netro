extends CharacterBody3D

signal drift_changed(is_drifting: bool)
signal engine_changed(is_on: bool)
signal boost_started
signal drift_level_changed(level: int)
signal surface_changed(surface: String)
signal landed(impact: float)

enum State { OFF, DRIVE, BRAKE, REVERSE }
var state: State = State.OFF

# ---------------- المراجع ----------------
@export_group("References")
@export var body: Node3D

@export_group("Wheels")
@export var front_left_wheel: Node3D
@export var front_right_wheel: Node3D
@export var rear_left_wheel: Node3D
@export var rear_right_wheel: Node3D
@export var wheel_radius := 0.35
@export var front_steer_angle := 25.0
@export var rear_steer_angle := 8.0
@export var wheel_steer_smooth := 10.0
@export var wheel_spin_sign := 1.0
@export var drift_countersteer := 0.5    # قوة عكس التوجيه للكفرات الأمامية وقت التفحيط

# ---------------- للتجربة ----------------
@export_group("Debug")
@export var auto_start := true           # المحرك شغال من البداية
@export var use_keyboard := true         # A/D أو الأسهم
@export var use_mouse := true
@export var steer_sign := 1.0
@export var invert_direction := true     # true = وش الموديل ناحية +Z

# ---------------- السرعة ----------------
@export_group("Speed")
@export var max_speed := 40.0
@export var max_reverse_speed := 12.0
@export var acceleration := 16.0
@export var brake_decel := 35.0
@export var reverse_accel := 10.0
@export var stop_pause := 0.25
@export var long_response := 10.0

@export_group("Coasting")
@export var coast_rolling := 1.5
@export var coast_drag := 0.003

@export_group("Nature")
@export var slope_influence := 0.5       # تأثير الطلعات والنزلات (0 = بدون تأثير)
@export var slope_engine_factor := 0.3   # نسبة تأثير الميل والمحرك شغال
@export var slide_scrub := 0.25          # احتكاك الانزلاق الجانبي، بيبطّئ العربية وهي مفصولة
@export var wind := Vector3.ZERO         # اتجاه وقوة الرياح بالعالم (م/ث). مثلا Vector3(0, 0, 8)

# ---------------- اللف ----------------
@export_group("Steering")
@export var turn_speed := 1.8
@export var high_speed_turn := 0.65
@export var drift_turn_mult := 1.25      # مضاعف اللف وقت التفحيط
@export var min_speed_for_turn := 3.0
@export var steer_in_rate := 5.0
@export var steer_out_rate := 8.0
@export var arcade_reverse_steer := false

# ---------------- الجريب والتفحيط ----------------
@export_group("Grip & Drift")
@export var normal_grip := 12.0
@export var drift_angle := 32.0          # زاوية الانزلاق المطلوبة بالدرجات (الأهم في الإحساس)
@export var drift_follow := 8.0          # كل ما زاد، الزاوية ثابتة أكتر. وكل ما قل، الانزلاق أحرّ
@export var brake_grip := 4.0            # جريب وقت الفرملة
@export var max_slip_angle := 50.0       # أقصى زاوية انزلاق مسموحة (حماية من الدوران)
@export var drift_min_speed := 14.0      # أقل سرعة لبدء التفحيط
@export var drift_in_rate := 3.0         # سرعة الدخول في التفحيط
@export var drift_out_rate := 3.5        # سرعة الخروج منه
@export var drift_speed_loss := 4.0
@export var drift_min_speed_ratio := 0.6
@export var drift_kick := 0.05           # دفعة جانبية عند بداية التفحيط

# ---------------- بوست بعد التفحيط ----------------
@export_group("Drift Boost")
@export var level_times: Array[float] = [0.7, 1.5, 2.4]      # ثواني التفحيط للوصول لكل درجة (1 و2 و3)
@export var boost_mults: Array[float] = [1.10, 1.18, 1.28]   # قوة البوست لكل درجة
@export var boost_durations: Array[float] = [0.9, 1.5, 2.1]  # مدة البوست لكل درجة
@export var boost_kick := 2.0            # دفعة سرعة فورية × الدرجة

# ---------------- اللمس ----------------
@export_group("Input")
@export var double_tap_time := 0.3
@export var tap_max_hold := 0.2
@export var brake_hold_time := 0.35
@export var single_confirm_time := 0.08

@export_group("Physics")
@export var gravity := 30.0
@export var floor_snap := 0.6            # بيلزّق العربية بالمضمار ويمنع الطيران عند الحواف
@export var max_climb_angle := 55.0       # أقصى ميل تقدر العربية تطلعه (بالدرجات)، أكتر منه يعتبر حيطة
@export var floor_stick := 2.0           # ضغطة خفيفة على الأرض عشان العربية ما تطيرش على النزلات

@export_group("Suspension & Landing")
@export var susp_ray_up := 0.5           # الشعاع بيبدأ من فوق الكفر بالمسافة دي
@export var susp_max_droop := 0.15       # أقصى نزول للكفر لتحت وقت الطيران (متر)
@export var wheel_suspension := true     # اقفلها (false) لو عايز تتأكد إن مشكلة الكفرات من التعليق
@export var susp_max_compress := 0.05    # أقصى طلوع للكفر لفوق (متر). لو لسه بيدخل في الهيكل خليه 0
@export var susp_spring := 140.0         # قوة النابض
@export var susp_damper := 14.0          # التخميد (أقل = ارتداد أكتر)
@export var susp_land_kick := 0.04       # قوة انضغاط الكفرات عند الهبوط
@export var body_tilt_follow := 10.0     # سرعة ميل الهيكل مع الأرض
@export var air_pitch_factor := 0.6      # ميل مقدمة العربية مع مسار القفزة
@export var air_control := 0.25          # قدرة اللف وهي في الهواء
@export var step_height := 0.3           # العربية تطلع فوق الحجارة والحواف الأقل من الارتفاع ده (0 = إلغاء)
@export var landing_min_impact := 6.0    # أقل قوة هبوط تفقدها التوازن
@export var landing_slip_time := 1.0     # مدة فقدان التوازن (ثانية)
@export var landing_grip_min := 0.25     # أقل جريب بعد الهبوط
@export var landing_wobble := 1.2        # قوة الترنح
@export var wobble_decay := 2.0          # سرعة زوال الترنح
@export var wobble_counter := 3.0        # سرعة زواله لو اللاعب عدّل العربية
@export var landing_drift_time := 3.0    # بعد الهبوط القوي: أي لفة يمين أو يسار تفحّط تلقائي لمدة (ثانية)
@export var air_grace := 0.12            # مهلة قبل ما تتحسب العربية في الهواء (تمنع اعتبار الطلعة نطة)

@export_group("Engine Shake")
@export var engine_shake_enabled := true
@export var engine_start_shake := 1.0    # قوة هزة التشغيل
@export var engine_stop_shake := 1.4     # قوة هزة الإطفاء (أقوى شوية)
@export var engine_shake_amount := 0.02  # إزاحة الهيكل بالمتر عند أقوى لحظة
@export var engine_shake_roll := 0.02    # ميل الهيكل بالراديان
@export var engine_shake_time := 0.5     # مدة الهزة بالثواني

@export_group("Weight Transfer")
@export var speed_squat := 0.06          # العربية بتنزل بالقدر ده (متر) عند أقصى سرعة وترفع لما تبطّئ
@export var pitch_gain := 0.07           # نغزة المقدمة عند الفرملة، وميل المقدمة لفوق عند التسارع
@export var roll_gain := 0.08            # ميل الهيكل عند اللف والتفحيط
@export var body_spring := 110.0         # سرعة استجابة الهيكل
@export var body_damper := 11.0          # ارتداده (أقل = ارتداد أكتر)
@export var body_dyn_limit := 0.08         # أقصى نزول للهيكل من السرعة والارتداد (متر). الكفرات بتنزل معاه ومش بتدخل فيه
@export var accel_norm := 25.0           # التسارع اللي يعتبر "كامل" (م/ث²)
@export var lat_norm := 30.0             # التسارع الجانبي اللي يعتبر "كامل"
@export var susp_long_transfer := 0.03   # انتقال الحمل بين الكفرات الأمامية والخلفية (متر)
@export var susp_lat_transfer := 0.04    # انتقال الحمل بين كفرات اليمين واليسار (متر)

# ---------------- متغيرات داخلية ----------------
const MOUSE_ID := -1000

# أنواع الأسطح: rolling = مقاومة الدحرجة، grip = التماسك، top = أقصى سرعة
const SURFACES := {
	"asphalt": {"rolling": 1.0, "grip": 1.0, "top": 1.0},
	"gravel": {"rolling": 2.0, "grip": 0.7, "top": 0.85},
	"grass": {"rolling": 3.0, "grip": 0.6, "top": 0.75},
	"sand": {"rolling": 5.0, "grip": 0.5, "top": 0.6},
	"mud": {"rolling": 4.0, "grip": 0.4, "top": 0.55},
	"ice": {"rolling": 0.3, "grip": 0.15, "top": 1.0},
}

var engine_on := false
var speed := 0.0
var forward_speed := 0.0
var stop_timer := 0.0
var reverse_mode := false

var touches := {}
var press_msec := {}
var last_tap_msec := -100000

var left_down := false
var right_down := false
var both_time := 0.0
var single_dir := 0
var single_time := 0.0
var confirmed_dir := 0

var braking := false
var drift_requested := false
var drift_amount := 0.0
var drifting := false
var drift_time := 0.0
var drift_level := 0
var boost_timer := 0.0
var boost_mult_now := 1.0
var steer_value := 0.0

var surface_name := "asphalt"
var surface_rolling := 1.0
var surface_grip := 1.0
var surface_top := 1.0
var slope_accel := 0.0

var _grounded := false
var _air_time := 0.0
var _step_cooldown := 0.0
var _auto_drift_timer := 0.0
var drift_auto := false
var _landing_timer := 0.0
var _landing_total := 1.0
var _wobble_vel := 0.0
var _ground_up := Vector3.UP
var _tilt_up := Vector3.UP
var _prev_forward_speed := 0.0
var _prev_yaw := 0.0
var _a_long := 0.0
var _a_lat := 0.0
var _a_long_n := 0.0
var _a_lat_n := 0.0
var _pitch_pos := 0.0
var _pitch_vel := 0.0
var _roll_pos := 0.0
var _roll_vel := 0.0
var _squat := 0.0
var _body_drop := 0.0
var _step_offset := 0.0
var _body_base := Basis.IDENTITY
var _body_base_origin := Vector3.ZERO
var _bounce_pos := 0.0
var _bounce_vel := 0.0
var _eng_shake := 0.0
var _eng_shake_t := 0.0
var _eng_shake_freq := 30.0

var _wheels: Array = []
var _wheel_spin := 0.0
var _front_yaw := 0.0
var _rear_yaw := 0.0


func _ready() -> void:
	floor_snap_length = floor_snap
	floor_max_angle = deg_to_rad(max_climb_angle)
	floor_constant_speed = true
	_setup_wheels()
	if body != null:
		_body_base = body.transform.basis
		_body_base_origin = body.transform.origin
	if auto_start:
		_set_engine(true)


func _setup_wheels() -> void:
	var list := [
		[front_left_wheel, true],
		[front_right_wheel, true],
		[rear_left_wheel, false],
		[rear_right_wheel, false],
	]
	for item in list:
		var node: Node3D = item[0]
		if node != null:
			var rest_local := to_local(node.global_position)
			var fwd_local := Vector3(0.0, 0.0, 1.0) if invert_direction else Vector3(0.0, 0.0, -1.0)
			var right_local := fwd_local.cross(Vector3.UP)
			var fs := signf(rest_local.dot(fwd_local))
			if fs == 0.0:
				fs = 1.0 if item[1] else -1.0
			var ss := signf(rest_local.dot(right_local))
			_wheels.append({
				"node": node,
				"base": node.transform.basis,
				"origin": node.transform.origin,
				"rest_local": rest_local,
				"front": item[1],
				"fs": fs,
				"ss": ss,
				"pos": 0.0,
				"vel": 0.0,
				"rest_dist": -1.0,
				"hit": false,
				"point": Vector3.ZERO,
			})


func get_forward() -> Vector3:
	return global_transform.basis.z if invert_direction else -global_transform.basis.z


# =====================================================
#  المحرك
# =====================================================
func _set_engine(on: bool) -> void:
	engine_on = on
	reverse_mode = false
	stop_timer = 0.0
	boost_timer = 0.0
	drift_time = 0.0
	drift_level = 0
	state = State.DRIVE if on else State.OFF
	# هزة خفيفة عند التشغيل (سريعة وناعمة) وعند الإطفاء (أبطأ وأقوى شوية)
	_eng_shake = engine_start_shake if on else engine_stop_shake
	_eng_shake_freq = 38.0 if on else 22.0
	_eng_shake_t = 0.0
	engine_changed.emit(on)


# =====================================================
#  اللمس والماوس
# =====================================================
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_press(event.index, event.position)
		else:
			_on_release(event.index)

	elif event is InputEventScreenDrag:
		touches[event.index] = _side_of(event.position)

	elif use_mouse and not _mouse_emulates_touch():
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_press(MOUSE_ID, event.position)
			else:
				_on_release(MOUSE_ID)
		elif event is InputEventMouseMotion and touches.has(MOUSE_ID):
			touches[MOUSE_ID] = _side_of(event.position)


func _on_press(id: int, pos: Vector2) -> void:
	touches[id] = _side_of(pos)
	press_msec[id] = Time.get_ticks_msec()


func _on_release(id: int) -> void:
	var now := Time.get_ticks_msec()
	var held: int = now - int(press_msec.get(id, now))
	touches.erase(id)
	press_msec.erase(id)
	if touches.is_empty() and held <= int(tap_max_hold * 1000.0):
		_register_tap(now)


func _register_tap(now: int) -> void:
	if now - last_tap_msec <= int(double_tap_time * 1000.0):
		_set_engine(not engine_on)
		last_tap_msec = -100000
	else:
		last_tap_msec = now


func _mouse_emulates_touch() -> bool:
	return ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)


func _side_of(pos: Vector2) -> int:
	var half := get_viewport().get_visible_rect().size.x * 0.5
	return -1 if pos.x < half else 1


# =====================================================
#  الحلقة الرئيسية
# =====================================================
func _physics_process(delta: float) -> void:
	_step_cooldown = maxf(_step_cooldown - delta, 0.0)
	_auto_drift_timer = maxf(_auto_drift_timer - delta, 0.0)
	_landing_timer = maxf(_landing_timer - delta, 0.0)
	_read_input(delta)
	slope_accel = _compute_slope_accel()
	_update_speed(delta)
	_update_drift(delta)
	_update_steering(delta)
	_update_velocity(delta)
	_update_surface()
	_update_dynamics(delta)
	_update_suspension(delta)
	_update_visuals(delta)


# ---------------- قراءة الإدخال ----------------
func _read_input(delta: float) -> void:
	left_down = touches.values().has(-1)
	right_down = touches.values().has(1)

	if use_keyboard:
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			left_down = true
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			right_down = true

	var both := left_down and right_down

	if left_down != right_down:
		var dir := 1 if right_down else -1
		if dir != single_dir:
			single_dir = dir
			single_time = 0.0
		single_time += delta
		if single_time >= single_confirm_time or _auto_drift_timer > 0.0:
			confirmed_dir = single_dir
		both_time = 0.0
	elif both:
		both_time += delta
	else:
		single_dir = 0
		single_time = 0.0
		confirmed_dir = 0
		both_time = 0.0
		if reverse_mode:
			reverse_mode = false
			state = State.DRIVE if engine_on else State.OFF

	# فرملة = الإصبعين نزلوا مع بعض (من غير لف قبلها).
	# أما لو كنت بتلف وضغطت الجنب التاني فده تفحيط، ويكمل طول ما إنت ماسك.
	# ولو السرعة قليلة ومينفعش تفحيط، الإمساك بالاتنين فرملة عادية.
	var can_drift_speed := speed > drift_min_speed * (0.6 if drifting else 1.0)
	braking = both and both_time >= brake_hold_time and (confirmed_dir == 0 or not can_drift_speed)
	# بعد الهبوط القوي: أي لفة بإصبع واحد تفحّط تلقائي (من غير الإصبع التاني)
	drift_auto = _auto_drift_timer > 0.0 and left_down != right_down
	drift_requested = (both and (confirmed_dir != 0 or braking)) or drift_auto


# ---------------- السرعة ----------------
func _update_speed(delta: float) -> void:
	# تأثير الطلعات والنزلات (قوي والمحرك مطفي، وخفيف والمحرك شغال)
	speed += slope_accel * (slope_engine_factor if engine_on else 1.0) * delta

	# 1) وضع الرجوع لورا
	if reverse_mode:
		var rate := reverse_accel if speed <= 0.0 else brake_decel * surface_grip
		speed = move_toward(speed, -max_reverse_speed, rate * delta)
		return

	# 2) فرملة
	if braking:
		if speed > 0.1:
			state = State.BRAKE
			stop_timer = 0.0
			speed = move_toward(speed, 0.0, brake_decel * surface_grip * delta)
		elif engine_on:
			speed = 0.0
			stop_timer += delta
			if stop_timer >= stop_pause:
				reverse_mode = true
				state = State.REVERSE
		else:
			speed = move_toward(speed, 0.0, brake_decel * surface_grip * delta)
		return

	stop_timer = 0.0

	# 3) محرك مطفي
	if not engine_on:
		# مقاومة الهواء (بتتأثر بالرياح) + مقاومة الدحرجة (بتتأثر بنوع السطح)
		var air_speed := speed - wind.dot(get_forward())
		speed -= coast_drag * air_speed * absf(air_speed) * delta
		speed = move_toward(speed, 0.0, coast_rolling * surface_rolling * delta)
		return

	# 4) محرك شغال
	state = State.DRIVE
	if speed < 0.0:
		speed = move_toward(speed, max_speed, brake_decel * surface_grip * delta)
	elif drifting and drift_requested:
		var floor_speed := max_speed * drift_min_speed_ratio
		if speed > floor_speed:
			speed = move_toward(speed, floor_speed, drift_speed_loss * delta)
	else:
		var cap := max_speed * surface_top * (boost_mult_now if boost_timer > 0.0 else 1.0)
		if speed > cap:
			speed = move_toward(speed, cap, 6.0 * surface_rolling * delta)
		else:
			var ratio := clampf(speed / cap, 0.0, 1.0)
			var a := acceleration * maxf(1.0 - ratio * ratio, 0.08)
			if boost_timer > 0.0:
				a = maxf(a, acceleration * 0.8)
			speed = move_toward(speed, cap, a * delta)


# ---------------- التفحيط ----------------
func _update_drift(delta: float) -> void:
	var min_s := drift_min_speed * (0.6 if drifting else 1.0)
	if drift_auto:
		min_s *= 0.5
	var can := drift_requested and speed > min_s and not reverse_mode
	var target := 1.0 if can else 0.0
	var rate := drift_in_rate if target > drift_amount else drift_out_rate
	drift_amount = move_toward(drift_amount, target, rate * delta)

	# شحن التفحيط: بيزيد طول ما ماسك الاتجاه، ويوصل لدرجة 1 و2 و3
	if drifting and can and confirmed_dir != 0 and not drift_auto:
		drift_time += delta
		var lvl := 0
		for i in level_times.size():
			if drift_time >= level_times[i]:
				lvl = i + 1
		if lvl != drift_level:
			drift_level = lvl
			drift_level_changed.emit(lvl)

	# أول ما ترفع إيدك من التفحيط وانت واصل لدرجة: بوست وكمّل قدام
	if drifting and not can and drift_level > 0 and not braking:
		_release_boost()

	var now := drift_amount > 0.25
	if now != drifting:
		drifting = now
		if drifting:
			drift_time = 0.0
			if confirmed_dir != 0:
				var right := get_forward().cross(Vector3.UP)
				velocity += -right * float(confirmed_dir) * speed * drift_kick
		else:
			drift_time = 0.0
			if drift_level != 0:
				drift_level = 0
				drift_level_changed.emit(0)
		drift_changed.emit(drifting)

	if boost_timer > 0.0:
		boost_timer = maxf(boost_timer - delta, 0.0)


func _release_boost() -> void:
	var idx := drift_level - 1
	if engine_on and not boost_mults.is_empty() and not boost_durations.is_empty():
		boost_mult_now = boost_mults[clampi(idx, 0, boost_mults.size() - 1)]
		boost_timer = boost_durations[clampi(idx, 0, boost_durations.size() - 1)]
		speed += boost_kick * float(drift_level)
		boost_started.emit()
	drift_level = 0
	drift_time = 0.0
	drift_level_changed.emit(0)


# ---------------- التوجيه ----------------
func _get_steer() -> int:
	if left_down != right_down:
		return single_dir
	if left_down and right_down:
		return 0 if reverse_mode else confirmed_dir
	return 0


func _update_steering(delta: float) -> void:
	var target := float(_get_steer())
	var rate := steer_in_rate if target != 0.0 else steer_out_rate
	steer_value = move_toward(steer_value, target, rate * delta)

	var speed_factor := clampf(absf(speed) / min_speed_for_turn, 0.0, 1.0) * (air_control if _in_air() else 1.0)
	var ratio := clampf(absf(speed) / max_speed, 0.0, 1.0)
	var rate_turn := turn_speed * lerpf(1.0, high_speed_turn, ratio)
	rate_turn *= lerpf(1.0, drift_turn_mult, drift_amount)

	var dir_sign := signf(speed)
	if arcade_reverse_steer and speed < 0.0:
		dir_sign = 1.0

	rotate_y(-steer_value * steer_sign * rate_turn * speed_factor * dir_sign * delta)

	# ترنح بعد الهبوط: العربية بتلف شوية لحد ما يهدا أو اللاعب يعدّلها
	if absf(_wobble_vel) > 0.01 and _grounded:
		rotate_y(_wobble_vel * delta)
		var opp := clampf(steer_value * signf(_wobble_vel), 0.0, 1.0)
		_wobble_vel *= exp(-(wobble_decay + wobble_counter * opp) * delta)
	elif absf(_wobble_vel) <= 0.01:
		_wobble_vel = 0.0


# ---------------- الحركة الفعلية ----------------
func _update_velocity(delta: float) -> void:
	var on_floor := is_on_floor()
	var n := get_floor_normal() if on_floor else Vector3.UP

	# اتجاه العربية على مستوى الأرض نفسه، فبيتبع الطلعة والنزلة بدل ما يخبط فيها
	var fwd_h := get_forward()
	var fwd := (fwd_h - n * fwd_h.dot(n)).normalized()
	var right := fwd.cross(n)

	var v_n := n * velocity.dot(n)           # الجزء العمودي على الأرض
	var v_t := velocity - v_n                # الجزء الموازي للأرض

	var long_v := v_t.dot(fwd)               # الحركة الأمامية
	var lat_v := v_t.dot(right)              # الحركة الجانبية (الانزلاق)

	# في الهواء الكفرات مش لامسة الأرض، فمفيش تسارع ولا تمسّك
	var air_k := 0.05 if _in_air() else 1.0
	long_v = lerpf(long_v, speed, (1.0 - exp(-long_response * delta)) * air_k)

	# الانزلاق الجانبي المطلوب = زاوية التفحيط (اللف يمين => الانزلاق ناحية اليسار)
	var lat_target := 0.0
	if drift_amount > 0.0 and confirmed_dir != 0:
		lat_target = -float(confirmed_dir) * absf(long_v) * tan(deg_to_rad(drift_angle)) * drift_amount

	var follow := brake_grip if braking else normal_grip
	follow = lerpf(follow, drift_follow, drift_amount) * surface_grip * _landing_grip() * air_k
	lat_v = lerpf(lat_v, lat_target, 1.0 - exp(-follow * delta))

	# حماية: ممنوع الانزلاق يعدي أقصى زاوية (عشان العربية ما تلفش حوالين نفسها)
	if not braking:
		var total := sqrt(long_v * long_v + lat_v * lat_v)
		var max_lat := total * sin(deg_to_rad(max_slip_angle))
		if absf(lat_v) > max_lat:
			lat_v = signf(lat_v) * max_lat
			long_v = sqrt(maxf(total * total - lat_v * lat_v, 0.0)) * (1.0 if long_v >= 0.0 else -1.0)

	# احتكاك الانزلاق: العربية بتفقد سرعة وهي بتنزلق جنب وهي مفصولة
	if not engine_on:
		speed = move_toward(speed, 0.0, absf(lat_v) * slide_scrub * delta)

	v_t = fwd * long_v + right * lat_v

	if on_floor:
		# ماشية على الأرض: السرعة موازية للسطح + ضغطة خفيفة عليه عشان تفضل ملزوقة
		velocity = v_t - n * floor_stick
	else:
		# في الهواء (بعد قفزة من حافة مثلا): جاذبية فقط
		velocity = v_t + v_n + Vector3(0.0, -gravity * delta, 0.0)

	var vy_before := velocity.y
	move_and_slide()

	var now_grounded := is_on_floor()
	if now_grounded:
		if _air_time > air_grace:
			_on_landed(maxf(-vy_before, 0.0))
		_air_time = 0.0
	else:
		_air_time += delta
	_grounded = now_grounded

	forward_speed = velocity.dot(fwd)

	# حيطة حقيقية بس (عمودية ومواجهة لاتجاه الحركة). الطلعات والنزلات مش حيطان.
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var cn := c.get_normal()
		var move_dir := fwd_h * signf(speed)
		if cn.y < 0.3 and cn.dot(move_dir) < -0.5:
			if not _try_step_up(move_dir):
				speed = lerpf(speed, forward_speed, 0.3)
			break


# ---------------- الطبيعة: الميل والأسطح ----------------
func _compute_slope_accel() -> float:
	if not is_on_floor():
		return 0.0
	var n := get_floor_normal()
	var g := Vector3.DOWN * gravity
	var g_slope := g - n * g.dot(n)               # مركّبة الجاذبية الموازية للأرض
	return g_slope.dot(get_forward()) * slope_influence   # موجب = نزلة قدام، سالب = طلعة


func _update_surface() -> void:
	if not is_on_floor():
		return
	var checked := false
	var found := ""
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.5:
			continue
		checked = true
		var col := c.get_collider()
		if col is Node:
			var node: Node = col
			if node.has_meta("surface") and SURFACES.has(str(node.get_meta("surface"))):
				found = str(node.get_meta("surface"))
			else:
				for key in SURFACES:
					if node.is_in_group(str(key)):
						found = str(key)
	if not checked:
		return
	if found == "":
		found = "asphalt"
	if found != surface_name:
		surface_name = found
		var d: Dictionary = SURFACES[found]
		surface_rolling = float(d["rolling"])
		surface_grip = float(d["grip"])
		surface_top = float(d["top"])
		surface_changed.emit(found)


# ---------------- التعليق (Suspension) والهبوط ----------------
func _dyn_lower() -> float:
	# مجموع نزول الهيكل الديناميكي (سرعة + ارتداد + طلوع حجر) محدود بحدود حركة الكفرات
	return clampf(_squat - _bounce_pos + _step_offset, -0.05, body_dyn_limit)


func _in_air() -> bool:
	return _air_time > air_grace


func _update_dynamics(delta: float) -> void:
	var dt := maxf(delta, 0.0001)
	var grounded_k := 0.0 if _in_air() else 1.0

	# التسارع الطولي من تغيّر السرعة الفعلية (بيحس بالفرملة والتسارع)
	var a := (forward_speed - _prev_forward_speed) / dt
	_prev_forward_speed = forward_speed
	_a_long = lerpf(_a_long, a, 1.0 - exp(-14.0 * delta))

	# التسارع الجانبي من معدل الدوران × السرعة (موجب = لف يمين)
	var fwd_h := get_forward()
	var yaw := atan2(fwd_h.x, fwd_h.z)
	var dyaw := wrapf(yaw - _prev_yaw, -PI, PI)
	_prev_yaw = yaw
	var a_lat := (-dyaw / dt) * forward_speed
	_a_lat = lerpf(_a_lat, a_lat, 1.0 - exp(-10.0 * delta))

	_a_long_n = clampf(_a_long / accel_norm, -1.5, 1.5) * grounded_k
	_a_lat_n = clampf(_a_lat / lat_norm, -1.5, 1.5) * (1.0 + drift_amount * 0.8) * grounded_k

	# الهيكل على نابض: نغزة سريعة عند الفرملة وارتداد خفيف (موجب = المقدمة لفوق)
	var pitch_t := _a_long_n * pitch_gain
	_pitch_vel += (body_spring * (pitch_t - _pitch_pos) - body_damper * _pitch_vel) * delta
	_pitch_pos += _pitch_vel * delta

	# ميل الهيكل ناحية الخارج وقت اللف والتفحيط
	var roll_t := -_a_lat_n * roll_gain
	_roll_vel += (body_spring * (roll_t - _roll_pos) - body_damper * _roll_vel) * delta
	_roll_pos += _roll_vel * delta


func _update_suspension(delta: float) -> void:
	if _wheels.is_empty():
		return

	var space := get_world_3d().direct_space_state
	var air := _in_air()
	var calibrate := _grounded and get_floor_normal().y > 0.99
	var still := calibrate and absf(forward_speed) < 0.3 and absf(_bounce_pos) < 0.01 and _step_offset < 0.01
	var all_hit := true
	var known := _dyn_lower()                           # نزول الهيكل المقصود (سرعة / ارتداد / طلوع حجر)
	var excess_sum := 0.0
	var excess_n := 0

	for w in _wheels:
		var node: Node3D = w["node"]
		var parent := node.get_parent() as Node3D
		var origin: Vector3 = w["origin"]
		var anchor: Vector3
		var down := Vector3.DOWN
		if parent != null:
			# الشعاع بيطلع من مكان الكفر على الهيكل نفسه وبيتجه لتحت بمحور الهيكل،
			# فالطلعة والنزلة ما بتتحسبش مسافة زيادة (يعني ما بيتفتحش الكفر)
			anchor = parent.global_transform * origin
			down = -parent.global_transform.basis.y.normalized()
		else:
			var rl: Vector3 = w["rest_local"]
			anchor = global_transform * rl

		var from := anchor - down * susp_ray_up
		var rest: float = w["rest_dist"]
		var reach := susp_ray_up + maxf(rest, wheel_radius) + susp_max_droop
		var query := PhysicsRayQueryParameters3D.create(from, from + down * reach)
		query.exclude = [get_rid()]
		var result := space.intersect_ray(query)

		var target := -susp_max_droop          # مفيش أرض تحت الكفر: يتمدد لتحت
		if result.is_empty():
			w["hit"] = false
			all_hit = false
		else:
			var point: Vector3 = result["position"]
			var dist := from.distance_to(point) - susp_ray_up   # المسافة بين الكفر والأرض
			w["hit"] = true
			w["point"] = point
			if rest < 0.0 and calibrate:
				rest = dist
				w["rest_dist"] = dist
			elif still and rest >= 0.0:
				rest = lerpf(rest, dist, 0.1)       # تصحيح تلقائي لوضع الكفر الطبيعي وهي واقفة
				w["rest_dist"] = rest
			if rest >= 0.0:
				# انتقال الحمل: الفرملة تنزّل المقدمة، والتسارع ينزّل المؤخرة، واللف ينزّل الجنب الخارجي
				var transfer := 0.0
				if not air:
					transfer = -_a_long_n * float(w["fs"]) * susp_long_transfer \
						- float(w["ss"]) * _a_lat_n * susp_lat_transfer
				target = clampf(rest - dist - known + transfer, -susp_max_droop, susp_max_compress)
				excess_sum += dist - rest + known
				excess_n += 1
			else:
				target = 0.0

		# نابض + مخمّد لكل كفر لوحده
		var pos: float = w["pos"]
		var vel: float = w["vel"]
		vel += (susp_spring * (target - pos) - susp_damper * vel) * delta
		pos += vel * delta
		if pos > susp_max_compress:
			pos = susp_max_compress
			vel = minf(vel, 0.0)
		elif pos < -susp_max_droop:
			pos = -susp_max_droop
			vel = maxf(vel, 0.0)
		w["pos"] = pos
		w["vel"] = vel

	# على الطلعات الهيكل بينزل شوية عشان الكفرات تفضل لامسة الأرض بدل ما تتفتح
	if air:
		_body_drop = lerpf(_body_drop, 0.0, 1.0 - exp(-6.0 * delta))
	elif still:
		_body_drop = lerpf(_body_drop, 0.0, 0.1)
	elif excess_n >= 3:
		var mean_excess := excess_sum / float(excess_n)
		_body_drop = clampf(_body_drop + mean_excess * (1.0 - exp(-8.0 * delta)), 0.0, 0.6)

	# ميل الأرض تحت العربية من نقاط تلامس الكفرات الأربعة
	if air:
		_ground_up = Vector3.UP
	elif _grounded:
		var up := get_floor_normal()
		if _wheels.size() == 4 and all_hit:
			var d1: Vector3 = Vector3(_wheels[0]["point"]) - Vector3(_wheels[3]["point"])
			var d2: Vector3 = Vector3(_wheels[1]["point"]) - Vector3(_wheels[2]["point"])
			var nn := d1.cross(d2)
			if nn.length() > 0.001:
				nn = nn.normalized()
				if nn.y < 0.0:
					nn = -nn
				if nn.angle_to(Vector3.UP) < deg_to_rad(40.0):
					up = nn
		_ground_up = up


func _on_landed(impact: float) -> void:
	landed.emit(impact)

	# الكفرات تنضغط لفوق عند الهبوط وبعدين ترتد
	for w in _wheels:
		w["vel"] = float(w["vel"]) + clampf(impact * susp_land_kick, 0.0, 1.0)
	_bounce_vel -= impact * 0.05

	# هبوط قوي = العربية تفقد التوازن وتترنح لفترة بسيطة
	if impact >= landing_min_impact:
		var k := clampf(impact / 15.0, 0.4, 1.5)
		_landing_total = landing_slip_time * k
		_landing_timer = _landing_total
		_auto_drift_timer = landing_drift_time
		var dir := signf(steer_value)
		if absf(steer_value) < 0.2:
			dir = 1.0 if randf() < 0.5 else -1.0
		_wobble_vel = -dir * landing_wobble * k


func _landing_grip() -> float:
	if _landing_timer <= 0.0 or _landing_total <= 0.0:
		return 1.0
	var t := _landing_timer / _landing_total          # بيقل من 1 لـ 0
	return lerpf(1.0, landing_grip_min, smoothstep(0.0, 1.0, t))


func _try_step_up(move_dir: Vector3) -> bool:
	# حجر أو حافة قصيرة قدام العربية: تطلع فوقها بنعومة بدل ما توقف (وبدون ما تتحسب نطة)
	if step_height <= 0.0 or _step_cooldown > 0.0 or not _grounded or absf(speed) < 2.0:
		return false
	var from := global_transform
	from.origin.y += step_height
	if test_move(from, move_dir * 0.6):
		return false                                   # أعلى من اللي تقدر تطلعه: حيطة حقيقية
	global_position.y += step_height
	velocity = move_dir * absf(speed)
	_step_offset = step_height                         # الشكل بيطلع تدريجي مش قفزة
	_step_cooldown = 0.12
	return true


# ---------------- الشكل ----------------
func _update_visuals(delta: float) -> void:
	_update_body(delta)
	_update_wheels(delta)


func _update_body(delta: float) -> void:
	if body == null:
		return

	var fwd_h := get_forward()
	var right := fwd_h.cross(Vector3.UP)
	var air := _in_air()

	# اتجاه "فوق" المطلوب للهيكل: ماشي مع الأرض، أو مع مسار القفزة في الهواء
	var target_up := _ground_up
	var follow := body_tilt_follow
	if air:
		var hs := Vector2(velocity.x, velocity.z).length()
		var air_pitch := clampf(atan2(velocity.y, maxf(hs, 1.0)), -0.7, 0.7) * air_pitch_factor
		target_up = Vector3.UP.rotated(right, air_pitch)
		follow = body_tilt_follow * 0.4

	# نغزة الفرملة / رفعة التسارع + ميل اللف
	target_up = target_up.rotated(right, _pitch_pos).rotated(fwd_h, _roll_pos)

	_tilt_up = _tilt_up.slerp(target_up.normalized(), 1.0 - exp(-follow * delta)).normalized()
	var local_up := (global_transform.basis.inverse() * _tilt_up).normalized()
	var tilt := Quaternion(Vector3.UP, local_up)
	# هزة المحرك (تشغيل / إطفاء)
	_eng_shake = move_toward(_eng_shake, 0.0, delta / maxf(engine_shake_time, 0.05))
	var shake_off := Vector3.ZERO
	var shake_roll := 0.0
	if engine_shake_enabled and _eng_shake > 0.0:
		_eng_shake_t += delta * _eng_shake_freq
		var amp := _eng_shake * _eng_shake
		shake_off = Vector3(
			sin(_eng_shake_t) * 0.6,
			sin(_eng_shake_t * 1.37 + 1.0),
			sin(_eng_shake_t * 0.83 + 2.0) * 0.5) * (amp * engine_shake_amount)
		shake_roll = sin(_eng_shake_t * 1.11) * amp * engine_shake_roll

	body.transform.basis = Basis(tilt) * Basis(Vector3(0.0, 0.0, 1.0), shake_roll) * _body_base

	# العربية بتنزل كل ما زادت السرعة، وبترفع لما تبطّئ
	var ratio := clampf(absf(forward_speed) / max_speed, 0.0, 1.3)
	_squat = lerpf(_squat, ratio * speed_squat, 1.0 - exp(-3.0 * delta))
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-10.0 * delta))

	# ارتداد الهيكل عند الهبوط
	_bounce_vel += (-90.0 * _bounce_pos - 9.0 * _bounce_vel) * delta
	_bounce_pos += _bounce_vel * delta

	body.transform.origin = _body_base_origin + Vector3(0.0, -_dyn_lower() - _body_drop, 0.0) + shake_off


func _update_wheels(delta: float) -> void:
	if _wheels.is_empty():
		return

	var front_factor := lerpf(1.0, -drift_countersteer, drift_amount)
	var target_front := -steer_value * steer_sign * deg_to_rad(front_steer_angle) * front_factor
	var target_rear := steer_value * steer_sign * deg_to_rad(rear_steer_angle)

	var k := minf(1.0, wheel_steer_smooth * delta)
	_front_yaw = lerpf(_front_yaw, target_front, k)
	_rear_yaw = lerpf(_rear_yaw, target_rear, k)

	var dir := 1.0 if invert_direction else -1.0
	_wheel_spin = fposmod(_wheel_spin + dir * wheel_spin_sign * (forward_speed / wheel_radius) * delta, TAU)

	for w in _wheels:
		var yaw: float = _front_yaw if w["front"] else _rear_yaw
		var node: Node3D = w["node"]
		node.transform.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _wheel_spin) * w["base"]
		var origin: Vector3 = w["origin"]
		var travel := float(w["pos"]) if wheel_suspension else 0.0
		var off := Vector3(0.0, travel, 0.0)
		var holder := node.get_parent() as Node3D
		if holder != null:
			# الإزاحة بالمتر الحقيقي حتى لو الـ Body مكبّر أو مصغّر
			var hb := holder.global_transform.basis
			off = hb.inverse() * (hb.y.normalized() * travel)
		node.transform.origin = origin + off
