extends Node

# =====================================================================
#  PlayerAssist: مساعد اللاعب في المنعطفات والتفحيط
#  - بيتضاف تلقائي على عربية اللاعب (من car.gd لو player_assist > 0).
#  - بيعرف إن فيه دورة من خط منتصف المسار (TrackCenterline اللي المولّد بيعمله).
#  - لما اللاعب يلف أو يفحّط في دورة: بيهدّي اللف ويقلل الاحتكاك بالجدار بتعديل خفيف جدا (مش بياخد التحكم).
#  - بيسيب اللاعب لو بيلف عكس المساعدة بقوة، وبيقفل نفسه على الطريق المستقيم.
# =====================================================================

const LINE_STEP := 2.0
const MAX_ASSIST := 0.8              # أقصى تعديل لف (راد/ث)

var _car
var _P := PackedVector3Array()
var _W := PackedFloat32Array()
var _T := PackedVector3Array()
var _K := PackedFloat32Array()
var _N := 0
var _closed := false
var _idx := 0
var _ready_line := false
var _try_t := 0.0
var _sm := 0.0


func _ready() -> void:
	_car = get_parent()
	if _car == null or _car.get("assist_yaw") == null:
		set_physics_process(false)


func _wrap(i: int) -> int:
	if _closed:
		return posmod(i, _N)
	return clampi(i, 0, _N - 1)


func _forward_flat() -> Vector3:
	var f: Vector3 = _car.call("get_forward")
	f.y = 0.0
	if f.length() < 0.001:
		return Vector3.FORWARD
	return f.normalized()


func _physics_process(delta: float) -> void:
	if _car == null or bool(_car.get("is_bot")):
		return

	if not _ready_line:
		_try_t -= delta
		if _try_t <= 0.0:
			_try_t = 1.0
			_try_load_line()
		_car.set("assist_yaw", 0.0)
		return

	var strength := float(_car.get("player_assist"))
	var speed: float = float(_car.get("speed"))
	var steer: float = float(_car.get("steer_value"))
	var drifting := bool(_car.get("drifting"))
	var pos: Vector3 = _car.global_position

	_update_progress(pos)

	var target := 0.0
	var steering := absf(steer) > 0.15 or drifting

	if strength > 0.0 and steering and speed > 8.0 and bool(_car.call("is_grounded")):
		var kmax := 0.0
		for j in range(_idx, _idx + 10):
			kmax = maxf(kmax, _K[_wrap(j)])

		var ref := _forward_flat()
		var vel: Vector3 = _car.velocity
		var vh := Vector3(vel.x, 0.0, vel.z)
		if drifting and vh.length() > 6.0:
			ref = vh.normalized()

		# بس لو العربية ماشية في اتجاه خط المسار، ومعاها دورة (أو بتفحّط)
		if ref.dot(_T[_idx]) > 0.3 and (kmax > 0.02 or drifting):
			var right_l := _T[_idx].cross(Vector3.UP)
			var e := (pos - _P[_idx]).dot(right_l)                     # + = يمين الخط
			var half_w := maxf(_W[_idx] * 0.5, 3.0)
			var lim := maxf(half_w - 0.75, 1.5)

			var look := clampf(6.0 + absf(speed) * 0.35, 8.0, 24.0)
			var ti := _wrap(_idx + int(look / LINE_STEP))
			var keep := clampf(e, -0.6 * lim, 0.6 * lim)               # مش بنفرض نص الطريق، بس بنبعد عن الجدار
			var right_t := _T[ti].cross(Vector3.UP)
			var tp := _P[ti] + right_t * keep

			var right := ref.cross(Vector3.UP)
			var to := tp - pos
			to.y = 0.0
			if to.length() > 0.1:
				var a := atan2(to.dot(right), to.dot(ref))
				var v := clampf(1.6 * a, -MAX_ASSIST, MAX_ASSIST)
				# احترام إرادة اللاعب: لو بيلف عكس المساعدة بقوة نقللها
				if steer * v < 0.0 and absf(steer) > 0.5:
					v *= 0.3
				target = v * strength

	_sm = lerpf(_sm, target, 1.0 - exp(-8.0 * delta))
	_car.set("assist_yaw", _sm)


# =====================================================
#  خط المسار (نسخة خفيفة من اللي في BotDriver)
# =====================================================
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

	for _pass in range(6):
		var sm := pp.duplicate()
		for i in range(n):
			if not closed and (i == 0 or i == n - 1):
				continue
			sm[i] = (pp[posmod(i - 1, n)] + pp[i] * 2.0 + pp[posmod(i + 1, n)]) * 0.25
		pp = sm

	_P = pp
	_W = ww
	_N = n
	_closed = closed

	var pos: Vector3 = _car.global_position
	var near := _nearest_global(pos)
	var d_dir := _P[_wrap(near + 1)] - _P[_wrap(near - 1)]
	d_dir.y = 0.0
	if d_dir.length_squared() > 0.0001 and d_dir.normalized().dot(_forward_flat()) < 0.0:
		_P.reverse()
		_W.reverse()
		near = _N - 1 - near
	_idx = near

	_T = PackedVector3Array()
	for i in range(_N):
		var tt := _P[_wrap(i + 1)] - _P[_wrap(i - 1)]
		tt.y = 0.0
		_T.append(tt.normalized() if tt.length_squared() > 0.0001 else Vector3.FORWARD)

	var raw_k := PackedFloat32Array()
	for i in range(_N):
		var ta := _T[_wrap(i - 2)]
		var tb := _T[_wrap(i + 2)]
		raw_k.append(absf(Vector2(ta.x, ta.z).angle_to(Vector2(tb.x, tb.z))) / (4.0 * LINE_STEP))
	_K = PackedFloat32Array()
	for i in range(_N):
		var acc := 0.0
		for o in range(-2, 3):
			acc += raw_k[_wrap(i + o)]
		_K.append(acc / 5.0)

	_ready_line = true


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
	for o in range(-6, 45):
		var i := _wrap(_idx + o)
		var q := _P[i]
		var dd := Vector2(q.x - pos.x, q.z - pos.z).length_squared() + (q.y - pos.y) * (q.y - pos.y) * 0.25
		if dd < best_d:
			best_d = dd
			best = i
	if best_d > 1600.0:
		best = _nearest_global(pos)
	_idx = best
