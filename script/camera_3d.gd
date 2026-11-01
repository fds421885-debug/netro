extends Camera3D

@export var car: CharacterBody3D          # اسحب العربية هنا
@export var distance := 7.0               # البعد خلف العربية
@export var height := 3.0                 # الارتفاع
@export var look_height := 1.0            # نقطة النظر فوق العربية
@export var position_smooth := 6.0
@export var rotation_smooth := 4.0
@export_range(0.0, 1.0) var velocity_follow := 0.35   # تتبع اتجاه الحركة (يبين التفحيط)
@export var base_fov := 70.0
@export var speed_fov := 15.0             # زيادة الزاوية مع السرعة

var _dir: Vector3 = Vector3.FORWARD


func _ready() -> void:
	top_level = true
	if car == null:
		return
	var f: Vector3 = car.call("get_forward")
	f.y = 0.0
	_dir = f.normalized()
	global_position = car.global_position - _dir * distance + Vector3.UP * height
	look_at(car.global_position + Vector3.UP * look_height, Vector3.UP)


func _physics_process(delta: float) -> void:
	if car == null:
		return

	var car_speed: float = car.get("speed")
	var car_max_speed: float = car.get("max_speed")

	var fwd: Vector3 = car.call("get_forward")
	fwd.y = 0.0
	fwd = fwd.normalized()

	var target: Vector3 = fwd
	var vel: Vector3 = Vector3(car.velocity.x, 0.0, car.velocity.z)
	if car_speed > 3.0 and vel.length() > 3.0:
		target = fwd.lerp(vel.normalized(), velocity_follow).normalized()

	_dir = _dir.lerp(target, 1.0 - exp(-rotation_smooth * delta))
	if _dir.length() < 0.01:
		_dir = target
	_dir = _dir.normalized()

	var desired: Vector3 = car.global_position - _dir * distance + Vector3.UP * height
	global_position = global_position.lerp(desired, 1.0 - exp(-position_smooth * delta))
	look_at(car.global_position + Vector3.UP * look_height, Vector3.UP)

	var ratio: float = clampf(absf(car_speed) / maxf(car_max_speed, 0.001), 0.0, 1.0)
	fov = lerpf(fov, base_fov + speed_fov * ratio, 0.08)
