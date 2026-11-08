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
@export var wheel_radius := 0.3          # نصف قطر الكفر (بيتحسب تلقائي من موديل الكفر لو auto_wheel_radius شغال)
@export var auto_wheel_radius := true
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
# (floor_snap و floor_stick اتشالوا: العربية دلوقتي بتلزق بالأرض عن طريق أشعة الكفرات، شوف ride_stick)
@export var max_climb_angle := 55.0       # أقصى ميل تعتبره الكفرات أرض (بالدرجات)، أكتر منه يعتبر حيطة

@export_group("Bot")
@export var is_bot := false              # لو شغال: العربية بتتحكم فيها بوت (BotDriver) بدل اللمس والكيبورد. باقي الفيزياء نفس اللاعب بالظبط
@export_enum("سهل جدا", "سهل", "متوسط", "محترف", "أسطوري") var bot_difficulty := 2   # مستوى البوت (بيشتغل لو is_bot)
@export var bot_active := true           # البوت شغّال
@export var bot_start_delay := 0.0       # ثواني ينتظرها البوت قبل ما يتحرك
@export var bot_debug_draw := false      # يرسم مسار البوت (للتجربة)
@export var bot_allow_drift := true      # يسمح للبوت بالتفحيط (حسب المستوى)
@export_range(0.0, 0.3, 0.005) var legend_speed_gap := 0.03   # في المستوى الأسطوري بس: البوت أبطأ من اللاعب بالنسبة دي (0.03 = 3%) عشان اللاعب يقدر يلحقه ويعدّيه. 0 = نفس السرعة بالظبط
@export var bot_full_speed := true        # البوت بسرعة اللاعب القصوى بالظبط (المستوى بيفرق في اللفات والأخطاء والتفحيط). اقفله لو عايز المستويات الأبطأ تمشي أبطأ
@export var cars_collide := false        # false: العربيات تعدّي من بعض (مفيش تكدّس ولا تعليق ولا نفخ). true: تتصادم
@export var bot_cap_decel := 18.0        # سرعة تهدئة البوت لما يطلع من سرعة اللفة (م/ث²)

@export_group("Car Contact")
@export var car_bumps := true            # لو عربيتين خبطوا في بعض: خبطة حقيقية (واحدة بتبطأ والتانية بتنزلق) بدل ما يعدّوا من بعض كأنهم أشباح
@export_range(0.0, 2.0, 0.1) var bump_strength := 1.0
@export_range(0.0, 1.0, 0.05) var player_assist := 0.5   # مساعد اللاعب في المنعطفات والتفحيط (بيعرف الدورة من خط المسار وبيهدّي اللف). 0 = مقفول

@export_group("Auto Collider")
@export var auto_collider := true        # يعمل كوليدر على شكل الموديل بالظبط وقت التشغيل (Convex Hull من المجسم)
@export var collider_include_wheels := true   # يدخل الكفرات في الشكل عشان ما تدخلش في الحيطان
@export var collider_clearance := 0.3    # أقل ارتفاع لقاع الكوليدر فوق الأرض (م). المطبات والحواف الأقل منه الكفرات بتعدّيها والهيكل ما بيلمسهاش
@export_range(0.0, 70.0, 1.0) var collider_approach_angle := 30.0   # قاع المقدمة والمؤخرة بيطلع بالزاوية دي (زي زاوية الاقتراب في العربيات) عشان ما يخبطش في بداية الطلعات
@export var collider_disable_legacy := true   # يقفل أي CollisionShape3D قديم موجود على العربية (زي الكابسول)
@export var show_collider := false       # يرسم الكوليدر بخطوط حمرا عشان تتأكد إنه مظبوط على الموديل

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

@export var wheel_samples := 3           # عدد أشعة كل كفر. أكتر من واحد = الكفر يعدّي فوق المطبات الصغيرة والشقوق زي كفر حقيقي (1 = شعاع واحد)
@export var ride_follow := 30.0          # سرعة تتبّع الهيكل لارتفاع الأرض (بعد ما الكفرات تمتص المطبة)
@export var ride_look_ahead := 0.025     # بالثواني: الأرض بتتقاس قدام العربية بالمسافة دي عشان الهيكل ما يتأخرش عن بداية الطلعات (0 = إلغاء)
@export var ride_deadband := 0.04        # المطبات الأقل من كده (م) الكفرات بتمتصها والهيكل نفسه ما بيتحركش
@export var ride_max_speed := 15.0        # أقصى سرعة رأسية لتصحيح الارتفاع (م/ث)
@export var ride_stick := 0.25           # مسافة إضافية تحت الكفر تفضل العربية ملزوقة فيها (على القمم والنزلات)
@export var min_grounded_wheels := 2     # أقل عدد كفرات لامسة عشان تتحسب العربية على الأرض
@export var ground_normal_smooth := 40.0 # سرعة تتبّع ميل الأرض (الشكل بيتنعّم لوحده بعدها في body_tilt_follow)
@export var wall_slide_assist := true    # العربية تنزلق على الحيطة بنعومة بدل ما تخبط فيها كل فريم
@export var wall_push := 0.8             # دفعة خفيفة بعيد عن الحيطة (م/ث) بتقطع الاحتكاك المستمر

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
var _ground_n := Vector3.UP             # ميل الأرض تحت العربية (من أشعة الكفرات، ناعم)
var _ride_y := 0.0                      # ارتفاع الأرض المطلوب لأصل العربية
var _probe_grounded := false
var _probe_hits := 0
var _probe_colliders: Array = []
var _wall_normal := Vector3.ZERO
var _wall_time := 0.0
var _collider_node: CollisionShape3D
var bot_left := false                   # بيتحدد من BotDriver لو is_bot
var bot_speed_cap := 0.0                # سقف سرعة من BotDriver (0 = من غير سقف)
var bot_accel_floor := 0.08             # أقل نسبة تسارع قرب السقف (البوت بيرفعها وهو بيلحق اللاعب)
var bot_speed_mult := 1.0               # مضاعف سقف السرعة (للبوت لما يلحق اللاعب)
var assist_yaw := 0.0                   # تعديل لف من مساعد اللاعب (راد/ث، + = يمين)
var _bump_cd := {}
var bot_right := false
var _ray_exclude: Array[RID] = []       # أشعة الكفرات ما بتشوفش العربيات التانية
var _exclude_timer := 0.0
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
	# الكفرات هي اللي بتمسك الأرض (أشعة)، والكوليدر بتاع الهيكل بيحمي من الحيطان بس، فالحركة "عائمة"
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("race_car")
	if not is_bot and player_assist > 0.0:
		var assist_script = load("res://script/player_assist.gd")
		if assist_script != null:
			var an := Node.new()
			an.name = "PlayerAssist"
			an.set_script(assist_script)
			add_child(an)
	if not cars_collide:
		# العربيات على طبقة خاصة ومش بتصطدم ببعض، لكن بتصطدم بالمضمار والجدران
		collision_layer = 2
		collision_mask = 0xFFFFFFFF & ~2
	_refresh_ray_exclude()
	_setup_wheels()
	_detect_wheel_radius()
	_build_auto_collider()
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
				"hit": false,
				"point": Vector3.ZERO,
				"contact_y": 0.0,
				"normal": Vector3.UP,
			})


func get_forward() -> Vector3:
	return global_transform.basis.z if invert_direction else -global_transform.basis.z


func is_grounded() -> bool:
	return _grounded


# =====================================================
#  خبط العربيات في بعض: فصل الأجسام + تبادل زخم + دوران وانزلاق (من غير ما يتحشروا)
# =====================================================
func _check_car_bumps(delta: float) -> void:
	if not car_bumps:
		return

	for k in _bump_cd.keys():
		_bump_cd[k] = float(_bump_cd[k]) - delta
		if float(_bump_cd[k]) <= 0.0:
			_bump_cd.erase(k)

	var inv := global_transform.affine_inverse()
	var my_id := get_instance_id()

	for n in get_tree().get_nodes_in_group("race_car"):
		var other := n as CharacterBody3D
		if other == null or other == self:
			continue
		var oid := other.get_instance_id()
		if my_id > oid:
			continue                         # كل زوج بيتعالج مرة واحدة

		var local := inv * other.global_position
		var px := 1.2 - absf(local.x)
		var pz := 2.5 - absf(local.z)
		if px <= 0.0 or pz <= 0.0 or absf(local.y) > 1.4:
			continue

		# محور الاصطدام: الجانب (عرض) أو المقدمة/المؤخرة (طول)، حسب أقل تداخل
		var side_hit := px < pz
		var n_local := Vector3.ZERO
		if side_hit:
			n_local.x = 1.0 if local.x >= 0.0 else -1.0
		else:
			n_local.z = 1.0 if local.z >= 0.0 else -1.0
		var normal := global_transform.basis * n_local        # من عربيتي ناحية التانية
		normal.y = 0.0
		normal = normal.normalized()
		var pen := minf(px, pz)

		# نفصل العربيتين عن بعض عشان ما يتداخلوش
		global_position -= normal * pen * 0.5
		other.global_position += normal * pen * 0.5

		var va := Vector3(velocity.x, 0.0, velocity.z)
		var vb := Vector3(other.velocity.x, 0.0, other.velocity.z)
		var vn := (va - vb).dot(normal)               # سرعة التقارب

		if vn > 0.3 and not _bump_cd.has(oid):
			var j := (1.0 + 0.4) * vn * 0.5 * bump_strength   # كتلة متساوية ومعامل ارتداد 0.4
			_bump_cd[oid] = 0.25
			_collision_response(-normal, j, side_hit, local.z)
			if other.has_method("_collision_response"):
				other.call("_collision_response", normal, j, side_hit, -local.z)


# push_dir: الاتجاه اللي العربية بتتدفع ناحيته. j: مقدار تغيّر السرعة. offset: مكان الخبطة على طول العربية
func _collision_response(push_dir: Vector3, j: float, side_hit: bool, offset: float) -> void:
	var p := Vector3(push_dir.x, 0.0, push_dir.z)
	if p.length() < 0.01:
		return
	p = p.normalized()

	velocity += p * j

	var fwd := get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)

	# السرعة الأمامية بتتأثر بنفس الدفعة (خبطة من قدام تبطّأ، ومن ورا تزوّد)
	speed = clampf(speed + p.dot(fwd) * j, -max_reverse_speed_safe(), max_speed * 1.8)

	# العزم: الخبطة بعيد عن مركز العربية بتدوّرها
	var jj := minf(j, 14.0)
	var yaw := 0.0
	if side_hit:
		yaw = -signf(p.dot(right)) * clampf(offset * 0.5, -1.2, 1.2) * jj * 0.014
	else:
		yaw = p.dot(right) * jj * 0.015
	rotate_y(yaw)

	# تماسك أقل لحظة: انزلاق
	var slide := clampf(j / 12.0, 0.15, 0.7)
	if _landing_timer <= 0.0:
		_landing_total = slide
	_landing_timer = maxf(_landing_timer, slide)
	_wobble_vel += randf_range(-1.0, 1.0) * minf(j, 12.0) * 0.3


func max_reverse_speed_safe() -> float:
	return 12.0


# يصفّر حركة العربية بالكامل (للبوت بعد الرجوع للمضمار، أو أي إعادة وضع)
func reset_motion() -> void:
	velocity = Vector3.ZERO
	speed = 0.0
	forward_speed = 0.0
	stop_timer = 0.0
	drift_amount = 0.0
	drift_time = 0.0
	boost_timer = 0.0
	boost_mult_now = 1.0
	drift_level = 0
	reverse_mode = false
	drift_requested = false
	drift_auto = false
	_landing_timer = 0.0
	_auto_drift_timer = 0.0
	_wobble_vel = 0.0
	_air_time = 0.0
	_grounded = false
	_pitch_pos = 0.0
	_pitch_vel = 0.0
	_roll_pos = 0.0
	_roll_vel = 0.0
	_bounce_pos = 0.0
	_bounce_vel = 0.0
	_body_drop = 0.0
	steer_value = 0.0
	confirmed_dir = 0
	single_dir = 0
	if drifting:
		drifting = false
		drift_changed.emit(false)
	if has_method("reset_physics_interpolation"):
		call("reset_physics_interpolation")


# نصف قطر الكفر الحقيقي من موديله
func _detect_wheel_radius() -> void:
	if not auto_wheel_radius:
		return
	var sum := 0.0
	var count := 0
	for w in _wheels:
		var mi := w["node"] as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := mi.mesh.get_aabb()
		var sc := mi.global_transform.basis.get_scale()
		var r := maxf(aabb.size.y * sc.y, aabb.size.z * sc.z) * 0.5
		if r > 0.05:
			sum += r
			count += 1
	if count > 0:
		wheel_radius = sum / float(count)


# =====================================================
#  الكوليدر التلقائي: Convex Hull بيتعمل من مجسم العربية نفسه
# =====================================================
func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


func _build_auto_collider() -> void:
	if not auto_collider:
		return

	if collider_disable_legacy:
		for c in get_children():
			var old := c as CollisionShape3D
			if old != null:
				old.disabled = true

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(body if body != null else self, meshes)

	var wheel_nodes: Array = []
	for w in _wheels:
		wheel_nodes.append(w["node"])

	var inv := global_transform.affine_inverse()
	var pts := PackedVector3Array()

	# حدود الكفرات طوليا: بعدها قاع الكوليدر بيطلع بزاوية الاقتراب
	var fwd_local := Vector3(0.0, 0.0, 1.0) if invert_direction else Vector3(0.0, 0.0, -1.0)
	var front_z := 0.8
	var rear_z := -0.8
	if not _wheels.is_empty():
		front_z = -1000.0
		rear_z = 1000.0
		for w in _wheels:
			var rl: Vector3 = w["rest_local"]
			var zf := rl.dot(fwd_local)
			front_z = maxf(front_z, zf)
			rear_z = minf(rear_z, zf)
	front_z += wheel_radius * 0.8
	rear_z -= wheel_radius * 0.8
	var approach := tan(deg_to_rad(collider_approach_angle))

	for mi in meshes:
		if mi.mesh == null:
			continue
		if not collider_include_wheels and wheel_nodes.has(mi):
			continue
		var xf := inv * mi.global_transform
		var src := PackedVector3Array()
		var hull := mi.mesh.create_convex_shape(true, false)
		if hull != null:
			src = hull.points
		else:
			src = mi.mesh.get_faces()
		for p in src:
			var q := xf * p
			var along := q.dot(fwd_local)
			var over := maxf(maxf(along - front_z, rear_z - along), 0.0)
			q.y = maxf(q.y, collider_clearance + over * approach)   # القاع بيفضل فوق الأرض، فالمطبات الصغيرة ما بتلمسه
			pts.append(q)

	var shape: Shape3D
	if pts.size() >= 4:
		var convex := ConvexPolygonShape3D.new()
		convex.points = pts
		shape = convex
	else:
		push_warning("car: ما لقيت مجسمات أعمل منها كوليدر، هعمل صندوق بسيط")
		var box := BoxShape3D.new()
		box.size = Vector3(1.2, 0.6, 2.6)
		shape = box

	var cs := CollisionShape3D.new()
	cs.name = "AutoBodyCollider"
	cs.shape = shape
	if shape is BoxShape3D:
		cs.position = Vector3(0.0, collider_clearance + 0.3, 0.0)
	add_child(cs)
	_collider_node = cs

	if show_collider:
		var dbg := MeshInstance3D.new()
		dbg.mesh = shape.get_debug_mesh()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.15, 0.15)
		mat.no_depth_test = true
		dbg.material_override = mat
		cs.add_child(dbg)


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
	if is_bot:
		return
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
	_check_car_bumps(delta)
	_update_surface()
	_update_dynamics(delta)
	_update_suspension(delta)
	_update_visuals(delta)


# ---------------- قراءة الإدخال ----------------
func _read_input(delta: float) -> void:
	if is_bot:
		# البوت بيدوس "يمين" و"يسار" بنفس الطريقة اللي اللاعب بيلمس بيها نصفي الشاشة
		left_down = bot_left
		right_down = bot_right
	else:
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
		var cap_decel := 6.0 * surface_rolling
		if is_bot:
			cap *= bot_speed_mult
		if is_bot and bot_speed_cap > 0.0:
			cap = minf(cap, bot_speed_cap)
			cap_decel = bot_cap_decel
		if speed > cap:
			speed = move_toward(speed, cap, cap_decel * delta)
		else:
			var ratio := clampf(speed / cap, 0.0, 1.0)
			var a := acceleration * maxf(1.0 - ratio * ratio, bot_accel_floor if is_bot else 0.08)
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

	# مساعد اللف (للاعب): تعديل خفيف نحو مسار الدورة
	if absf(assist_yaw) > 0.0001 and not _in_air():
		rotate_y(-assist_yaw * delta)

	# ترنح بعد الهبوط: العربية بتلف شوية لحد ما يهدا أو اللاعب يعدّلها
	if absf(_wobble_vel) > 0.01 and _grounded:
		rotate_y(_wobble_vel * delta)
		var opp := clampf(steer_value * signf(_wobble_vel), 0.0, 1.0)
		_wobble_vel *= exp(-(wobble_decay + wobble_counter * opp) * delta)
	elif absf(_wobble_vel) <= 0.01:
		_wobble_vel = 0.0


# ---------------- الحركة الفعلية ----------------
func _update_velocity(delta: float) -> void:
	var on_ground := _grounded
	var n := _ground_n if on_ground else Vector3.UP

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

	# حيطة لمستها في الفريم اللي فات: نشيل الجزء اللي رايح فيها من الحركة المطلوبة قبل ما نتحرك،
	# فالعربية بتنزلق عليها بنعومة بدل ما تتدفع وترجع كل فريم (ده سبب الإحساس بالتعليق في اللفات)
	if _wall_time > 0.0:
		_wall_time -= delta
		if wall_slide_assist:
			var v_try := fwd * long_v + right * lat_v
			var into := -v_try.dot(_wall_normal)
			if into > 0.0:
				v_try += _wall_normal * (into + wall_push)
				long_v = v_try.dot(fwd)
				lat_v = v_try.dot(right)

	v_t = fwd * long_v + right * lat_v

	if on_ground:
		# ماشية على الأرض: السرعة موازية للسطح. الارتفاع بيتصحح بس لو المطبة أكبر من اللي الكفرات بتمتصه
		var err := (_ride_y - global_position.y) - v_t.y * delta   # اللي فاضل بعد ما نمشي مع ميل الأرض
		var corr := 0.0
		if err > ride_deadband:
			corr = err - ride_deadband
		elif err < -ride_deadband:
			corr = err + ride_deadband
		var up_v := clampf(corr * ride_follow, -ride_max_speed, ride_max_speed)
		velocity = v_t + Vector3.UP * up_v
	else:
		# في الهواء (بعد قفزة من حافة مثلا): جاذبية فقط
		velocity = v_t + v_n + Vector3(0.0, -gravity * delta, 0.0)

	var vy_before := velocity.y
	move_and_slide()

	# الكفرات بتحدد هل العربية على الأرض ولا لأ (من الوضع بعد الحركة)
	_probe_ground(delta)
	if _probe_grounded:
		if _air_time > air_grace:
			_on_landed(maxf(-vy_before, 0.0))
		_air_time = 0.0
	else:
		_air_time += delta
	_grounded = _probe_grounded

	forward_speed = velocity.dot(fwd)

	# الحيطان: نحفظ اتجاهها للفريم الجاي، وحيطة قدامية بس هي اللي تبطّئ (الطلعات والنزلات مش حيطان)
	var wall_n := Vector3.ZERO
	var head_on := false
	var move_dir := fwd_h * signf(speed)
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var cn := c.get_normal()
		if absf(cn.y) < 0.5:
			wall_n += Vector3(cn.x, 0.0, cn.z)
		if cn.y < 0.3 and cn.dot(move_dir) < -0.5:
			head_on = true
	if wall_n.length_squared() > 0.0001:
		_wall_normal = wall_n.normalized()
		_wall_time = 0.15
	if head_on:
		if not _try_step_up(move_dir):
			speed = lerpf(speed, forward_speed, 0.3)


# ---------------- الطبيعة: الميل والأسطح ----------------
func _compute_slope_accel() -> float:
	if not _grounded:
		return 0.0
	var n := _ground_n
	var g := Vector3.DOWN * gravity
	var g_slope := g - n * g.dot(n)               # مركّبة الجاذبية الموازية للأرض
	return g_slope.dot(get_forward()) * slope_influence   # موجب = نزلة قدام، سالب = طلعة


func _update_surface() -> void:
	if not _grounded or _probe_colliders.is_empty():
		return
	var found := ""
	for col in _probe_colliders:
		if col is Node:
			var node: Node = col
			if node.has_meta("surface") and SURFACES.has(str(node.get_meta("surface"))):
				found = str(node.get_meta("surface"))
			else:
				for key in SURFACES:
					if node.is_in_group(str(key)):
						found = str(key)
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

	var air := _in_air()
	var known := _dyn_lower()                           # نزول الهيكل المقصود (سرعة / ارتداد / طلوع حجر)
	var excess_sum := 0.0
	var excess_n := 0

	for w in _wheels:
		var node: Node3D = w["node"]
		var parent := node.get_parent() as Node3D
		var origin: Vector3 = w["origin"]
		var anchor: Vector3
		var up_y := 1.0
		if parent != null:
			anchor = parent.global_transform * origin
			up_y = maxf(parent.global_transform.basis.y.normalized().y, 0.5)
		else:
			var rl: Vector3 = w["rest_local"]
			anchor = global_transform * rl

		var target := -susp_max_droop          # مفيش أرض تحت الكفر: يتمدد لتحت
		if bool(w["hit"]):
			# مسافة مركز الكفر عن نقطة التلامس (الكفر بيعدّي فوق المطبات الصغيرة بفضل أشعته المتعددة)
			var dist := (anchor.y - float(w["contact_y"])) / up_y
			# انتقال الحمل: الفرملة تنزّل المقدمة، والتسارع ينزّل المؤخرة، واللف ينزّل الجنب الخارجي
			var transfer := 0.0
			if not air:
				transfer = -_a_long_n * float(w["fs"]) * susp_long_transfer \
					- float(w["ss"]) * _a_lat_n * susp_lat_transfer
			target = clampf(wheel_radius - dist - known + transfer, -susp_max_droop, susp_max_compress)
			excess_sum += dist - wheel_radius + known
			excess_n += 1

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

	# الهيكل (الشكل بس) بينزل شوية بقدر الفرق بين مكانه ومكان الأرض عشان الكفرات تفضل لامسة الأرض
	if air:
		_body_drop = lerpf(_body_drop, 0.0, 1.0 - exp(-6.0 * delta))
	elif excess_n >= 3:
		var mean_excess := excess_sum / float(excess_n)
		_body_drop = clampf(_body_drop + mean_excess * (1.0 - exp(-8.0 * delta)), 0.0, 0.6)

	_ground_up = Vector3.UP if air else _ground_n


# كل كفر لوحده: أشعة (مقدمة / وسط / مؤخرة الكفر) بنحسب منها أعلى نقطة لازم يرتفع لها مركز الكفر،
# يعني الكفر بيغلّف المطبات الصغيرة والشقوق زي الكفر الحقيقي.
func _wheel_contact(w: Dictionary, shift: Vector3, fwd: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var rest_local: Vector3 = w["rest_local"]
	var anchor := global_transform * rest_local + shift
	var min_ny := cos(deg_to_rad(max_climb_angle))
	var samples := maxi(wheel_samples, 1)
	var reach := susp_ray_up + wheel_radius + susp_max_droop + ride_stick

	var found := false
	var best_c := 0.0
	var best_normal := Vector3.UP
	var best_col: Object = null

	for k in range(samples):
		var dx := 0.0
		if samples > 1:
			dx = lerpf(-0.7, 0.7, float(k) / float(samples - 1)) * wheel_radius
		var from := anchor + fwd * dx + Vector3.UP * susp_ray_up
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach)
		query.exclude = _ray_exclude
		var res := space.intersect_ray(query)
		if res.is_empty():
			continue
		var nrm: Vector3 = res["normal"]
		if nrm.y < 0.0:
			nrm = -nrm                      # وش خلفي في المجسم: نعتبره نفس السطح
		if nrm.y < min_ny:
			continue                        # ده حيطة مش أرض
		var hit_pos: Vector3 = res["position"]
		# مركز الكفر لازم يبقى فوق النقطة دي بقدر ما الدايرة تسمح
		var c := hit_pos.y + sqrt(maxf(wheel_radius * wheel_radius - dx * dx, 0.0))
		if not found or c > best_c:
			found = true
			best_c = c
			best_normal = nrm
			best_col = res["collider"]

	return {
		"ok": found,
		"contact_y": best_c - wheel_radius,
		"normal": best_normal,
		"collider": best_col,
		"x": anchor.x,
		"z": anchor.z,
		"ride": best_c - wheel_radius + wheel_radius - rest_local.y,
	}


# ارتفاع وميل الأرض من نتيجة الكفرات (بنرجع ride و normal)
func _ground_from_contacts(list: Array) -> Dictionary:
	var ride_sum := 0.0
	var normal_sum := Vector3.ZERO
	var points: Array = []
	var count := 0
	for r in list:
		var c: Dictionary = r
		if not bool(c["ok"]):
			continue
		count += 1
		ride_sum += float(c["ride"])
		normal_sum += Vector3(c["normal"])
		points.append(Vector3(float(c["x"]), float(c["contact_y"]), float(c["z"])))
	if count < 2:
		return {"ok": false}

	var n := normal_sum.normalized()
	var plane_n := Vector3.ZERO
	if list.size() == 4 and count == 4:
		# محور الميل من القطرين (نفس نظام الأربع كفرات)
		var d1: Vector3 = Vector3(points[0]) - Vector3(points[3])
		var d2: Vector3 = Vector3(points[1]) - Vector3(points[2])
		plane_n = d1.cross(d2)
	elif count == 3:
		var e1: Vector3 = Vector3(points[1]) - Vector3(points[0])
		var e2: Vector3 = Vector3(points[2]) - Vector3(points[0])
		plane_n = e1.cross(e2)
	if plane_n.length() > 0.001:
		plane_n = plane_n.normalized()
		if plane_n.y < 0.0:
			plane_n = -plane_n
		if plane_n.angle_to(Vector3.UP) <= deg_to_rad(max_climb_angle):
			n = plane_n
	return {"ok": true, "ride": ride_sum / float(count), "normal": n}


func _refresh_ray_exclude() -> void:
	_ray_exclude.clear()
	_ray_exclude.append(get_rid())
	for n in get_tree().get_nodes_in_group("race_car"):
		var other := n as CollisionObject3D
		if other != null and other != self:
			_ray_exclude.append(other.get_rid())


func _probe_ground(delta: float) -> void:
	_exclude_timer -= delta
	if _exclude_timer <= 0.0:
		_exclude_timer = 0.5
		_refresh_ray_exclude()

	_probe_hits = 0
	_probe_colliders.clear()

	if _wheels.is_empty():
		_probe_grounded = false
		return

	var space := get_world_3d().direct_space_state
	var fwd := get_forward()
	fwd.y = 0.0
	fwd = fwd.normalized()

	# 1) مكان العربية الحالي: الشكل (الكفرات) + هل هي على الأرض + نوع السطح
	var now_list: Array = []
	for w in _wheels:
		var c := _wheel_contact(w, Vector3.ZERO, fwd, space)
		now_list.append(c)
		if bool(c["ok"]):
			w["hit"] = true
			w["contact_y"] = c["contact_y"]
			w["normal"] = c["normal"]
			w["point"] = Vector3(float(c["x"]), float(c["contact_y"]), float(c["z"]))
			_probe_hits += 1
			if c["collider"] != null:
				_probe_colliders.append(c["collider"])
		else:
			w["hit"] = false

	_probe_grounded = _probe_hits >= min_grounded_wheels

	var new_n := Vector3.UP
	if _probe_grounded:
		var ground := _ground_from_contacts(now_list)

		# 2) الأرض قدام العربية بمسافة حركة لحظة صغيرة: الهيكل بيتحرك لمكانها، فمبيتأخرش عن بداية الطلعات
		var vel_h := Vector3(velocity.x, 0.0, velocity.z)
		if ride_look_ahead > 0.0 and vel_h.length() > 1.0:
			var ahead_list: Array = []
			for w in _wheels:
				ahead_list.append(_wheel_contact(w, vel_h * ride_look_ahead, fwd, space))
			var ahead := _ground_from_contacts(ahead_list)
			if bool(ahead["ok"]):
				ground = ahead

		if bool(ground["ok"]):
			_ride_y = float(ground["ride"])
			new_n = ground["normal"]
		else:
			_ride_y = global_position.y

	_ground_n = _ground_n.slerp(new_n, 1.0 - exp(-ground_normal_smooth * delta)).normalized()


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
