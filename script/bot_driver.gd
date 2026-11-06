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
#  caution  : أد إيه بياخد الدورات بالنسبة لأقصى سرعة ممكنة فيها (أقل = بيهدّي أكتر. 1 = على الحد)
#  react    : كل كام ثانية بيحدّث نظره للمسار (أقل = أسرع ردة فعل)
#  noise    : عدم ثبات في اللف
#  drift    : احتمال إنه يفحّط في الدورة المناسبة (0 = ما بيفحطش أبدا)
#  mistake  : عدد الغلطات في الثانية (لفة غلط أو تهدئة مفاجئة)
#  look     : بعد النظر قدام (ثواني)
#  wander   : أد إيه بيغيّر الحارة اللي ماشي فيها
# ---------------------------------------------------------------------
const LEVELS := [
	{"name": "سهل جدا", "top": 0.45, "drift": 0.0, "caution": 0.55, "react": 0.22, "noise": 0.30, "mistake": 0.25,  "look": 0.70, "wander": 0.30},
	{"name": "سهل",     "top": 0.62, "drift": 0.0, "caution": 0.70, "react": 0.16, "noise": 0.18, "mistake": 0.12,  "look": 0.60, "wander": 0.30},
	{"name": "متوسط",   "top": 0.90, "drift": 0.30, "caution": 0.82, "react": 0.10, "noise": 0.09, "mistake": 0.05,  "look": 0.48, "wander": 0.28},
	{"name": "محترف",   "top": 0.97, "drift": 0.80, "caution": 0.96, "react": 0.06, "noise": 0.04, "mistake": 0.015, "look": 0.40, "wander": 0.22},
	{"name": "أسطوري",  "top": 1.00, "drift": 1.00, "caution": 1.00, "react": 0.03, "noise": 0.00, "mistake": 0.0,   "look": 0.34, "wander": 0.18},
]

# حارات البوتات (نسبة من عرض الطريق المتاح): كل بوت بياخد حارة مختلفة حسب ترتيبه
const LANE_SLOTS: Array[float] = [-0.5, 0.5, 0.0, -0.7, 0.7, -0.25, 0.25, -0.6, 0.6]
const LANE_MAX := 0.7
const LINE_STEP := 2.0

# --- التفحيط: بيدخل الدورة من الجنب الداخلي، ويبدأ قبلها بـ 14 م، ويخرج لما تخلص ---
const DRIFT_K := 0.035
const DRIFT_ENTER := 14.0
const DRIFT_MAX_T := 3.0

enum Mode { WAIT, DRIVE }

@export_group("Bot")
@export_enum("سهل جدا", "سهل", "متوسط", "محترف", "أسطوري") var difficulty := 2
@export var active := true                      # شغّال
@export var start_delay := 0.0                  # ثواني ينتظرها قبل ما يتحرك (أو استدعي start_race())
@export_range(-1.0, 1.0, 0.05) var lane_bias := 0.0   # حارة ثابتة للبوت (0 = تلقائي حسب ترتيبه)
@export var random_lane := true
@export var allow_drift := true                 # تفحيط البوت في الدورات (حسب المستوى)
@export var full_speed := true                  # سرعة البوت القصوى = سرعة اللاعب (المستوى بيفرق في اللفات والأخطاء والتفحيط)
@export var follow_car_settings := true         # يقرأ المستوى والإعدادات من العربية (مجموعة Bot على الـ root)
@export var strip_extras := true                # يمسح الكاميرا والإضاءة والبيئة لو العربية منسوخة من car.tscn

@export_group("Safety")
@export var rescue := true                      # لو اتحشر أو خرج برا المسار أو وقع: يرجع على المسار تلقائي
@export var fall_depth := 15.0                  # الوقوع بالمتر تحت المسار
@export var stuck_time := 2.5                   # لو واقف المدة دي يرجع على المسار
@export var lost_distance := 10.0               # بعد كام متر من منتصف المسار يعتبر ضايع
@export var rescue_log := true                  # يطبع في Output سبب أي رجوع للمسار (مهم لو حصل رجوع من غير سبب)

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

	var speed := absf(float(_car.get("speed")))
	_look_dist = clampf(5.0 + speed * float(_lvl["look"]), 6.0, 36.0)
	var ti := _wrap(_idx + int(_look_dist / LINE_STEP))

	# الحارة بتضيق عند الدورات عشان البوت ما يخبطش في الجدار الخارجي
	var kmax := 0.0
	for j in range(_idx, _idx + int(_look_dist / LINE_STEP) + 1):
		kmax = maxf(kmax, _K[_wrap(j)])
	var squeeze := clampf(1.0 - (kmax - 0.008) * 35.0, 0.0, 1.0)

	var maxoff := _max_offset(ti)
	var lane_m := clampf(_lane_now * maxoff * squeeze + _avoid_off, -maxoff, maxoff)

	# بعيد عن المسار: نروح لأقرب نقطة عليه بدل ما ندور حواليه
	var d_line := Vector2(pos.x - _P[_idx].x, pos.z - _P[_idx].z).length()
	if d_line > 5.0:
		ti = _wrap(_idx + 3)
		lane_m = 0.0

	# إزاحة التفحيط: قبل الدورة بنقرّب للجنب الداخلي
	var half_t := maxf(_W[ti] * 0.5, 3.0)
	lane_m = clampf(lane_m + _drift_lane, -(half_t - 0.9), half_t - 0.9)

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
#  السرعة: سقف حسب انحناء المسار قدام العربية
# =====================================================
func _plan_speed() -> void:
	var max_speed: float = _car.get("max_speed")
	var speed: float = _car.get("speed")
	var boost := 1.0
	if float(_car.get("boost_timer")) > 0.0:
		boost = float(_car.get("boost_mult_now"))
	var top_frac := 1.0 if full_speed else float(_lvl["top"])
	var top := max_speed * top_frac * boost
	var ts: float = _car.get("turn_speed")
	var hturn: float = _car.get("high_speed_turn")
	var dmult: float = _car.get("drift_turn_mult")
	var skill := float(_lvl["drift"]) if allow_drift else 0.0
	ts *= lerpf(1.0, dmult, skill)             # المفحّط بيلف أسرع
	var caution := float(_lvl["caution"])
	var ab := float(_car.get("brake_decel")) * 0.75       # نفس القيمة اللي اتجربت في المحاكاة

	var ahead_v := top
	for k in range(0, 36):
		var kap := _K[_wrap(_idx + k)]
		var r := 1.0 / maxf(kap, 0.0006)
		var vs := ts * r / (1.0 + ts * r * (1.0 - hturn) / maxf(max_speed, 1.0))
		var v_allow := minf(top, vs * caution)
		var s_eff := maxf(float(k) * LINE_STEP - maxf(speed, 0.0) * 0.35, 0.0)
		ahead_v = minf(ahead_v, sqrt(v_allow * v_allow + 2.0 * ab * s_eff))

	_v_target = maxf(ahead_v, 9.0)

	if _mistake_slow:
		_v_target = minf(_v_target, speed * 0.6)
	if _avoid_block_v < 900.0:
		_v_target = minf(_v_target, _avoid_block_v)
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
	return ang > 0.6 and ang < 2.3 and not chic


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
		if skill <= 0.0 or _drift_cool > 0.0 or _mistake_slow or speed < dmin + 4.0 or _scrape_t > 0.4:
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
	var inside := e * float(_drift_dir)
	if float(_car.get("_wall_time")) > 0.0:
		_drift_wall += delta
	if inside > 0.93 * lim or done or speed < dmin * 0.85 or _drift_t > DRIFT_MAX_T or _drift_wall > 1.2:
		_end_drift(0.35)


func _end_drift(cooldown: float) -> void:
	_drift_state = 0
	_drift_cool = cooldown
	_drift_lane_goal = 0.0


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
	if fs < 1.5 and _v_target > 4.0:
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
	var fell := pos.y < line_y - fall_depth and not bool(_car.call("is_grounded"))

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
	elif circling:
		reason = "ما اتقدمش على المسار"
	elif _stuck_t > stuck_time:
		reason = "واقف أو محشور"
	elif _scrape_t > 3.5:
		reason = "احتكاك طويل بالجدار"
	elif _lost_t > 3.0:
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
	_mistake_t = 0.0
	_mistake_steer = 0.0
	_mistake_slow = false


# =====================================================
#  رسم المسار للتجربة
# =====================================================
func _draw_debug() -> void:
	var im := _dbg.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var green := Color(0.2, 1.0, 0.3)
	for k in range(0, 18):
		var a := _P[_wrap(_idx + k * 2)] + Vector3.UP * 0.4
		var b := _P[_wrap(_idx + k * 2 + 2)] + Vector3.UP * 0.4
		im.surface_set_color(green)
		im.surface_add_vertex(a)
		im.surface_set_color(green)
		im.surface_add_vertex(b)
	var pos: Vector3 = _car.global_position
	var yel := Color(1.0, 0.9, 0.1)
	im.surface_set_color(yel)
	im.surface_add_vertex(pos + Vector3.UP * 0.7)
	im.surface_set_color(yel)
	im.surface_add_vertex(_target_point + Vector3.UP * 0.7)
	im.surface_end()
