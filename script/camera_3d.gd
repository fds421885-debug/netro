extends Camera3D

@export var car: CharacterBody3D          # اسحب العربية هنا
@export var distance := 6.0               # البعد خلف العربية
@export var height := 2.6                 # الارتفاع
@export var look_height := 0.8            # نقطة النظر فوق العربية
@export var look_ahead := 3.0             # النظر قدام العربية شوية (يخليها تظهر أحسن في اللفات)
@export var position_smooth := 10.0
@export var vertical_smooth := 5.0        # نعومة الحركة الرأسية (تمنع ارتجاج الكاميرا في القفز والطلعات)
@export var rotation_smooth := 7.0
@export var velocity_smooth := 4.0         # نعومة تتبّع اتجاه الحركة (بتمنع تلويح الكاميرا لما العربية تحتك بالحيطة)
@export_range(0.0, 1.0) var normal_velocity_follow := 0.1   # تتبع اتجاه الحركة في القيادة العادية
@export_range(0.0, 1.0) var drift_velocity_follow := 0.5    # تتبعه وقت التفحيط (يبين جنب العربية)
@export var base_fov := 70.0
@export var speed_fov := 15.0             # زيادة الزاوية مع السرعة
@export var shake_strength := 0.15        # قوة اهتزاز الكاميرا عند الهبوط (0 = إلغاء)
@export var engine_cam_shake := 0.35      # اهتزاز خفيف للكاميرا عند تشغيل وإطفاء المحرك (0 = إلغاء)

var _dir: Vector3 = Vector3.FORWARD
var _vel_dir: Vector3 = Vector3.FORWARD
var _shake: float = 0.0
var _shake_t: float = 0.0


func _ready() -> void:
	top_level = true
	if car == null:
		return
	if car.has_signal("landed"):
		car.connect("landed", _on_car_landed)
	if car.has_signal("engine_changed"):
		car.connect("engine_changed", _on_engine_changed)
	var f: Vector3 = car.call("get_forward")
	f.y = 0.0
	_dir = f.normalized()
	_vel_dir = _dir
	global_position = car.global_position - _dir * distance + Vector3.UP * height
	look_at(car.global_position + Vector3.UP * look_height, Vector3.UP)


func _physics_process(delta: float) -> void:
	if car == null:
		return

	var car_speed: float = car.get("speed")
	var car_max_speed: float = car.get("max_speed")
	var car_drift: float = car.get("drift_amount")

	var fwd: Vector3 = car.call("get_forward")
	fwd.y = 0.0
	fwd = fwd.normalized()

	var target: Vector3 = fwd
	var vel: Vector3 = Vector3(car.velocity.x, 0.0, car.velocity.z)
	var vel_goal: Vector3 = fwd
	if car_speed > 3.0 and vel.length() > 3.0:
		vel_goal = vel.normalized()
	# اتجاه الحركة بيتفلتر الأول، فأي ارتطام أو انزلاق على الحيطة ما بيلوّحش الكاميرا فجأة
	_vel_dir = _vel_dir.lerp(vel_goal, 1.0 - exp(-velocity_smooth * delta))
	if _vel_dir.length() < 0.01:
		_vel_dir = vel_goal
	_vel_dir = _vel_dir.normalized()
	if car_speed > 3.0 and vel.length() > 3.0:
		var follow: float = lerpf(normal_velocity_follow, drift_velocity_follow, car_drift)
		target = fwd.lerp(_vel_dir, follow).normalized()

	_dir = _dir.lerp(target, 1.0 - exp(-rotation_smooth * delta))
	if _dir.length() < 0.01:
		_dir = target
	_dir = _dir.normalized()

	var desired: Vector3 = car.global_position - _dir * distance + Vector3.UP * height
	var t: float = 1.0 - exp(-position_smooth * delta)
	var ty: float = 1.0 - exp(-vertical_smooth * delta)
	global_position = Vector3(
		lerpf(global_position.x, desired.x, t),
		lerpf(global_position.y, desired.y, ty),
		lerpf(global_position.z, desired.z, t))
	look_at(car.global_position + Vector3.UP * look_height + _dir * look_ahead, Vector3.UP)

	var ratio: float = clampf(absf(car_speed) / maxf(car_max_speed, 0.001), 0.0, 1.3)
	fov = lerpf(fov, base_fov + speed_fov * ratio, 0.08)

	# اهتزاز عند الهبوط
	_shake = move_toward(_shake, 0.0, 1.4 * delta)
	_shake_t += delta * 26.0
	var amp: float = _shake * _shake * shake_strength
	v_offset = sin(_shake_t) * amp
	h_offset = sin(_shake_t * 0.73 + 1.3) * amp * 0.6


func _on_car_landed(impact: float) -> void:
	_shake = maxf(_shake, clampf(impact / 20.0, 0.0, 1.0))


func _on_engine_changed(_is_on: bool) -> void:
	_shake = maxf(_shake, engine_cam_shake)
