extends CharacterBody3D

signal drift_changed(is_drifting: bool)
signal engine_changed(is_on: bool)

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
@export var auto_start := true           # المحرك شغال من البداية. اقفله لو عايز ضغطتين للتشغيل
@export var use_keyboard := true         # A/D أو الأسهم
@export var use_mouse := true
@export var steer_sign := 1.0
@export var invert_direction := true     # true = وش الموديل ناحية +Z

# ---------------- السرعة ----------------
@export_group("Speed")
@export var max_speed := 40.0
@export var max_reverse_speed := 12.0
@export var acceleration := 16.0         # التسارع الابتدائي (بيقل كلما زادت السرعة)
@export var brake_decel := 35.0
@export var reverse_accel := 10.0
@export var stop_pause := 0.25
@export var long_response := 10.0        # سرعة لحاق الحركة الفعلية بالسرعة المطلوبة

@export_group("Coasting")
@export var coast_rolling := 1.5         # مقاومة الدحرجة (م/ث²)
@export var coast_drag := 0.003          # مقاومة الهواء (بتزيد مع السرعة)

# ---------------- اللف ----------------
@export_group("Steering")
@export var turn_speed := 1.8
@export var high_speed_turn := 0.65      # نسبة اللف عند أقصى سرعة (للثبات)
@export var drift_turn_mult := 1.4
@export var min_speed_for_turn := 3.0
@export var steer_in_rate := 5.0         # سرعة دخول التوجيه
@export var steer_out_rate := 8.0        # سرعة رجوعه للمنتصف
@export var arcade_reverse_steer := false # true = اللف في الرجوع زي القدام (نظام أركيد)

# ---------------- الجريب والتفحيط ----------------
@export_group("Grip & Drift")
@export var normal_grip := 12.0
@export var drift_grip := 1.8
@export var drift_min_speed := 14.0      # أقل سرعة مسموح عندها يبدأ التفحيط
@export var drift_in_rate := 4.0         # سرعة الدخول في التفحيط
@export var drift_out_rate := 2.5        # سرعة الخروج منه
@export var drift_speed_loss := 5.0
@export var drift_min_speed_ratio := 0.55
@export var drift_kick := 0.08           # دفعة جانبية عند بداية التفحيط

# ---------------- اللمس ----------------
@export_group("Input")
@export var double_tap_time := 0.3       # الفاصل بين الضغطتين
@export var tap_max_hold := 0.2          # أقصى مدة للضغطة عشان تتحسب Tap
@export var brake_hold_time := 0.35
@export var single_confirm_time := 0.08

@export_group("Physics")
@export var gravity := 30.0

# ---------------- متغيرات داخلية ----------------
const MOUSE_ID := -1000

var engine_on := false
var speed := 0.0                  # السرعة المطلوبة (سالب = لورا)
var forward_speed := 0.0          # السرعة الفعلية على محور العربية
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
var drift_amount := 0.0           # 0..1
var drifting := false
var steer_value := 0.0            # -1..1 (موجب = يمين) بعد التنعيم

var _wheels: Array = []
var _wheel_spin := 0.0
var _front_yaw := 0.0
var _rear_yaw := 0.0


func _ready() -> void:
	_setup_wheels()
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
			_wheels.append({"node": node, "base": node.transform.basis, "front": item[1]})


func get_forward() -> Vector3:
	return global_transform.basis.z if invert_direction else -global_transform.basis.z


# =====================================================
#  المحرك
# =====================================================
func _set_engine(on: bool) -> void:
	engine_on = on
	reverse_mode = false
	stop_timer = 0.0
	state = State.DRIVE if on else State.OFF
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
	# Tap = ضغطة قصيرة وهو الإصبع الوحيد على الشاشة
	if touches.is_empty() and held <= int(tap_max_hold * 1000.0):
		_register_tap(now)


func _register_tap(now: int) -> void:
	if now - last_tap_msec <= int(double_tap_time * 1000.0):
		_set_engine(not engine_on)     # ضغطتين = شغّل / اطفي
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
	_read_input(delta)
	_update_speed(delta)
	_update_drift(delta)
	_update_steering(delta)
	_update_velocity(delta)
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
		if single_time >= single_confirm_time:
			confirmed_dir = single_dir
		both_time = 0.0
	elif both:
		both_time += delta
	else:
		single_dir = 0
		single_time = 0.0
		confirmed_dir = 0
		both_time = 0.0
		# رفع كل الأصابع = الخروج من الرجوع لورا
		if reverse_mode:
			reverse_mode = false
			state = State.DRIVE if engine_on else State.OFF

	braking = both and both_time >= brake_hold_time
	drift_requested = both and (confirmed_dir != 0 or braking)


# ---------------- السرعة ----------------
func _update_speed(delta: float) -> void:
	# 1) وضع الرجوع لورا (ثابت لحد رفع الأصابع)
	if reverse_mode:
		var rate := reverse_accel if speed <= 0.0 else brake_decel
		speed = move_toward(speed, -max_reverse_speed, rate * delta)
		return

	# 2) فرملة
	if braking:
		if speed > 0.1:
			state = State.BRAKE
			stop_timer = 0.0
			speed = move_toward(speed, 0.0, brake_decel * delta)
		elif engine_on:
			speed = 0.0
			stop_timer += delta
			if stop_timer >= stop_pause:
				reverse_mode = true
				state = State.REVERSE
		else:
			speed = move_toward(speed, 0.0, brake_decel * delta)   # المحرك مطفي: وقوف فقط
		return

	stop_timer = 0.0

	# 3) محرك مطفي: دحرجة طبيعية
	if not engine_on:
		var drag := coast_rolling + coast_drag * speed * speed
		speed = move_toward(speed, 0.0, drag * delta)
		return

	# 4) محرك شغال: تسارع تلقائي
	state = State.DRIVE
	if speed < 0.0:
		speed = move_toward(speed, max_speed, brake_decel * delta)   # كانت راجعة: وقّف الأول
	elif drifting:
		var floor_speed := max_speed * drift_min_speed_ratio
		if speed > floor_speed:
			speed = move_toward(speed, floor_speed, drift_speed_loss * delta)
	else:
		var ratio := clampf(speed / max_speed, 0.0, 1.0)
		var a := acceleration * maxf(1.0 - ratio * ratio, 0.08)      # التسارع بيقل مع السرعة
		speed = move_toward(speed, max_speed, a * delta)


# ---------------- التفحيط ----------------
func _update_drift(delta: float) -> void:
	var min_s := drift_min_speed * (0.6 if drifting else 1.0)
	var can := drift_requested and speed > min_s and not reverse_mode
	var target := 1.0 if can else 0.0
	var rate := drift_in_rate if target > drift_amount else drift_out_rate
	drift_amount = move_toward(drift_amount, target, rate * delta)

	var now := drift_amount > 0.25
	if now != drifting:
		drifting = now
		if drifting and confirmed_dir != 0:
			# دفعة جانبية للخارج (الذيل بيطلع)
			var right := get_forward().cross(Vector3.UP)
			velocity += -right * float(confirmed_dir) * speed * drift_kick
		drift_changed.emit(drifting)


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

	var speed_factor := clampf(absf(speed) / min_speed_for_turn, 0.0, 1.0)
	var ratio := clampf(absf(speed) / max_speed, 0.0, 1.0)
	var rate_turn := turn_speed * lerpf(1.0, high_speed_turn, ratio)
	rate_turn *= lerpf(1.0, drift_turn_mult, drift_amount)

	var dir_sign := signf(speed)
	if arcade_reverse_steer and speed < 0.0:
		dir_sign = 1.0

	rotate_y(-steer_value * steer_sign * rate_turn * speed_factor * dir_sign * delta)


# ---------------- الحركة الفعلية ----------------
func _update_velocity(delta: float) -> void:
	var fwd := get_forward()
	var h := Vector3(velocity.x, 0.0, velocity.z)

	var long_v := h.dot(fwd)                 # الجزء الأمامي من الحركة
	var lat := h - fwd * long_v              # الجزء الجانبي (الانزلاق)

	long_v = lerpf(long_v, speed, 1.0 - exp(-long_response * delta))

	var grip := lerpf(normal_grip, drift_grip, drift_amount)
	if braking:
		grip = minf(grip, lerpf(normal_grip, drift_grip, 0.5))   # الفرملة بتخفف الجريب شوية
	lat *= exp(-grip * delta)

	h = fwd * long_v + lat

	var vy := velocity.y
	if is_on_floor():
		vy = 0.0
	else:
		vy -= gravity * delta

	velocity = Vector3(h.x, vy, h.z)
	move_and_slide()

	forward_speed = Vector3(velocity.x, 0.0, velocity.z).dot(fwd)
	if is_on_wall():
		speed = lerpf(speed, forward_speed, 0.3)


# ---------------- الشكل ----------------
func _update_visuals(delta: float) -> void:
	_update_body_roll(delta)
	_update_wheels(delta)


func _update_body_roll(delta: float) -> void:
	if body == null:
		return
	var ratio := clampf(absf(speed) / max_speed, 0.0, 1.0)
	var roll_target := -steer_value * steer_sign * 0.07 * ratio * (1.0 + drift_amount)
	body.rotation.z = lerpf(body.rotation.z, roll_target, 8.0 * delta)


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
