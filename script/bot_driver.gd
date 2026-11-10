extends Node

# =====================================================================
#  BotDriver: سواق آلي للعربية
#  - لازم يكون ابن مباشر لعربية car.gd (نفس فيزياء اللاعب بالظبط، ونفس اللف والتسارع).
#  - بيمشي على "خط منتصف المسار" اللي المولّد (rybvgh.gd) بيعمله اسمه TrackCenterline.
#  - بيدوس "يمين" و"يسار" بنفس طريقة اللاعب. السرعة بيتحكم فيها بسقف سرعة حسب المستوى والدورات.
#  - المستوى من الخانة bot_difficulty على العربية (سهل جدا / سهل / متوسط / محترف / أسطوري).
#  - اتجرّب على محاكاة رقمية لفيزياء car.gd على مسار فيه دورات وهيربن وشيكين: من غير خبط في الجدران
#    في المحترف والأسطوري، وبخبطات خفيفة مقصودة في الأسهل.
# =====================================================================

# ---------------------------------------------------------------------
#  جدول المستويات (تقدر تعدّل أي رقم هنا)
#  top      : سرعة البوت القصوى كنسبة من max_speed
#  caution  : أد إيه بياخد الدورات بالنسبة لأقصى سرعة ممكنة فيها (أقل = بيهدّي أكتر. 1 = على الحد. 9 = ما بيهدّيش خالص، زي الأسطوري)
#  react    : كل كام ثانية بيحدّث نظره للمسار (أقل = أسرع ردة فعل)
#  noise    : عدم ثبات في اللف
#  drift    : احتمال إنه يفحّط في الدورة المناسبة (0 = ما بيفحطش أبدا)
#  rubber   : قوة نظام اللحاق والمنع والتباطؤ لما اللاعب بعيد (1 = الأسطوري، الباقي أضعف)
#  mistake  : عدد الغلطات في الثانية (لفة غلط أو تهدئة مفاجئة)
#  look     : بعد النظر قدام (ثواني)
#  wander   : أد إيه بيغيّر الحارة اللي ماشي فيها
# ---------------------------------------------------------------------
const LEVELS := [
	{"name": "سهل جدا", "top": 0.45, "rubber": 0.15, "drift": 0.0, "caution": 0.55, "react": 0.22, "noise": 0.30, "mistake": 0.25,  "look": 0.70, "wander": 0.30},
	{"name": "سهل",     "top": 0.62, "rubber": 0.30, "drift": 0.0, "caution": 0.70, "react": 0.16, "noise": 0.18, "mistake": 0.12,  "look": 0.60, "wander": 0.30},
	{"name": "متوسط",   "top": 0.90, "rubber": 0.50, "drift": 0.30, "caution": 0.82, "react": 0.10, "noise": 0.09, "mistake": 0.05,  "look": 0.48, "wander": 0.28},
	{"name": "محترف",   "top": 0.97, "rubber": 0.75, "drift": 0.80, "caution": 0.96, "react": 0.06, "noise": 0.04, "mistake": 0.015, "look": 0.40, "wander": 0.22},
	{"name": "أسطوري",  "top": 1.00, "rubber": 1.00, "drift": 1.00, "caution": 9.00, "react": 0.03, "noise": 0.00, "mistake": 0.0,   "look": 0.34, "wander": 0.18},
]

# حارات البوتات (نسبة من عرض الطريق المتاح): كل بوت بياخد حارة مختلفة حسب ترتيبه
const LANE_SLOTS: Array[float] = [-0.5, 0.5, 0.0, -0.7, 0.7, -0.25, 0.25, -0.6, 0.6]
const LANE_MAX := 0.7
const LINE_STEP := 2.0
const CORNER_LOOK_MIN := 0.6                     # مسافة النظر في أضيق دورة كنسبة من العادية (أقل = بيتبع المنحنى أدق ومبيقطعش)
const FAST_CORNER_CAUTION := 1.3                 # وقت السرعة العالية (لحاق): 1 = أقصى سرعة تقدر العربية تلف بيها، 1.3 = أجرأ شوية
const PASS_TIME := 3.0                           # الأسطوري بيحسب السرعة اللازمة عشان يوصل اللاعب ويعدّيه في المدة دي (ثواني)
const PASS_MARGIN := 6.0                         # المسافة اللي لازم يعدّيها قدام اللاعب عشان نعتبره سبقه (متر)
const ACCEL_FLOOR := 0.8                         # أقل نسبة تسارع قرب السقف: بيخلي البوت يدعس بقوة بعد الدورات بدل ما يزيد سرعته ببطء (الأصلي 0.08)

# --- التفحيط: بيدخل الدورة من الجنب الداخلي، ويبدأ قبلها بـ 14 م، ويخرج لما تخلص ---
const DRIFT_K := 0.035
const DRIFT_ENTER := 14.0
const DRIFT_MAX_T := 3.0
const DRIFT_ACC_MAX := 1.4                       # أقصى زاوية دورة بيفحّطها مرة واحدة (راديان)

# --- نظام المنافسة مع اللاعب ---
const CATCH_START := 10.0                        # لو اللاعب قدامنا بأكتر من كده نسرّع
const CATCH_RANGE := 45.0                        # عند الفرق ده بيوصل أقصى تسريع
const CATCH_MAX := 0.9                           # أقصى زيادة في سقف السرعة (90%) للأسطوري
const FAR_BEHIND := 70.0                         # اللاعب ورانا بأكتر من كده: البوت يبطأ كل 5 ثواني
const FAR_BEHIND_EXIT := 45.0
const BLOCK_MIN := 3.0                           # المنع بيشتغل لو اللاعب ورانا بين 3 و 26 م
const BLOCK_MAX := 26.0

enum Mode { WAIT, DRIVE }

@export_group("Bot")
@export_enum("سهل جدا", "سهل", "متوسط", "محترف", "أسطوري") var difficulty := 2
@export var active := true                      # شغّال
@export var start_delay := 0.0                  # ثواني ينتظرها قبل ما يتحرك (أو استدعي start_race())
@export_range(-1.0, 1.0, 0.05) var lane_bias := 0.0   # حارة ثابتة للبوت (0 = تلقائي حسب ترتيبه)
@export var random_lane := true
@export var allow_drift := true                 # تفحيط البوت في الدورات (حسب المستوى)
@export var slow_when_ahead := false             # لو اتفعّل: البوت بيبطأ ("حادث") لما يسبق اللاعب بمسافة كبيرة. الافتراضي مقفول: البوت داعس طول الوقت
@export var full_speed := true                  # سرعة البوت القصوى = سرعة اللاعب (المستوى بيفرق في اللفات والأخطاء والتفحيط)
@export var follow_car_settings := true         # يقرأ المستوى والإعدادات من العربية (مجموعة Bot على الـ root)
@export var strip_extras := true                # يمسح الكاميرا والإضاءة والبيئة لو العربية منسوخة من car.tscn
@export_range(0.05, 3.0, 0.05) var vreq_interval := 0.5   # كل كام ثانية البوت يحدّث السرعة المطلوبة عشان يسبق اللاعب
@export_range(0.0, 10.0, 0.1) var chase_safe_bonus := 1.5   # حد أمان للسرعة وقت اللحاق: مهما كان legend_catch_max، السرعة مش بتعدّي (1 + الرقم ده) × السرعة العادية. 1.5 = 2.5 ضعف (نفس حد الكود الأصلي). فوق كده الفرامل والدورات مش بتلحق والعربية بتخبط وتضيّع وقتها
@export_range(0.0, 1000.0, 0.05) var legend_catch_max := 100.0   # أقصى زيادة في سرعة الأسطوري فوق العادية وقت اللحاق (100 = عملياً من غير سقف، السرعة المحسوبة PASS_TIME هي اللي بتحدد). بتتغيّر من الـ Inspector

@export_group("Safety")
@export var rescue := true                      # لو اتحشر أو خرج برا المسار أو وقع: يرجع على المسار تلقائي
@export var fall_depth := 15.0                  # الوقوع بالمتر تحت المسار
@export var stuck_time := 3.0                   # لو واقف المدة دي يرجع على المسار
@export var lost_distance := 25.0               # بعد كام متر من منتصف المسار يعتبر ضايع
@export var rescue_log := true                  # يطبع في Output سبب أي رجوع للمسار (مهم لو حصل رجوع من غير سبب)

@export_group("Walls")
@export var avoid_walls := true                 # البوت يشوف الجدران اللي طالعة في المسار (حتى لو متحطوطة غلط) ويتفاداها أو يهدّي قبلها
@export var wall_ray_height := 0.6              # ارتفاع الأشعة فوق الأرض (لازم يكون أقل من ارتفاع الجدار)
@export var wall_car_half_width := 1.0          # نص عرض العربية (بيتحسب في الفحص)

@export_group("Debug")
@export var debug_draw := false                 # يرسم مسار البوت (الخط الأخضر) والنقطة اللي بيطاردها (الأصفر)
@export var debug_print := false                # يطبع حالة البوت كل ثانية

var _car                                         # عربية car.gd (بدون نوع عشان الوصول لخصائصها ديناميكي)
var _lvl: Dictionary = LEVELS[2]
var _mode := Mode.WAIT
var _wait_left := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()

# --- خط المسار ---
var _use_line := false
var _line_try_t := 0.0
var _P := PackedVector3Array()
var _W := PackedFloat32Array()
var _T := PackedVector3Array()
var _K := PackedFloat32Array()
var _N := 0
var _closed := false
var _idx := 0
var _warned := false

# --- قرارات ---
var _sense_t := 0.0
var _target_angle := 0.0
var _look_dist := 20.0
var _target_point := Vector3.ZERO
var _v_target := 20.0
var _press := 0                                  # -1 يسار / 0 / 1 يمين (بنفس اتجاه ضغط الشاشة)

# --- حارات وتفادي ---
var _lane_base := 0.0
var _lane_now := 0.0
var _lane_goal := 0.0
var _lane_timer := 0.0
var _avoid_off := 0.0
var _avoid_block_v := 999.0
var _pass_side := 0

# --- التفحيط ---
var _Kdir := PackedFloat32Array()
var _drift_state := 0                            # 0 مفيش / 1 داخل / 2 ماسك
var _drift_press := 0
var _drift_dir := 0
var _drift_t := 0.0
var _drift_cool := 0.0
var _drift_wall := 0.0
var _planned_cid := -1
var _planned_ok := false
var _drift_lane := 0.0
var _drift_lane_goal := 0.0
var _drift_idx0 := 0

# --- التفادي الطارئ (عربية قدام فرملت فجأة) ---
var _emerg_t := 0.0
var _emerg_cool := 0.0
var _emerg_seen := 0.0
var _emerg_goal := 0.0
var _emerg_cap := 20.0
var _emerg_drift := false
var _other_hist := {}
var _other_decel := {}
var _cap_decel_base := 18.0

# --- الأسطوري: لحاق + لزق ورا اللاعب + تخطي ---
var _atk := 0                                    # 0 عادي / 1 لحاق / 2 على ضهر اللاعب / 3 تخطي
var _atk_choice := 0                             # 1 يسبق دلوقتي / 2 يستنى غلطة أو فرملة
var _atk_t := 0.0
var _atk_delay := 0.0
var _atk_side := 1
var _atk_cool := 0.0
var _atk_lat := 0.0
var _atk_w := 0.0
var _atk_vdes := 0.0
var _atk_vpass := 0.0
var _vreq_t := 0.0
var _vreq_atk := -1
var _atk_vreq := 0.0                             # السرعة المطلوبة عشان يوصل اللاعب ويعدّيه في PASS_TIME ثانية
var _pd_t := 0.0
var _pd_v := 0.0
var _p_decel := 0.0

# --- اللاعب (المنافس) ---
var _player: Node3D
var _player_idx := -1
var _gap := 0.0                                  # + اللاعب قدامنا، - ورانا (بالمتر على المسار، على المضمار كله من غير لف نص لفة)
var _bot_prog := 0.0                             # تقدم البوت التراكمي على الخط (بالنقاط، بيعدّ اللفات)
var _bot_last_idx := -1
var _pl_prog := 0.0                              # تقدم اللاعب التراكمي على الخط
var _pl_last_idx := -1
var _p_lat := 0.0
var _p_lat_v := 0.0
var _p_speed := 0.0
var _far := false
var _acc_cool := 2.0
var _acc_t := 0.0
var _blk_state := 0                              # 0 مقفول / 1 شغال
var _blk_t := 0.0
var _blk_cool := 0.0
var _blk_roll_t := 0.0
var _blk_w := 0.0
var _blk_lat := 0.0

# --- الجدران الطالعة في المسار ---
var _wall_off := 0.0                             # إزاحة الحارة لتفادي الجدار (متر)
var _wall_goal := 0.0
var _wall_hold := 0.0
var _wall_block_v := 999.0
var _wall_scan_t := 0.0
var _wall_clear_now := 9999.0

# --- غلطات ---
var _mistake_t := 0.0
var _mistake_steer := 0.0
var _mistake_slow := false
var _ph1 := 0.0
var _ph2 := 0.0

# --- إنقاذ ---
var _stuck_t := 0.0
var _lost_t := 0.0
var _prog_idx := 0
var _prog_t := 0.0
var _scrape_t := 0.0
var _dbg: MeshInstance3D
var _print_t := 0.0


func _ready() -> void:
	_car = get_parent()
	if _car == null or not _car.has_method("get_forward") or _car.get("is_bot") == null:
		push_error("BotDriver: لازم يكون ابن مباشر لعربية car.gd (النسخة الجديدة فيها is_bot)")
		set_physics_process(false)
		return

	if follow_car_settings:
		difficulty = int(_car.get("bot_difficulty"))
		active = bool(_car.get("bot_active"))
		start_delay = float(_car.get("bot_start_delay"))
		debug_draw = bool(_car.get("bot_debug_draw"))
		allow_drift = bool(_car.get("bot_allow_drift"))
		full_speed = bool(_car.get("bot_full_speed"))

	_rng.randomize()
	_ph1 = _rng.randf() * TAU
	_ph2 = _rng.randf() * TAU

	# العربية بتجهز نفسها بعد الأبناء، فنظبط الإعدادات قبل ما تشتغل
	_car.set("is_bot", true)
	_car.set("use_keyboard", false)
	_car.set("use_mouse", false)
	_car.set("auto_start", start_delay <= 0.0 and active)

	# حارة مختلفة لكل بوت (حسب ترتيبه)
	var order := get_tree().get_nodes_in_group("race_bot").size()
	add_to_group("race_bot")
	if absf(lane_bias) > 0.001:
		_lane_base = clampf(lane_bias, -LANE_MAX, LANE_MAX)
	elif random_lane:
		_lane_base = clampf(LANE_SLOTS[order % LANE_SLOTS.size()] + _rng.randf_range(-0.1, 0.1), -LANE_MAX, LANE_MAX)
	_lane_now = _lane_base
	_lane_goal = _lane_base
	_lane_timer = _rng.randf_range(4.0, 10.0)

	if strip_extras:
		for c in _car.get_children():
			if c is Camera3D or c is WorldEnvironment or c is DirectionalLight3D:
				c.queue_free()

	_cap_decel_base = float(_car.get("bot_cap_decel"))
	_apply_level()
	_wait_left = maxf(start_delay, 0.0)
	_mode = Mode.WAIT if (start_delay > 0.0 or not active) else Mode.DRIVE

	if debug_draw:
		_dbg = MeshInstance3D.new()
		_dbg.top_level = true
		_dbg.mesh = ImmediateMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.no_depth_test = true
		_dbg.material_override = mat
		add_child(_dbg)


func _apply_level() -> void:
	_lvl = LEVELS[clampi(difficulty, 0, LEVELS.size() - 1)]


# تستدعيها لما السباق يبدأ (لاحقا من نظام الإشارة)
func start_race() -> void:
	active = true
	_wait_left = 0.0


func stop_race() -> void:
	active = false


# =====================================================
#  الحلقة الرئيسية
# =====================================================
func _physics_process(delta: float) -> void:
	if _car == null:
		return
	_time += delta
	if follow_car_settings:
		difficulty = int(_car.get("bot_difficulty"))
		allow_drift = bool(_car.get("bot_allow_drift"))
		full_speed = bool(_car.get("bot_full_speed"))
	_apply_level()

	if _mode == Mode.WAIT:
		_send(false, false)
		_car.set("bot_speed_cap", 0.0)
		if active:
			_wait_left -= delta
			if _wait_left <= 0.0:
				if not bool(_car.get("engine_on")):
					_car.call("_set_engine", true)
				_mode = Mode.DRIVE
		return

	if not active:
		# اتوقف: يطفي المحرك والعربية تبطّئ لوحدها
		_send(false, false)
		_car.set("bot_speed_cap", 0.0)
		if bool(_car.get("engine_on")):
			_car.call("_set_engine", false)
		return

	if not bool(_car.get("engine_on")):
		_car.call("_set_engine", true)

	if not _use_line:
		_line_try_t -= delta
		if _line_try_t <= 0.0:
			_line_try_t = 1.0
			_try_load_line()
		# لسه مفيش مسار: العربية واقفة ومستنية
		_send(false, false)
		_car.set("bot_speed_cap", 0.5)
		if not _warned and _time > 4.0:
			_warned = true
			push_warning("BotDriver: مفيش TrackCenterline في المشهد. شغّل توليد المضمار (create_centerline) وتأكد إن القطع متوصلة")
		return

	_update_mistakes(delta)
	_update_lane(delta)
	_update_rubber(delta)
	_update_attack(delta)
	_update_emergency(delta)

	_sense_t -= delta
	if _sense_t <= 0.0:
		_sense_t = float(_lvl["react"])
		_perceive(_sense_t + delta)

	_plan_speed()
	_plan_drift(delta)
	_drive_output()
	_check_rescue(delta)

	if debug_draw and _dbg != null:
		_draw_debug()

	if debug_print:
		_print_t += delta
		if _print_t >= 1.0:
			_print_t = 0.0
			print("[Bot ", _lvl["name"], "] سرعة=", snappedf(float(_car.get("speed")), 0.1),
				" سقف=", snappedf(_v_target, 0.1), " زاوية=", snappedf(rad_to_deg(_target_angle), 1.0),
				" idx=", _idx, "/", _N, " بعد عن المسار=", snappedf(Vector2(float(_car.global_position.x) - _P[_idx].x, float(_car.global_position.z) - _P[_idx].z).length(), 0.1))


# =====================================================
#  خط المسار (من المولّد)
# =====================================================
func _wrap(i: int) -> int:
	if _closed:
		return posmod(i, _N)
	return clampi(i, 0, _N - 1)


func _car_forward_flat() -> Vector3:
	var f: Vector3 = _car.call("get_forward")
	f.y = 0.0
	if f.length() < 0.001:
		return Vector3.FORWARD
	return f.normalized()


func _try_load_line() -> void:
	var node := get_tree().root.find_child("TrackCenterline", true, false)
	if node == null or not node.has_meta("points"):
		return
	var raw: PackedVector3Array = node.get_meta("points")
	var rw: PackedFloat32Array = node.get_meta("widths")
	if raw.size() < 3 or rw.size() != raw.size():
		return
	_build_line(raw, rw, bool(node.get_meta("closed")))


func _build_line(raw: PackedVector3Array, rw: PackedFloat32Array, closed_in: bool) -> void:
	var closed := closed_in
	# لو آخر الخط قريب من أوله، نقفله (الدورة كاملة) عشان البوت يكمل من غير ما يقف أو يتلخبط عند نهايته
	if not closed and raw.size() >= 3:
		var gap := Vector2(raw[0].x - raw[raw.size() - 1].x, raw[0].z - raw[raw.size() - 1].z).length()
		if gap < 90.0:
			closed = true

	var pts := raw.duplicate()
	var wid := rw.duplicate()
	if closed:
		pts.append(raw[0])
		wid.append(rw[0])

	var cum := PackedFloat32Array()
	cum.append(0.0)
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total: float = cum[cum.size() - 1]
	if total < 20.0:
		return

	var n := maxi(int(total / LINE_STEP), 8)
	var step := total / float(n if closed else n - 1)

	var pp := PackedVector3Array()
	var ww := PackedFloat32Array()
	var seg := 0
	for k in range(n):
		var dist := float(k) * step
		while seg < cum.size() - 2 and cum[seg + 1] < dist:
			seg += 1
		var l: float = cum[seg + 1] - cum[seg]
		var t := 0.0
		if l > 0.0001:
			t = clampf((dist - cum[seg]) / l, 0.0, 1.0)
		pp.append(pts[seg].lerp(pts[seg + 1], t))
		ww.append(lerpf(wid[seg], wid[seg + 1], t))

	# تنعيم الزوايا عند الوصلات
	for _pass in range(6):
		var sm := pp.duplicate()
		for i in range(n):
			if not closed and (i == 0 or i == n - 1):
				continue
			var a := pp[posmod(i - 1, n)]
			var b := pp[posmod(i + 1, n)]
			sm[i] = (a + pp[i] * 2.0 + b) * 0.25
		pp = sm

	_P = pp
	_W = ww
	_N = n
	_closed = closed

	# اتجاه الخط لازم يبقى نفس اتجاه العربية
	var pos: Vector3 = _car.global_position
	var near := _nearest_global(pos)
	var d_dir := _P[_wrap(near + 1)] - _P[_wrap(near - 1)]
	d_dir.y = 0.0
	if d_dir.length_squared() > 0.0001 and d_dir.normalized().dot(_car_forward_flat()) < 0.0:
		_P.reverse()
		_W.reverse()
		near = _N - 1 - near
	_idx = near
	_prog_idx = near

	_T = PackedVector3Array()
	for i in range(_N):
		var tt := _P[_wrap(i + 1)] - _P[_wrap(i - 1)]
		tt.y = 0.0
		_T.append(tt.normalized() if tt.length_squared() > 0.0001 else Vector3.FORWARD)

	var raw_k := PackedFloat32Array()
	_Kdir = PackedFloat32Array()
	for i in range(_N):
		var ta := _T[_wrap(i - 2)]
		var tb := _T[_wrap(i + 2)]
		raw_k.append(absf(Vector2(ta.x, ta.z).angle_to(Vector2(tb.x, tb.z))) / (4.0 * LINE_STEP))
		var side := (tb - ta).dot(ta.cross(Vector3.UP))
		_Kdir.append(1.0 if side > 0.0 else -1.0)
	_K = PackedFloat32Array()
	for i in range(_N):
		var acc := 0.0
		for o in range(-2, 3):
			acc += raw_k[_wrap(i + o)]
		_K.append(acc / 5.0)

	_use_line = true
	if debug_print:
		print("[Bot] خط المسار: ", _N, " نقطة، طول ", snappedf(total, 1.0), " م، مقفول=", closed)


# الفرق بين نقطتين على الخط (لو مقفول: أقصر طريق)
func _idx_delta(a: int, b: int) -> int:
	var d := b - a
	if _closed:
		d = posmod(d + _N / 2, _N) - _N / 2
	return d


func _nearest_global(pos: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in range(_N):
		var q := _P[i]
		var dd := Vector2(q.x - pos.x, q.z - pos.z).length_squared() + (q.y - pos.y) * (q.y - pos.y) * 0.25
		if dd < best_d:
			best_d = dd
			best = i
	return best


func _update_progress(pos: Vector3) -> void:
	var best := _idx
	var best_d := INF
	for o in range(-4, 41):
		var i := _wrap(_idx + o)
		var q := _P[i]
		var dd := Vector2(q.x - pos.x, q.z - pos.z).length_squared() + (q.y - pos.y) * (q.y - pos.y) * 0.25
		if dd < best_d:
			best_d = dd
			best = i
	if best_d > 900.0:                       # ضايع (أكتر من 30 م): نبحث في الخط كله
		best = _nearest_global(pos)
	_idx = best


# =====================================================
#  الحارات والتفادي
# =====================================================
func _max_offset(i: int) -> float:
	var half := maxf(_W[_wrap(i)] * 0.5, 4.0)
	return maxf(half - 1.2, 0.8)


func _update_lane(delta: float) -> void:
	_lane_timer -= delta
	if _lane_timer <= 0.0:
		_lane_timer = _rng.randf_range(6.0, 16.0)
		var w := float(_lvl["wander"])
		_lane_goal = clampf(_lane_base + _rng.randf_range(-w, w) * 2.0, -LANE_MAX, LANE_MAX)
	_lane_now = move_toward(_lane_now, _lane_goal, 0.12 * delta)


# العربيات القدام: نعدّي من جنبها بدل ما نخبط فيها (حتى لو واقفة أو راجعة لورا)
func _update_avoid(delta: float, pos: Vector3) -> void:
	if _emerg_t > 0.0:
		_avoid_off = move_toward(_avoid_off, _emerg_goal, 40.0 * delta)
		_avoid_block_v = 999.0
		return

	var tan_i := _T[_idx]
	var right := tan_i.cross(Vector3.UP)
	var maxoff := _max_offset(_idx)
	var base := clampf(_lane_now * maxoff, -maxoff, maxoff)
	var vel: Vector3 = _car.velocity
	var my_v := Vector3(vel.x, 0.0, vel.z).dot(tan_i)
	var my_lat := (pos - _P[_idx]).dot(right)

	var near_ahead := 999.0
	var goal := 0.0
	var block_v := 999.0

	for n in get_tree().get_nodes_in_group("race_car"):
		if n == _car:
			continue
		var other := n as Node3D
		if other == null:
			continue
		if other == _player and _atk >= 1:
			continue
		var rel := other.global_position - pos
		rel.y = 0.0
		var ahead := rel.dot(tan_i)
		var lat := rel.dot(right)
		var ov: Vector3 = other.get("velocity")
		var their_v := Vector3(ov.x, 0.0, ov.z).dot(tan_i)
		var closing := maxf(my_v - their_v, 0.0)
		if ahead < 3.0 or ahead > 26.0 + closing or absf(lat) > 4.4 or ahead >= near_ahead:
			continue
		if ahead > 14.0 and their_v >= my_v - 0.5:
			continue                          # مش بنقرّب منه

		var o_lat := my_lat + lat
		var cand_r := o_lat + 2.0
		var cand_l := o_lat - 2.0
		var ok_r := cand_r <= maxoff
		var ok_l := cand_l >= -maxoff
		var chosen := 0.0
		var found := true
		if ok_r and ok_l:
			if _pass_side > 0:
				chosen = cand_r
			elif _pass_side < 0:
				chosen = cand_l
			else:
				chosen = cand_r if absf(cand_r - my_lat) <= absf(cand_l - my_lat) else cand_l
		elif ok_r:
			chosen = cand_r
		elif ok_l:
			chosen = cand_l
		else:
			found = false

		near_ahead = ahead
		if found:
			goal = chosen - base
			_pass_side = 1 if chosen > o_lat else -1
			block_v = 999.0
			if ahead < 8.0 and absf(my_lat - o_lat) < 1.6:
				block_v = their_v + 16.0
		else:
			goal = 0.0
			block_v = maxf(their_v + 1.0, 3.0)

	if near_ahead >= 999.0:
		_pass_side = 0

	_avoid_block_v = block_v
	_avoid_off = move_toward(_avoid_off, goal, 8.0 * delta)


# =====================================================
#  الإحساس: أقرب نقطة، النقطة اللي بنطاردها، والزاوية ليها
# =====================================================
func _perceive(dt: float) -> void:
	var pos: Vector3 = _car.global_position
	_update_progress(pos)
	_update_avoid(dt, pos)
	_update_rival(dt, pos)

	var speed := absf(float(_car.get("speed")))
	_look_dist = clampf(5.0 + speed * float(_lvl["look"]), 6.0, 36.0)
	var ti := _wrap(_idx + int(_look_dist / LINE_STEP))

	# الحارة بتضيق عند الدورات عشان البوت ما يخبطش في الجدار الخارجي
	var kmax := 0.0
	for j in range(_idx, _idx + int(_look_dist / LINE_STEP) + 1):
		kmax = maxf(kmax, _K[_wrap(j)])
	var squeeze := clampf(1.0 - (kmax - 0.008) * 35.0, 0.0, 1.0)

	# الدورة: بنقصّر مسافة النظر قدام عشان العربية تتبع المنحنى بدل ما تقطع الدورة وتخبط في الجدار الداخلي
	_look_dist = maxf(_look_dist * lerpf(1.0, CORNER_LOOK_MIN, clampf((kmax - 0.01) * 25.0, 0.0, 1.0)), 6.0)
	ti = _wrap(_idx + int(_look_dist / LINE_STEP))

	var maxoff := _max_offset(ti)
	var lane_m := clampf(_lane_now * maxoff * squeeze + _avoid_off, -maxoff, maxoff)

	# منع اللاعب: بنقف في حارته (زي السواقين الحقيقيين) لما يحاول يعدّينا
	lane_m = lerpf(lane_m, clampf(_blk_lat, -maxoff, maxoff), _blk_w)

	# بعيد عن المسار: نروح لأقرب نقطة عليه بدل ما ندور حواليه
	var d_line := Vector2(pos.x - _P[_idx].x, pos.z - _P[_idx].z).length()
	if d_line > 5.0:
		ti = _wrap(_idx + 3)
		lane_m = 0.0

	# إزاحة التفحيط: قبل الدورة بنقرّب للجنب الداخلي
	var half_t := maxf(_W[ti] * 0.5, 3.0)
	lane_m = clampf(lane_m + _drift_lane, -(half_t - 0.9), half_t - 0.9)
	lane_m = lerpf(lane_m, clampf(_atk_lat, -(half_t - 0.8), half_t - 0.8), _atk_w)   # لزق ورا اللاعب أو تخطيه

	lane_m = _wall_adjust(pos, lane_m, half_t, dt)   # تفادي أي جدار طالع قدامنا

	var right_t := _T[ti].cross(Vector3.UP)
	_target_point = _P[ti] + right_t * lane_m

	# نهاية خط مفتوح: نكمل على استقامة بدل ما نلف
	if not _closed and _idx >= _N - 3:
		_target_point = _P[_N - 1] + _T[_N - 1] * _look_dist

	var ref := _car_forward_flat()
	var vel_p: Vector3 = _car.velocity
	var vh_p := Vector3(vel_p.x, 0.0, vel_p.z)
	if vh_p.length() > 6.0 and bool(_car.get("drifting")):
		ref = vh_p.normalized()                  # وقت التفحيط بنقيس من اتجاه الحركة الفعلي
	var right := ref.cross(Vector3.UP)
	var to := _target_point - pos
	to.y = 0.0
	if to.length() > 0.1:
		_target_angle = atan2(to.dot(right), to.dot(ref))


# =====================================================
#  الجدران الطالعة في المسار: أشعة على خط الحارة قدام العربية
#  - بتتجاهل العربيات وأرض الطريق، وبتعتبر جدار أي سطح رأسي (أو أي جسم في مجموعة track_wall)
#  - لو الحارة الحالية فيها جدار: بيدوّر على أقرب حارة فاضية ويروحلها
#  - لو مفيش حارة فاضية خالص: بيهدّي بحيث يقدر يقف قبل الجدار
# =====================================================
func _is_wall_hit(h: Dictionary, dir: Vector3) -> bool:
	var col = h.get("collider")
	if col == null or col == _car or col is CharacterBody3D:
		return false
	var n: Vector3 = h["normal"]
	if absf(n.y) > (0.7 if col.is_in_group("track_wall") else 0.5):
		return false                                      # أرض أو ميل خفيف مش جدار
	return n.dot(dir) < -0.15                             # بيواجهنا (مش جدار موازي لينا)


# الجدار ده طالع جوه الطريق فعلا؟ (الجدران العادية على أطراف الطريق مش بتتحسب، عشان ما نبطّأش ولا نتشعبط على الحواف)
func _intrudes_road(hp: Vector3, around: int) -> bool:
	var bi := around
	var bd := INF
	for o in range(-3, 4):
		var k := _wrap(around + o)
		var dd := Vector2(_P[k].x - hp.x, _P[k].z - hp.z).length_squared()
		if dd < bd:
			bd = dd
			bi = k
	var lat := (hp - _P[bi]).dot(_T[bi].cross(Vector3.UP))
	var hw := maxf(_W[bi] * 0.5, 3.0)
	return absf(lat) < hw - 1.5


# المسافة اللي نقدر نمشيها على الحارة دي قبل ما نخبط في جدار (9999 = فاضية)
func _lane_clear_dist(pos: Vector3, lane: float, look: float, my_lat: float, space: PhysicsDirectSpaceState3D, excl: Array[RID]) -> float:
	var steps := clampi(int(ceil(look / 4.0)), 3, 12)
	var prev := pos
	prev.y = _P[_idx].y + wall_ray_height
	var travelled := 0.0
	for s in range(1, steps + 1):
		var i := _wrap(_idx + s * 2)
		var d := float(s) * 4.0
		var lat := lerpf(my_lat, lane, clampf(d / 12.0, 0.0, 1.0))
		var q := _P[i] + _T[i].cross(Vector3.UP) * lat
		q.y = _P[i].y + wall_ray_height
		var seg := q - prev
		var seg_len := seg.length()
		if seg_len < 0.05:
			continue
		var dir := seg / seg_len
		var side := Vector3(-dir.z, 0.0, dir.x)
		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT
		side = side.normalized()
		var best := INF
		for off in [-wall_car_half_width, 0.0, wall_car_half_width]:
			var q_from: Vector3 = prev + side * float(off)
			var q_to: Vector3 = q + side * float(off)
			var params := PhysicsRayQueryParameters3D.create(q_from, q_to, 0xFFFFFFFF & ~2, excl)
			var h := space.intersect_ray(params)
			if not h.is_empty() and _is_wall_hit(h, dir) and _intrudes_road(h["position"], i):
				best = minf(best, q_from.distance_to(h["position"]))
		if best < INF:
			return travelled + best
		travelled += seg_len
		prev = q
	return 9999.0


func _wall_adjust(pos: Vector3, lane_m: float, half_t: float, dt: float) -> float:
	if not avoid_walls or _N < 3:
		_wall_block_v = 999.0
		return lane_m

	# الفحص بيتعمل كل 0.05 ثانية بس عشان الأداء
	if _time - _wall_scan_t >= 0.05:
		_wall_scan_t = _time
		var speed := absf(float(_car.get("speed")))
		var look := clampf(8.0 + speed * 1.1, 12.0, 44.0)
		var space: PhysicsDirectSpaceState3D = _car.get_world_3d().direct_space_state
		var excl: Array[RID] = []
		for n in get_tree().get_nodes_in_group("race_car"):
			if n is CollisionObject3D:
				excl.append((n as CollisionObject3D).get_rid())
		var right := _T[_idx].cross(Vector3.UP)
		var my_lat := (pos - _P[_idx]).dot(right)
		var lim := maxf(half_t - 0.9, 1.0)
		var base_lane := clampf(lane_m, -lim, lim)

		var clear0 := _lane_clear_dist(pos, base_lane, look, my_lat, space, excl)
		_wall_clear_now = clear0
		var block_v := 999.0
		if clear0 >= 9000.0:
			# الحارة فاضية
			if _wall_hold > 0.0:
				_wall_hold -= 0.05                    # نفضل على الإزاحة شوية لحد ما ضهر العربية يعدّي الجدار
			else:
				_wall_goal = 0.0
		else:
			# فيه جدار: ندور على أقرب حارة فاضية (يفضّل ناحية منتصف الطريق)
			var pref := 1.0 if base_lane <= 0.0 else -1.0
			var found := false
			var best_c := base_lane
			var best_clear := clear0
			for st in range(1, 9):
				for sg in [pref, -pref]:
					var c := base_lane + float(sg) * float(st) * 0.9
					if c > lim or c < -lim:
						continue
					var cl := _lane_clear_dist(pos, c, look, my_lat, space, excl)
					if cl >= 9000.0:
						found = true
						best_c = c
						best_clear = cl
						break
					if cl > best_clear:
						best_clear = cl
						best_c = c
				if found:
					break
			_wall_goal = best_c - lane_m
			_wall_hold = 0.8
			if not found:
				# مفيش مهرب: نهدّي بحيث نقدر نقف قبل الجدار
				var ab := float(_car.get("brake_decel")) * 0.75
				if best_clear < 30.0:
					block_v = maxf(sqrt(maxf(2.0 * ab * (best_clear - 3.5), 0.0)), 6.0)
		_wall_block_v = block_v
		if debug_print and (clear0 < 9000.0):
			print("[Bot] جدار قدام على بعد ", snappedf(clear0, 0.1), " م | إزاحة=", snappedf(_wall_goal, 0.1), " | سقف سرعة=", snappedf(block_v, 0.1))

	_wall_off = move_toward(_wall_off, _wall_goal, 9.0 * maxf(dt, 0.016))
	var lim2 := maxf(half_t - 0.8, 1.0)
	return clampf(lane_m + _wall_off, -lim2, lim2)


# =====================================================
#  السرعة: سقف حسب انحناء المسار قدام العربية
# =====================================================
func _plan_speed() -> void:
	var max_speed: float = _car.get("max_speed")
	var speed: float = _car.get("speed")
	var boost := 1.0
	if float(_car.get("boost_timer")) > 0.0:
		boost = float(_car.get("boost_mult_now"))
	var top_frac := 1.0 if full_speed else float(_lvl["top"])
	if difficulty >= LEVELS.size() - 1:                  # الأسطوري بس: أبطأ من اللاعب بنسبة صغيرة
		top_frac *= 1.0 - float(_car.get("legend_speed_gap"))
	# لحاق اللاعب: لو قدامنا بمسافة بنزوّد سقف السرعة لحد ما نبقى وراه
	var rubber := float(_lvl["rubber"])
	var is_legend := difficulty >= LEVELS.size() - 1
	var catch_f := 0.0
	if _player != null and _gap > CATCH_START and not is_legend:
		catch_f = rubber * clampf((_gap - CATCH_START) / CATCH_RANGE, 0.0, 1.0)
	var catch_mult := 1.0 + CATCH_MAX * catch_f
	var chasing := _atk >= 1                          # الأسطوري بيلحق اللاعب أو بيسبقه
	# وقت اللحاق: سقف السرعة = السرعة المطلوبة للوصول للاعب وتعدّيه في PASS_TIME ثانية (على الأقل سرعتنا العادية، وعلى الأكتر legend_catch_max فوقها).
	# التهدئة قبل الدورات لسه شغالة، فالزيادة بتبان في الاستقامات
	var normal_top := max_speed * boost
	var chase_top := normal_top
	if chasing:
		chase_top = clampf(_atk_vreq, normal_top, normal_top * (1.0 + minf(legend_catch_max, chase_safe_bonus)))
	_car.set("bot_speed_mult", chase_top / maxf(normal_top, 1.0) if chasing else catch_mult)
	_car.set("bot_accel_floor", 0.9 if _atk >= 1 else ACCEL_FLOOR)
	var top := max_speed * top_frac * boost * catch_mult
	if chasing:
		top = chase_top                                  # وقت اللحاق: السرعة المحسوبة
	var ts: float = _car.get("turn_speed")
	var hturn: float = _car.get("high_speed_turn")
	var dmult: float = _car.get("drift_turn_mult")
	var skill := float(_lvl["drift"]) if allow_drift else 0.0
	ts *= lerpf(1.0, dmult, skill)             # المفحّط بيلف أسرع
	var caution := float(_lvl["caution"]) * (1.0 + 0.15 * catch_f)   # وهو بيلحق بياخد الدورات أجرأ شوية
	if top > max_speed * boost * 1.02:
		# سرعة أعلى من العادي (لحاق): أقصى سرعة في الدورة بتتحسب على قد ما العربية تقدر تلف، عشان ما تخبطش في الجدار الخارجي وتخسر سرعتها
		caution = minf(caution, FAST_CORNER_CAUTION)
	var ab := float(_car.get("brake_decel")) * 0.75       # نفس القيمة اللي اتجربت في المحاكاة

	var ahead_v := top
	# مسافة النظر قدام لازم تغطي مسافة الفرملة من السرعة الحالية (كل ما السرعة تزيد، بنبص أبعد)
	var look_n := clampi(int(speed * speed / (2.0 * ab) / LINE_STEP) + 14, 36, 160)
	for k in range(0, look_n):
		var kap := _K[_wrap(_idx + k)]
		var r := 1.0 / maxf(kap, 0.0006)
		var vs := ts * r / (1.0 + ts * r * (1.0 - hturn) / maxf(max_speed, 1.0))
		var v_allow := minf(top, vs * caution)
		var s_eff := maxf(float(k) * LINE_STEP - maxf(speed, 0.0) * 0.35, 0.0)
		ahead_v = minf(ahead_v, sqrt(v_allow * v_allow + 2.0 * ab * s_eff))

	_v_target = maxf(ahead_v, 9.0)

	if _atk == 1 or _atk == 2:
		_v_target = minf(_v_target, _atk_vdes)
	elif _atk == 3:
		_v_target = minf(_v_target, _atk_vpass)

	if _mistake_slow:
		_v_target = minf(_v_target, speed * 0.6)
	if _acc_t > 0.0:                            # "حادث": اللاعب بعيد جدا ورانا فنبطأ لحد ما يقرب
		_v_target = minf(_v_target, maxf(speed * (1.0 - 0.65 * rubber), 8.0))
	if _avoid_block_v < 900.0:
		_v_target = minf(_v_target, _avoid_block_v)
	if _wall_block_v < 900.0:
		_v_target = minf(_v_target, _wall_block_v)
	if _emerg_t > 0.0 and _atk != 3:
		_v_target = minf(_v_target, _emerg_cap)
	var cap_dec := _cap_decel_base
	if chasing:
		cap_dec = maxf(cap_dec, float(_car.get("brake_decel")) * 0.9)   # وقت السرعة العالية: نبطّأ بنفس قوة الفرملة اللي الخطة محسوبة عليها
	_car.set("bot_cap_decel", maxf(30.0, cap_dec) if _emerg_t > 0.0 else cap_dec)
	if _scrape_t > 0.5:
		_v_target = minf(_v_target, maxf(speed * 0.8, 9.0))

	_car.set("bot_speed_cap", _v_target)


# =====================================================
#  التفحيط
# =====================================================
func _eval_corner(cj: int) -> bool:
	# الدورة مناسبة للتفحيط لو زاويتها بين 35 و130 درجة، ومش شيكن (دورة عكسها قريبة بعدها)
	var ce := cj
	var guard := 0
	while guard < 60 and _K[_wrap(ce)] > 0.02:
		ce += 1
		guard += 1
	var ang := 0.0
	for j in range(cj, ce):
		ang += _K[_wrap(j)] * LINE_STEP
	var cdir := _Kdir[_wrap(cj)]
	var chic := false
	for j in range(ce, ce + int(40.0 / LINE_STEP)):
		if _K[_wrap(j)] > 0.03:
			chic = _Kdir[_wrap(j)] != cdir
			break
	return ang > 0.6 and ang < 3.4 and not chic


func _plan_drift(delta: float) -> void:
	_drift_cool = maxf(_drift_cool - delta, 0.0)
	_drift_lane = move_toward(_drift_lane, _drift_lane_goal, 3.0 * delta)

	var skill := float(_lvl["drift"]) if allow_drift else 0.0
	var speed: float = _car.get("speed")
	var dmin: float = _car.get("drift_min_speed")
	var pos: Vector3 = _car.global_position
	var right := _T[_idx].cross(Vector3.UP)
	var e := (pos - _P[_idx]).dot(right)               # + = يمين الخط
	var half_w := maxf(_W[_idx] * 0.5, 3.0)
	var lim := maxf(half_w - 0.75, 1.5)

	if _drift_state == 0:
		_drift_lane_goal = 0.0
		if skill <= 0.0 or _drift_cool > 0.0 or _mistake_slow or speed < dmin + 4.0 or _scrape_t > 0.4 or _atk >= 2 or speed > float(_car.get("max_speed")) * 1.1:
			return
		var cj := -1
		for j in range(_idx, _idx + int(46.0 / LINE_STEP)):
			if not _closed and j >= _N:
				break
			if _K[_wrap(j)] > DRIFT_K:
				cj = j
				break
		if cj < 0:
			return
		var cid := int(posmod(cj, _N) / 12)
		if cid != _planned_cid:
			_planned_cid = cid
			_planned_ok = _eval_corner(cj) and _rng.randf() < skill
		if not _planned_ok:
			return
		var cdir := int(_Kdir[_wrap(cj)])
		_drift_lane_goal = float(cdir) * 0.7 * lim
		var dist := float(cj - _idx) * LINE_STEP
		if dist < DRIFT_ENTER and e * float(cdir) > 0.53 * lim and absf(_target_angle) > deg_to_rad(4.0):
			_drift_dir = cdir
			_drift_press = cdir * int(_steer_sign())
			_drift_state = 1
			_drift_t = 0.0
			_drift_wall = 0.0
			_drift_idx0 = _idx
			if debug_print:
				print("[Bot] بدأ تفحيط ناحية ", "اليمين" if cdir > 0 else "اليسار", " سرعة=", snappedf(speed, 0.1))
		return

	_drift_t += delta
	_drift_lane_goal = 0.0

	if _drift_state == 1:
		# نلف بإصبع واحد لحد ما العربية تأكّد الاتجاه، وبعدين نضيف الإصبع التاني
		if int(_car.get("confirmed_dir")) == _drift_press:
			_drift_state = 2
			_drift_t = 0.0
		elif _drift_t > 0.5 or speed < dmin:
			_end_drift(0.6)
		return

	# ماسك التفحيط
	var kend := 0.0
	for j in range(_idx, _idx + 6):
		kend = maxf(kend, _K[_wrap(j)])
	var done := kend < 0.012 and absf(_target_angle) < deg_to_rad(6.0)
	if _emerg_drift and _emerg_t <= 0.0 and _drift_t > 0.35:
		_end_drift(0.5)
		return
	var inside := e * float(_drift_dir)
	if float(_car.get("_wall_time")) > 0.0:
		_drift_wall += delta
	# زاوية الدورة اللي اتفحّطت من البداية (الدورات الطويلة بتتقسم على مرتين)
	var d_idx := _idx - _drift_idx0
	if _closed and d_idx < -_N / 2:
		d_idx += _N
	var acc_ang := 0.0
	for j in range(0, maxi(d_idx, 0)):
		acc_ang += _K[_wrap(_drift_idx0 + j)] * LINE_STEP
	if acc_ang > DRIFT_ACC_MAX:
		_end_drift(0.35)
		return
	var wall_limit := 4.0 if difficulty >= LEVELS.size() - 1 else 1.2     # الأسطوري بيكمّل التفحيط وهو ماشي جنب الجدار زي اللاعب
	if inside > 0.93 * lim or done or speed < dmin * 0.85 or _drift_t > DRIFT_MAX_T or _drift_wall > wall_limit:
		_end_drift(0.35)


func _end_drift(cooldown: float) -> void:
	if debug_print and _drift_state != 0:
		print("[Bot] خلص التفحيط")
	_drift_state = 0
	_emerg_drift = false
	_drift_cool = cooldown
	_drift_lane_goal = 0.0


# =====================================================
#  الأسطوري: يلحق اللاعب لحد ما يبقى ورا ضهره بسنتيمترات، وبعدين يختار: يسبقه دلوقتي، ولا يستنى غلطته أو فرملته
# =====================================================
func _update_attack(delta: float) -> void:
	_atk_cool = maxf(_atk_cool - delta, 0.0)

	if difficulty < LEVELS.size() - 1 or _player == null:
		_atk = 0
		_atk_w = move_toward(_atk_w, 0.0, 4.0 * delta)
		return

	var pos: Vector3 = _car.global_position
	var tan_i := _T[_idx]
	var right := tan_i.cross(Vector3.UP)
	var pp := _player.global_position
	var rel := pp - pos
	rel.y = 0.0
	var ahead := rel.dot(tan_i)
	var lat := rel.dot(right)
	var d := ahead if absf(_gap) < 25.0 else _gap        # بعيد: مسافة المسار على المضمار كله، قريب: المسافة الفعلية

	# سرعة اللاعب على اتجاه مساره هو (مش اتجاه البوت). لو اللاعب بعيد في دورة تانية، اتجاه البوت كان بيدّي رقم غلط (صغير أو سالب)
	# فالبوت كان يفتكر إن اللاعب بطيء ويبطّأ هو كمان
	var pv := _p_speed
	var cvel: Vector3 = _car.velocity
	var my_v := Vector3(cvel.x, 0.0, cvel.z).dot(tan_i)

	# هبوط سرعة اللاعب (فرملة أو حادث): بنقيسه كل 0.1 ثانية
	if _time - _pd_t >= 0.1:
		if _pd_t > 0.0:
			_p_decel = (_pd_v - pv) / maxf(_time - _pd_t, 0.01)
		_pd_t = _time
		_pd_v = pv

	var half_w := maxf(_W[_idx] * 0.5, 3.0)
	var wall := maxf(half_w - 0.8, 1.0)
	var p_lat := _p_lat

	match _atk:
		0:
			if _atk_cool <= 0.0 and d > 3.5:
				_atk = 1
				if debug_print:
					print("[Bot] لحاق اللاعب: مسافة=", snappedf(d, 1.0), " سرعة مطلوبة=", snappedf(maxf(pv, 0.0) + (d + PASS_MARGIN) / PASS_TIME, 0.1))
		1:
			if d < -2.0:
				_atk = 0
			elif ahead < 4.6 and d < 15.0 and absf(lat) < 4.0:
				# وصلنا ورا اللاعب: نسبقه فورا (مش بنستنى غلطة) على السرعة المحسوبة، من الجنب اللي فيه مساحة أكتر
				_atk = 3
				_atk_t = 0.0
				var room_r1 := wall - p_lat
				var room_l1 := wall + p_lat
				_atk_side = 1 if room_r1 >= room_l1 else -1
				if debug_print:
					print("[Bot] بيسبق اللاعب من ", "اليمين" if _atk_side > 0 else "اليسار")
		2:
			_atk_t += delta
			# أي غلطة من اللاعب (فرملة، خبطة في جدار أو عربية، هبوط سرعة) = نسبقه فورا من غير تفكير
			var hit := _p_decel > 8.0 or bool(_player.get("braking"))
			if float(_player.get("_wall_time")) > 0.0:
				hit = true
			var bc = _player.get("_bump_cd")
			if bc is Dictionary and not (bc as Dictionary).is_empty():
				hit = true
			# كمان لو اللاعب بطيء بوضوح عن سرعتنا القصوى (غلطة في دورة مثلا)
			var top_v := float(_car.get("max_speed")) * (1.0 if full_speed else float(_lvl["top"]))
			var slow := pv < top_v * 0.8 and my_v > pv + 4.0
			if d < -2.0:
				_atk = 0
			elif ahead > 16.0:
				_atk = 1
			elif hit or slow:
				_atk = 3
				_atk_t = 0.0
				var room_r := wall - p_lat
				var room_l := wall + p_lat
				_atk_side = 1 if room_r >= room_l else -1
				if debug_print:
					print("[Bot] بيسبق اللاعب من ", "اليمين" if _atk_side > 0 else "اليسار", " سبب: ", "غلطة/فرملة" if hit else "اللاعب بطيء")
		3:
			_atk_t += delta
			if ahead < -6.0 or _atk_t > 7.0:
				_atk = 0
				_atk_cool = 2.0
				if debug_print:
					print("[Bot] خلّص التخطي")

	# سرعة اللحاق: بتتزود على قد المسافة، وبتساوي سرعة اللاعب لما نبقى على ضهره
	# السرعة المطلوبة = سرعة اللاعب + (المسافة لحد اللاعب + هامش التخطي) / الزمن.
	# مثال: اللاعب بسرعة 40 وبعيد 60 م: 40 + (60+6)/3 = 62 م/ث، وبيدعس عليها لحد ما يعدّيه
	# بتتحدّث كل vreq_interval ثانية (نص ثانية)، وبين التحديثين بتثبت على آخر قيمة. وبتتحدّث فورا لما حالة اللحاق تتغيّر
	_vreq_t -= delta
	if _vreq_t <= 0.0 or _atk != _vreq_atk:
		_vreq_t = vreq_interval
		_vreq_atk = _atk
		_atk_vreq = maxf(pv, 0.0) + (maxf(d, 0.0) + PASS_MARGIN) / PASS_TIME
		if _atk == 3:
			_atk_vreq = maxf(_atk_vreq, pv + 4.0)      # وهو بيسبق: لازم يفضل أسرع من اللاعب بفرق واضح لحد ما يعدّيه
		if debug_print and _atk >= 1:
			print("[Bot] سرعة مطلوبة للسبق=", snappedf(_atk_vreq, 0.1), " مسافة=", snappedf(d, 0.1), " سرعة اللاعب=", snappedf(pv, 0.1))
	var want_gap := 4.2 if (_atk == 2 and _atk_choice == 2) else 3.1
	if _atk == 1 or _atk == 2:
		_atk_vdes = maxf(pv + clampf((d - want_gap) * 0.6, -5.0, 45.0), 5.0)
		if _atk == 1:
			_atk_vdes = _atk_vreq                              # بيدعس على السرعة المحسوبة لحد ما يوصل ويعدّي
	if _atk == 3:
		# التخطي: دعس على السرعة المحسوبة (على الأقل سرعتنا الحالية). لحظة الخروج جنب اللاعب بس بنهدّي شوية
		if absf(lat) < 1.5 and ahead < 4.0:
			_atk_vpass = maxf(my_v, pv + 6.0)
		else:
			_atk_vpass = maxf(maxf(my_v, _atk_vreq), pv + 4.0)

	# الحارة: ورا اللاعب بالظبط، أو جنبه وقت التخطي
	var target := p_lat + (float(_atk_side) * 2.4 if _atk == 3 else 0.0)
	target = clampf(target, -wall, wall)
	_atk_lat = move_toward(_atk_lat, target, (22.0 if _atk == 3 else 12.0) * delta)
	var want_w := 1.0 if (_atk == 2 or _atk == 3 or (_atk == 1 and ahead < 40.0)) else 0.0
	_atk_w = move_toward(_atk_w, want_w, 4.0 * delta)


# =====================================================
#  التفادي الطارئ: عربية قدام فرملت فجأة (حتى لو المسافة ضيقة) = تفادي في آخر لحظة
# =====================================================
func _update_emergency(delta: float) -> void:
	_emerg_cool = maxf(_emerg_cool - delta, 0.0)
	if _emerg_t > 0.0:
		_emerg_t -= delta
		return

	var pos: Vector3 = _car.global_position
	var tan_i := _T[_idx]
	var right := tan_i.cross(Vector3.UP)
	var vel: Vector3 = _car.velocity
	var my_v := Vector3(vel.x, 0.0, vel.z).dot(tan_i)
	var my_lat := (pos - _P[_idx]).dot(right)
	var half_w := maxf(_W[_idx] * 0.5, 3.0)
	var wall := maxf(half_w - 0.8, 1.0)

	var found := false
	var near := 999.0
	var t_lat := 0.0
	var t_v := 0.0

	for n in get_tree().get_nodes_in_group("race_car"):
		if n == _car:
			continue
		var other := n as Node3D
		if other == null:
			continue
		if other == _player and (_atk == 1 or _atk == 2):
			continue
		var rel := other.global_position - pos
		rel.y = 0.0
		var ahead := rel.dot(tan_i)
		var lat := rel.dot(right)
		if ahead < 0.5 or ahead > 45.0 or absf(lat) > 1.9 or ahead >= near:
			continue

		var ov: Vector3 = other.get("velocity")
		var their_v := Vector3(ov.x, 0.0, ov.z).dot(tan_i)

		# فرملة العربية القدامية: بنقيس هبوط سرعتها كل 0.1 ثانية
		var oid := other.get_instance_id()
		if not _other_hist.has(oid):
			_other_hist[oid] = Vector2(_time, their_v)
		else:
			var prev: Vector2 = _other_hist[oid]
			if _time - prev.x >= 0.1:
				_other_decel[oid] = (prev.y - their_v) / (_time - prev.x)
				_other_hist[oid] = Vector2(_time, their_v)

		var clear := ahead - 2.7                     # المسافة بين الصدامين
		var closing := my_v - their_v
		if closing < 2.0:
			continue
		var ttc := clear / closing
		var braking := float(_other_decel.get(oid, 0.0)) > 10.0
		if ttc < 1.1 or (braking and clear < closing * 1.6 + 4.0):
			found = true
			near = ahead
			t_lat = lat
			t_v = their_v

	if found:
		_emerg_seen += delta
	else:
		_emerg_seen = maxf(_emerg_seen - delta * 2.0, 0.0)

	# زمن رد الفعل بيختلف حسب المستوى (الأسهل بيتأخر أكتر)
	if not found or _emerg_seen < float(_lvl["react"]) * 0.8 or _emerg_cool > 0.0:
		return

	var o_lat := my_lat + t_lat
	var room_r := wall - o_lat
	var room_l := wall + o_lat
	var d := 1
	if absf(room_r - room_l) < 0.8:
		d = 1 if my_lat >= o_lat else -1
	else:
		d = 1 if room_r > room_l else -1

	var target := clampf(o_lat + float(d) * 2.5, -wall, wall)
	var maxoff := _max_offset(_idx)
	var base := clampf(_lane_now * maxoff, -maxoff, maxoff)
	_emerg_goal = target - base
	_emerg_t = 1.1
	_emerg_cool = 1.5
	_emerg_seen = 0.0
	_emerg_cap = maxf(t_v + 8.0, 10.0)
	_blk_state = 0
	_blk_w = 0.0

	# المحترف والأسطوري بيفحّطوا في الاتجاه عشان يتفادوا في آخر لحظة
	var skill := float(_lvl["drift"]) if allow_drift else 0.0
	var speed: float = _car.get("speed")
	var dmin: float = _car.get("drift_min_speed")
	var flick := false
	if skill >= 0.75 and speed > dmin + 4.0 and _drift_state == 0 and _rng.randf() < skill:
		_drift_dir = d
		_drift_press = d * int(_steer_sign())
		_drift_state = 1
		_drift_t = 0.0
		_drift_idx0 = _idx
		_emerg_drift = true
		flick = true

	if debug_print:
		print("[Bot] تفادي طارئ ناحية ", "اليمين" if d > 0 else "اليسار", " مسافة=", snappedf(near, 0.1), " تفحيط=", flick)

	_perceive(delta)                                   # نحدّث النقطة المستهدفة فورا


# =====================================================
#  المنافس (اللاعب): اللحاق، المنع، والتباطؤ لو بعيد
# =====================================================
func _update_rival(dt: float, pos: Vector3) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = null
		_player_idx = -1
		_pl_last_idx = -1
		for n in get_tree().get_nodes_in_group("race_car"):
			if n != _car and n.get("is_bot") == false:
				_player = n as Node3D
				break
	if _player == null:
		_gap = 0.0
		return

	var pp := _player.global_position
	if _player_idx < 0:
		_player_idx = _nearest_global(pp)
	else:
		var best := _player_idx
		var best_d := INF
		for o in range(-12, 61):
			var i := _wrap(_player_idx + o)
			var q := _P[i]
			var dd := Vector2(q.x - pp.x, q.z - pp.z).length_squared() + (q.y - pp.y) * (q.y - pp.y) * 0.25
			if dd < best_d:
				best_d = dd
				best = i
		if best_d > 1600.0:
			best = _nearest_global(pp)
		_player_idx = best

	# التقدم التراكمي: البوت واللاعب كل واحد بيعدّ تقدمه على المضمار كله (بما فيه اللفات)،
	# فالبوت دايما عارف اللاعب قدامه ولا ورا ضهره، حتى لو اللاعب سبقه بلفة أو بعيد جدا
	if _bot_last_idx < 0:
		_bot_prog = float(_idx)
	else:
		_bot_prog += float(_idx_delta(_bot_last_idx, _idx))
	_bot_last_idx = _idx
	if _pl_last_idx < 0:
		_pl_prog = _bot_prog + float(_idx_delta(_idx, _player_idx))
	else:
		_pl_prog += float(_idx_delta(_pl_last_idx, _player_idx))
	_pl_last_idx = _player_idx
	_gap = (_pl_prog - _bot_prog) * LINE_STEP

	var right_p := _T[_player_idx].cross(Vector3.UP)
	var lat := (pp - _P[_player_idx]).dot(right_p)
	if dt > 0.0001:
		_p_lat_v = lerpf(_p_lat_v, clampf((lat - _p_lat) / dt, -12.0, 12.0), 0.5)
	_p_lat = lat

	var pv: Vector3 = _player.get("velocity")
	_p_speed = Vector3(pv.x, 0.0, pv.z).dot(_T[_player_idx])


func _update_rubber(delta: float) -> void:
	var rubber := float(_lvl["rubber"])

	if _player == null or rubber <= 0.05:
		_far = false
		_acc_t = 0.0
		_blk_state = 0
		_blk_w = move_toward(_blk_w, 0.0, 3.0 * delta)
		return

	# --- اللاعب بعيد جدا ورانا: "حادث" (تباطؤ + ترنّح بسيط) كل 5 ثواني لحد ما يقرب ---
	if slow_when_ahead and _gap < -FAR_BEHIND:
		_far = true
	elif _gap > -FAR_BEHIND_EXIT or not slow_when_ahead:
		_far = false

	if _far:
		_acc_cool -= delta
		if _acc_cool <= 0.0:
			_acc_cool = 5.0
			_acc_t = 1.0 + rubber
			_mistake_t = 0.5
			_mistake_steer = _rng.randf_range(0.4, 0.8) * rubber * (1.0 if _rng.randf() < 0.5 else -1.0)
			if debug_print:
				print("[Bot] حادث: اللاعب بعيد ", snappedf(-_gap, 1.0), " م")
	else:
		_acc_cool = 2.0
		_acc_t = 0.0
	if _acc_t > 0.0:
		_acc_t -= delta

	# --- منع اللاعب لما يقرب من ورا: شغال 3 لـ 6 ثواني، وبعدين مقفول 3 ثواني، وهكذا ---
	var behind := -_gap
	var my_speed: float = float(_car.get("speed"))
	var can_block := _drift_state == 0 and _drift_lane_goal == 0.0 and not _far

	if _blk_state == 0:
		_blk_cool = maxf(_blk_cool - delta, 0.0)
		_blk_roll_t -= delta
		if can_block and _blk_cool <= 0.0 and _blk_roll_t <= 0.0 and behind > BLOCK_MIN and behind < BLOCK_MAX and _p_speed > my_speed - 5.0:
			_blk_roll_t = 1.0
			if _rng.randf() < rubber:
				_blk_state = 1
				_blk_t = _rng.randf_range(3.0, 6.0)
				var right := _T[_idx].cross(Vector3.UP)
				_blk_lat = (_car.global_position - _P[_idx]).dot(right)
				if debug_print:
					print("[Bot] بدأ منع اللاعب")
	else:
		_blk_t -= delta
		if not can_block or behind < 1.0 or behind > BLOCK_MAX + 10.0 or _blk_t <= 0.0:
			_blk_state = 0
			_blk_cool = 3.0                           # فترة الإيقاف
			_blk_roll_t = 1.0
			if debug_print:
				print("[Bot] وقف المنع 3 ثواني")

	if _blk_state == 1:
		var maxoff := _max_offset(_idx)
		var pred := clampf(_p_lat + _p_lat_v * 0.3, -maxoff, maxoff)
		_blk_lat = move_toward(_blk_lat, pred, 7.0 * delta)
		_blk_w = move_toward(_blk_w, 1.0, 4.0 * delta)
	else:
		_blk_w = move_toward(_blk_w, 0.0, 3.0 * delta)


# =====================================================
#  الغلطات (حسب المستوى)
# =====================================================
func _update_mistakes(delta: float) -> void:
	if _mistake_t > 0.0:
		_mistake_t -= delta
		if _mistake_t <= 0.0:
			_mistake_steer = 0.0
			_mistake_slow = false
		return
	var rate := float(_lvl["mistake"])
	if rate <= 0.0:
		return
	if _rng.randf() < rate * delta:
		_mistake_t = _rng.randf_range(0.4, 1.1)
		if _rng.randf() < 0.65:
			_mistake_steer = _rng.randf_range(0.35, 0.8) * (1.0 if _rng.randf() < 0.5 else -1.0)
		else:
			_mistake_slow = true


# =====================================================
#  المخرجات: ضغطات اليمين واليسار
# =====================================================
func _steer_sign() -> float:
	var s: float = _car.get("steer_sign")
	return 1.0 if s >= 0.0 else -1.0


func _send(left: bool, right: bool) -> void:
	_car.set("bot_left", left)
	_car.set("bot_right", right)


func _drive_output() -> void:
	if _drift_state == 1:
		_send(_drift_press < 0, _drift_press > 0)
		return
	if _drift_state == 2:
		_send(true, true)
		return

	var speed := maxf(absf(float(_car.get("speed"))), 1.0)
	var max_speed: float = _car.get("max_speed")
	var ts: float = _car.get("turn_speed")
	var hturn: float = _car.get("high_speed_turn")
	var ratio := clampf(speed / maxf(max_speed, 1.0), 0.0, 1.0)
	var omega_max := ts * lerpf(1.0, hturn, ratio)

	var noise := float(_lvl["noise"])
	var wobble := noise * (sin(_time * 1.3 + _ph1) * 0.6 + sin(_time * 2.9 + _ph2) * 0.4)

	# لف بمعادلة اللحاق بالنقطة: الانحناء المطلوب = 2 sin(زاوية) / المسافة
	var kappa := 2.0 * sin(_target_angle + wobble * 0.5) / maxf(_look_dist, 1.0)
	var want := kappa * speed / maxf(omega_max, 0.1) + _mistake_steer
	want = clampf(want, -1.0, 1.0) * _steer_sign()

	var cur: float = _car.get("steer_value")
	var band := 0.10

	if absf(want) < 0.05 and absf(cur) <= band:
		_press = 0
	elif want > cur + band:
		_press = 1
	elif want < cur - band:
		if cur > 0.0 and want >= 0.0:
			_press = 0             # نسيب الإصبع عشان اللف يرجع لـ 0 أسرع
		else:
			_press = -1
	elif absf(want) < 0.05:
		_press = 0
	# جوه النطاق: نكمل على آخر ضغطة

	_send(_press < 0, _press > 0)


# =====================================================
#  الإنقاذ: يرجع على المسار لو اتحشر أو ضاع أو وقع
# =====================================================
func _check_rescue(delta: float) -> void:
	if not rescue:
		return
	var pos: Vector3 = _car.global_position
	var fs: float = absf(float(_car.get("forward_speed")))

	# احتكاك مستمر بالجدار
	if float(_car.get("_wall_time")) > 0.0 and fs < 7.0:
		_scrape_t += delta
	else:
		_scrape_t = maxf(_scrape_t - delta * 2.0, 0.0)

	# واقف أو محشور
	if fs < 1.0 and _v_target > 4.0:
		_stuck_t += delta
	else:
		_stuck_t = maxf(_stuck_t - delta * 2.0, 0.0)

	# بعيد عن المسار
	var d_line := Vector2(pos.x - _P[_idx].x, pos.z - _P[_idx].z).length()
	if d_line > maxf(_W[_idx] * 0.5, 4.0) + lost_distance:
		_lost_t += delta
	else:
		_lost_t = maxf(_lost_t - delta, 0.0)

	# الوقوع: أوطى بكتير من المسار حواليه، ومش لامسة الأرض
	var line_y := _P[_idx].y
	for j in range(_idx - 3, _idx + 13):
		line_y = minf(line_y, _P[_wrap(j)].y)
	var fell := pos.y < line_y - maxf(fall_depth, 25.0) and not bool(_car.call("is_grounded"))

	# مراقب التقدم: لو ما اتقدمش على المسار في 6 ثواني (بيلف حوالين نفسه أو محشور) يرجع على المسار
	_prog_t += delta
	var circling := false
	if _prog_t >= 6.0:
		var moved := _idx - _prog_idx
		if _closed and moved < -_N / 2:
			moved += _N
		circling = moved < 4 and _v_target > 4.0
		_prog_idx = _idx
		_prog_t = 0.0

	var reason := ""
	if fell:
		reason = "وقع تحت المسار"
	elif _stuck_t > stuck_time:
		reason = "واقف أو محشور"
	elif _lost_t > 4.0:
		reason = "بعيد عن المسار"

	if reason != "":
		if rescue_log:
			print("[Bot ", _lvl["name"], "] رجوع للمسار، السبب: ", reason, " | idx=", _idx, "/", _N,
				" سرعة=", snappedf(float(_car.get("speed")), 0.1), " مكان=", pos.snapped(Vector3(0.1, 0.1, 0.1)))
		_snap_to_line()


func _snap_to_line() -> void:
	var i := _wrap(_idx - 2)
	var t := _T[i]
	var invert: bool = bool(_car.get("invert_direction"))
	var look := -t if invert else t
	var b := Basis.looking_at(look, Vector3.UP)
	_car.global_transform = Transform3D(b, _P[i] + Vector3.UP * 0.8)
	_car.call("reset_motion")
	_car.set("speed", 8.0)
	_idx = i
	_prog_idx = i
	_prog_t = 0.0
	_stuck_t = 0.0
	_lost_t = 0.0
	_scrape_t = 0.0
	_lane_now = 0.0
	_avoid_off = 0.0
	_press = 0
	_drift_state = 0
	_drift_lane = 0.0
	_drift_lane_goal = 0.0
	_blk_state = 0
	_blk_w = 0.0
	_mistake_t = 0.0
	_mistake_steer = 0.0
	_mistake_slow = false
	_wall_off = 0.0
	_wall_goal = 0.0
	_wall_hold = 0.0
	_wall_block_v = 999.0


# =====================================================
#  رسم المسار للتجربة
# =====================================================
func _draw_debug() -> void:
	var im := _dbg.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var green := Color(0.2, 1.0, 0.3)
	# الخط الأخضر بيمتد على المسار لحد اللاعب: طوله هو نفسه المسافة (_gap) اللي البوت بيقيسها ويلحق بيها ويسبق على أساسها.
	# لو اللاعب قدام: الخط بيطلع قدام لحد اللاعب. لو اللاعب ورا: الخط بيرجع لورا لحد اللاعب
	var fwd_segs := 18
	var back_segs := 0
	if _player != null and _player_idx >= 0:
		var need := int(ceil(absf(_gap) / (LINE_STEP * 2.0)))
		if _gap >= 0.0:
			fwd_segs = clampi(need, 18, 700)
		else:
			back_segs = clampi(need, 0, 700)
	for k in range(0, fwd_segs):
		var a := _P[_wrap(_idx + k * 2)] + Vector3.UP * 0.4
		var b := _P[_wrap(_idx + k * 2 + 2)] + Vector3.UP * 0.4
		im.surface_set_color(green)
		im.surface_add_vertex(a)
		im.surface_set_color(green)
		im.surface_add_vertex(b)
	for k in range(0, back_segs):
		var a2 := _P[_wrap(_idx - k * 2)] + Vector3.UP * 0.4
		var b2 := _P[_wrap(_idx - k * 2 - 2)] + Vector3.UP * 0.4
		im.surface_set_color(green)
		im.surface_add_vertex(a2)
		im.surface_set_color(green)
		im.surface_add_vertex(b2)
	# علامة حمرا رأسية عند مكان اللاعب على الخط (مكانه اللي البوت شايفه)
	if _player != null and _player_idx >= 0:
		var pm := _P[_player_idx]
		var red := Color(1.0, 0.15, 0.15)
		im.surface_set_color(red)
		im.surface_add_vertex(pm + Vector3.UP * 0.4)
		im.surface_set_color(red)
		im.surface_add_vertex(pm + Vector3.UP * 6.0)
	var pos: Vector3 = _car.global_position
	var yel := Color(1.0, 0.9, 0.1)
	im.surface_set_color(yel)
	im.surface_add_vertex(pos + Vector3.UP * 0.7)
	im.surface_set_color(yel)
	im.surface_add_vertex(_target_point + Vector3.UP * 0.7)
	im.surface_end()
