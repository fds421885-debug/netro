@tool
extends CanvasLayer

# =========================================================
# RACE HUD  (Godot 4.x)  -  ثيم كوميكس أزرق/أصفر/أبيض (روح Miles Morales: جرافيتي، هاف تون، جليتش)
# ---------------------------------------------------------
# بيعمل:
#   - فوق اليمين: "عدد اللفات المطلوبة" + العداد (0/3 → 3/3) + شريط تقدم بالنسبة المئوية + الوقت + المركز
#   - فوق في النص: رادار على شكل الحلبة بالظبط، فيه خط النهاية + مكانك + مكان البوتات
#   - خط النهاية = نفس خط البداية (علامة StartPoint اللي بتحطها أداة TrackMaps)
#   - لما تكمّل اللفات: شاشة "لقد فزت!" بأنيميشن + كونفيتي + زر المرحلة التالية
#
# الاستخدام: ضيف العقدة دي (CanvasLayer) في المشهد، اكتب "عدد اللفات المطلوبة"، اختار "المرحلة التالية"،
# واضغط "إنشاء الواجهة" عشان تشوف الشكل في المحرر. في اللعبة بتتبني الواجهة وتشتغل لوحدها.
# =========================================================

const UI_NAME := "_RACE_UI"

const C_YELLOW := Color("ffd60a")
const C_BLUE := Color("1f6bff")
const C_BLUE_DARK := Color("0b2a7a")
const C_NAVY := Color("06122e")
const C_WHITE := Color("f7f7f7")
const C_CYAN := Color("5cc8ff")
const C_GOLD := Color("ffd60a")
const C_GREY := Color("a9b8de")


# =========================================================
# إعدادات (بالعربي)
# =========================================================
@export_group("السباق")

## عدد اللفات المطلوبة عشان تخلّص السباق
@export_range(1, 50, 1) var عدد_اللفات_المطلوبة: int = 3

## المرحلة (السين) اللي هتفتح لما تضغط زر "المرحلة التالية". اسحب ملف المشهد هنا
@export var المرحلة_التالية: PackedScene

## الصفحة الرئيسية اللي يرجّعك لها زر "العودة للصفحة الرئيسية" في شاشة الخسارة. اسحب ملف المشهد هنا
@export var الصفحة_الرئيسية: PackedScene

## لو شغّال: أول ما أي بوت يخلّص اللفات قبلك تظهر شاشة "لقد خسرت" على طول
@export var الخسارة_لما_بوت_يفوز: bool = true

## لو شغّال: "لقد فزت" بتظهر بس لو خلّصت أول واحد. لو مقفول: بتظهر أول ما تخلّص اللفات
@export var الفوز_يتطلب_المركز_الأول: bool = true

## يوقف اللعبة وقت ظهور شاشة النهاية
@export var إيقاف_اللعبة_عند_النهاية: bool = true

@export_group("إنشاء الواجهة")

## اضغط عشان تبني الواجهة وتشوفها في المحرر (في اللعبة بتتبني لوحدها)
@export var إنشاء_الواجهة: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_build_ui")
		إنشاء_الواجهة = false

@export var حذف_الواجهة: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_remove_ui")
		حذف_الواجهة = false

@export_group("الربط")

## علامة خط البداية/النهاية (Marker3D). لو فاضية بيدوّر على StartPoint لوحده
@export var خط_النهاية: Node3D

## أقل نسبة من طول المضمار لازم تقطعها عشان اللفة تتحسب (عشان ما حدش يغش بالرجوع قدام الخط)
@export_range(0.2, 0.95, 0.05) var نسبة_اللفة_الصحيحة: float = 0.6

@export_group("الشكل")

@export_range(0.5, 3.0, 0.05) var حجم_الواجهة: float = 1.0
@export var إظهار_الرادار: bool = true
@export var حجم_الرادار: Vector2 = Vector2(230, 150)

## عداد السرعة (أعلى اليمين تحت لوحة اللفات)
@export var إظهار_العداد: bool = true

## آخر رقم على العداد بالكيلومتر/ساعة. 0 = تلقائي (من أقصى سرعة للسيارة مع البوست)
@export var أقصى_سرعة_العداد: float = 0.0

## خط عربي (اختياري). لو فاضي بيستخدم خط النظام
@export var الخط: Font

@export_group("النصوص")
@export var نص_العنوان: String = "عدد اللفات المطلوبة"
@export var نص_الفوز: String = "لقد فزت!"
@export var نص_الانتهاء: String = "انتهى السباق"  # (قديم - ما عاد يُستخدم)
@export var نص_وحدة_السرعة: String = "كم/س"
@export var نص_الخسارة: String = "لقد خسرت"
@export var نص_إعادة_المحاولة: String = "أعد المحاولة"
@export var نص_الصفحة_الرئيسية: String = "العودة للصفحة الرئيسية"
@export var نص_المرحلة_التالية: String = "المرحلة التالية"
@export var نص_الإعادة: String = "إعادة السباق"


# =========================================================
# Inner classes
# =========================================================
class WebCorner extends Control:
	var line_color := Color(1, 1, 1, 0.22)
	var rings := 5
	var rays := 6

	func _draw() -> void:
		var o := Vector2.ZERO
		var rmax := minf(size.x, size.y)
		var dirs: Array[Vector2] = []

		for i in range(rays + 1):
			var a := (PI * 0.5) * float(i) / float(rays)
			dirs.append(Vector2(cos(a), sin(a)))

		for d in dirs:
			draw_line(o, d * rmax, line_color, 1.0, true)

		for k in range(1, rings + 1):
			var r := rmax * float(k) / float(rings)

			for i in range(dirs.size() - 1):
				var a := dirs[i] * r
				var b := dirs[i + 1] * r
				var mid := (a + b) * 0.5
				mid -= mid.normalized() * (r * 0.09)
				draw_polyline(PackedVector2Array([a, mid, b]), line_color, 1.0, true)


class Minimap extends Control:
	const YELLOW := Color("ffd60a")
	const BLUE := Color("1f6bff")
	const NAVY := Color("06122e")

	var pts := PackedVector2Array()
	var closed := true
	var finish_pos := Vector2.ZERO
	var finish_dir := Vector2.RIGHT
	var finish_idx := 0
	var lap_frac := 0.0
	var cars: Array = []
	var title := "الرادار"
	var scale_k := 1.0
	var t := 0.0
	var _bmin := Vector2.ZERO
	var _bmax := Vector2.ONE

	func set_track(p3: PackedVector3Array, is_closed: bool, fpos: Vector3, fdir: Vector3) -> void:
		pts = PackedVector2Array()

		for p in p3:
			pts.append(Vector2(p.x, p.z))

		closed = is_closed
		finish_pos = Vector2(fpos.x, fpos.z)
		finish_dir = Vector2(fdir.x, fdir.z).normalized() if Vector2(fdir.x, fdir.z).length() > 0.01 else Vector2.RIGHT

		finish_idx = 0
		var bd := INF

		for i in range(pts.size()):
			var d := pts[i].distance_squared_to(finish_pos)

			if d < bd:
				bd = d
				finish_idx = i

		if pts.size() > 0:
			_bmin = pts[0]
			_bmax = pts[0]

			for p in pts:
				_bmin = Vector2(minf(_bmin.x, p.x), minf(_bmin.y, p.y))
				_bmax = Vector2(maxf(_bmax.x, p.x), maxf(_bmax.y, p.y))

		queue_redraw()

	func _map(p: Vector2) -> Vector2:
		var m := 20.0 * scale_k
		var top := 26.0 * scale_k
		var avail := Vector2(size.x - m * 2.0, size.y - top - m)
		var bs := (_bmax - _bmin)
		bs.x = maxf(bs.x, 1.0)
		bs.y = maxf(bs.y, 1.0)
		var sc := minf(avail.x / bs.x, avail.y / bs.y)
		var center := (_bmin + _bmax) * 0.5
		var origin := Vector2(size.x * 0.5, top + avail.y * 0.5)
		return (p - center) * sc + origin

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cut := 16.0 * scale_k
		var poly := PackedVector2Array([
			Vector2(0, 0), Vector2(w - cut, 0), Vector2(w, cut), Vector2(w, h), Vector2(cut, h), Vector2(0, h - cut),
		])

		# ظل أزرق صلب + خلفية + إطار
		var sh := PackedVector2Array()

		for p in poly:
			sh.append(p + Vector2(5, 5) * scale_k)

		draw_colored_polygon(sh, BLUE)
		draw_colored_polygon(poly, Color(NAVY.r, NAVY.g, NAVY.b, 0.9))
		var border := poly.duplicate()
		border.append(poly[0])
		draw_polyline(border, YELLOW, 3.0 * scale_k, true)

		# شريط العنوان
		var tag := PackedVector2Array([
			Vector2(0, 0), Vector2(96 * scale_k, 0), Vector2(84 * scale_k, 20 * scale_k), Vector2(0, 20 * scale_k),
		])
		draw_colored_polygon(tag, YELLOW)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(10 * scale_k, 15 * scale_k), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * scale_k), NAVY)

		if pts.size() < 2:
			return

		var mp := PackedVector2Array()

		for p in pts:
			mp.append(_map(p))

		if closed:
			mp.append(mp[0])

		# الحلبة: حدود كحلي + جسم فاتح + (الجزء اللي قطعته في اللفة بالأصفر)
		draw_polyline(mp, Color(NAVY.r, NAVY.g, NAVY.b, 0.95), 11.0 * scale_k, true)
		draw_polyline(mp, Color(0.82, 0.84, 0.9, 0.95), 6.0 * scale_k, true)

		if lap_frac > 0.005 and closed:
			var n := pts.size()
			var cnt := int(float(n) * clampf(lap_frac, 0.0, 1.0))
			var prog := PackedVector2Array()

			for i in range(cnt + 1):
				prog.append(_map(pts[(finish_idx + i) % n]))

			if prog.size() > 1:
				draw_polyline(prog, YELLOW, 6.0 * scale_k, true)

		# خط النهاية: مربعات أبيض/أسود عمودية على الاتجاه
		var fp := _map(finish_pos)
		var perp := Vector2(-finish_dir.y, finish_dir.x)
		var seg := 4.5 * scale_k

		for i in range(-3, 3):
			var a := fp + perp * (float(i) * seg)
			var b := fp + perp * (float(i + 1) * seg)
			draw_line(a, b, Color.WHITE if i % 2 == 0 else BLUE, 5.0 * scale_k)

		# البوتات
		for c in cars:
			var d := c as Dictionary

			if bool(d["player"]):
				continue

			var p := _map(d["p"] as Vector2)
			var done := bool(d["done"])
			draw_circle(p, 6.2 * scale_k, NAVY)
			draw_circle(p, 4.4 * scale_k, Color("8d8f99") if done else BLUE)

		# اللاعب: دائرة بيضا + حلقة صفرا نابضة + سهم الاتجاه
		for c in cars:
			var d := c as Dictionary

			if not bool(d["player"]):
				continue

			var p := _map(d["p"] as Vector2)
			var dir: Vector2 = d["dir"]
			var pulse := 1.0 + 0.25 * sin(t * 6.0)
			draw_arc(p, 11.0 * scale_k * pulse, 0.0, TAU, 28, Color(YELLOW.r, YELLOW.g, YELLOW.b, 0.6), 2.5 * scale_k, true)
			draw_circle(p, 7.4 * scale_k, YELLOW)
			draw_circle(p, 5.2 * scale_k, Color.WHITE)

			if dir.length() > 0.01:
				var f := dir.normalized()
				var l := Vector2(-f.y, f.x)
				var tip := p + f * 14.0 * scale_k
				var base := p + f * 7.0 * scale_k
				draw_colored_polygon(PackedVector2Array([tip, base + l * 4.5 * scale_k, base - l * 4.5 * scale_k]), YELLOW)


class Speedo extends Control:
	const YELLOW := Color("ffd60a")
	const BLUE := Color("1f6bff")
	const NAVY := Color("06122e")
	const CYAN := Color("5cc8ff")
	const GREY := Color("a9b8de")

	var scale_k := 1.0
	var speed_kmh := 0.0
	var max_kmh := 200.0
	var boost := false
	var drift_level := 0
	var title_text := "السرعة"
	var unit_text := "كم/س"
	var boost_text := "بوست"
	var font: Font = null
	var t := 0.0
	var _shown := 0.0

	func _process(delta: float) -> void:
		t += delta
		_shown = lerpf(_shown, speed_kmh, 1.0 - exp(-9.0 * delta))
		queue_redraw()

	func _draw() -> void:
		var k := scale_k
		var w := size.x
		var h := size.y
		var f: Font = font if font != null else ThemeDB.fallback_font

		# ظل أزرق صلب + خلفية كحلي + إطار أصفر (قصّات معاكسة لقصّات الرادار)
		var cut := 14.0 * k
		var poly := PackedVector2Array([
			Vector2(cut, 0), Vector2(w, 0), Vector2(w, h - cut), Vector2(w - cut, h), Vector2(0, h), Vector2(0, cut),
		])
		var sh := PackedVector2Array()

		for p in poly:
			sh.append(p + Vector2(5, 5) * k)

		draw_colored_polygon(sh, BLUE)
		draw_colored_polygon(poly, Color(NAVY.r, NAVY.g, NAVY.b, 0.92))
		var border := poly.duplicate()
		border.append(poly[0])
		draw_polyline(border, YELLOW, 3.0 * k, true)

		# ---------------- القوس ----------------
		var c := Vector2(78.0, 72.0) * k
		var r := 54.0 * k
		var a0 := deg_to_rad(150.0)
		var sweep := deg_to_rad(240.0)
		var ratio := clampf(_shown / maxf(max_kmh, 1.0), 0.0, 1.0)

		draw_circle(c, r - 8.0 * k, Color(0.03, 0.08, 0.2, 0.85))
		draw_arc(c, r, a0, a0 + sweep, 72, Color(0.12, 0.24, 0.55, 0.55), 9.0 * k, true)

		# حلقة خارجية رفيعة: أزرق ثم أصفر في آخر المدى
		draw_arc(c, r + 9.0 * k, a0, a0 + sweep * 0.82, 56, BLUE, 2.0 * k, true)
		draw_arc(c, r + 9.0 * k, a0 + sweep * 0.82, a0 + sweep, 16, YELLOW, 2.0 * k, true)

		if ratio > 0.004:
			var n := maxi(int(ratio * 72.0), 2)
			var pts := PackedVector2Array()
			var cols := PackedColorArray()

			for i in range(n + 1):
				var u := float(i) / float(n)
				var a := a0 + sweep * ratio * u
				pts.append(c + Vector2(cos(a), sin(a)) * r)
				cols.append(BLUE.lerp(YELLOW, clampf(ratio * u * 1.15, 0.0, 1.0)))

			if boost:
				var gl := 0.25 + 0.15 * sin(t * 12.0)
				draw_arc(c, r, a0, a0 + sweep * ratio, 48, Color(CYAN.r, CYAN.g, CYAN.b, gl), 17.0 * k, true)

			draw_polyline_colors(pts, cols, 9.0 * k, true)

		# ---------------- العلامات والأرقام ----------------
		var minor := 10.0
		var major := 40.0 if max_kmh > 120.0 else 20.0
		var steps := int(floor(max_kmh / minor + 0.001))

		for i in range(steps + 1):
			var v := float(i) * minor
			var a := a0 + sweep * (v / maxf(max_kmh, 1.0))
			var d := Vector2(cos(a), sin(a))
			var is_major := fmod(v, major) < 0.001
			var tick_len := (13.0 if is_major else 7.0) * k
			var tick_col := Color(1, 1, 1, 0.9) if is_major else Color(1, 1, 1, 0.35)
			draw_line(c + d * (r - 7.0 * k), c + d * (r - 7.0 * k - tick_len), tick_col, (2.0 if is_major else 1.0) * k, true)

			if is_major:
				var txt := str(int(v))
				var fs := int(9.0 * k)
				var tsz := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				var lp := c + d * (r - 27.0 * k)
				draw_string(f, lp + Vector2(-tsz.x * 0.5, tsz.y * 0.3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREY)

		# ---------------- العقرب ----------------
		var na := a0 + sweep * ratio
		var nd := Vector2(cos(na), sin(na))
		draw_line(c - nd * 9.0 * k, c + nd * (r - 12.0 * k), NAVY, 6.0 * k, true)
		draw_line(c - nd * 9.0 * k, c + nd * (r - 12.0 * k), YELLOW, 3.0 * k, true)
		draw_circle(c, 8.0 * k, NAVY)
		draw_circle(c, 6.0 * k, YELLOW)
		draw_circle(c, 2.5 * k, NAVY)

		# ---------------- القراءة الرقمية ----------------
		var rx := 138.0 * k
		var rw := w - rx - 14.0 * k
		var num := str(int(round(_shown)))
		var big := int(44.0 * k)
		var num_col := YELLOW if ratio > 0.85 else Color.WHITE

		draw_string(f, Vector2(rx, 26.0 * k), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * k), GREY)
		draw_string_outline(f, Vector2(rx, 68.0 * k), num, HORIZONTAL_ALIGNMENT_RIGHT, rw, big, int(5.0 * k), NAVY)
		draw_string(f, Vector2(rx, 68.0 * k), num, HORIZONTAL_ALIGNMENT_RIGHT, rw, big, num_col)
		draw_string(f, Vector2(rx, 90.0 * k), unit_text, HORIZONTAL_ALIGNMENT_RIGHT, rw, int(14.0 * k), GREY)

		# خط فاصل صغير
		draw_rect(Rect2(rx, 98.0 * k, rw, 2.0 * k), Color(BLUE.r, BLUE.g, BLUE.b, 0.8))

		# ---------------- درجات التفحيط (3 مؤشرات) ----------------
		var pw := 24.0 * k
		var ph := 8.0 * k
		var gap := 6.0 * k
		var px := w - 14.0 * k - (pw * 3.0 + gap * 2.0)

		for i in range(3):
			var lit := drift_level > i
			var o := Vector2(px + float(i) * (pw + gap), 110.0 * k)
			var q := PackedVector2Array([
				o + Vector2(4.0 * k, 0), o + Vector2(pw, 0), o + Vector2(pw - 4.0 * k, ph), o + Vector2(0, ph),
			])
			var qc := Color(0.12, 0.24, 0.55, 0.7)

			if lit:
				qc = CYAN if boost else YELLOW

			draw_colored_polygon(q, qc)

		# ---------------- شارة البوست ----------------
		if boost:
			var pulse := 0.75 + 0.25 * sin(t * 14.0)
			var bw := 56.0 * k
			var bh := 20.0 * k
			var bx := w - 14.0 * k - bw
			var by := 10.0 * k
			var pill := PackedVector2Array([
				Vector2(bx + 6.0 * k, by), Vector2(bx + bw, by), Vector2(bx + bw - 6.0 * k, by + bh), Vector2(bx, by + bh),
			])
			draw_colored_polygon(pill, Color(YELLOW.r, YELLOW.g, YELLOW.b, pulse))
			draw_string(f, Vector2(bx, by + 15.0 * k), boost_text, HORIZONTAL_ALIGNMENT_CENTER, bw, int(12.0 * k), NAVY)


# =========================================================
# STATE
# =========================================================
var _k := 1.0
var _ui: Control
var _ui_ready := false

var _laps_panel: Control
var _lap_value: Label
var _lap_ghost_r: Label
var _lap_ghost_c: Label
var _bar_fill: ColorRect
var _bar_w := 100.0
var _pct_label: Label
var _time_label: Label
var _rank_label: Label
var _radar: Minimap
var _speedo: Speedo
var _toast: Control
var _toast_label: Label

var _result: Control
var _r_dim: ColorRect
var _r_rays: ColorRect
var _r_card: Control
var _r_flash: ColorRect
var _r_head: Label
var _r_head_r: Label
var _r_head_c: Label
var _r_sub: Label
var _r_time: Label
var _r_best: Label
var _r_laps: Label
var _r_btn_next: Button
var _r_btn_again: Button
var _r_conf_a: CPUParticles2D
var _r_conf_b: CPUParticles2D
var _r_rows: Array = []
var _r_btn_menu: Button
var _r_card_bg: Panel
var _r_shadow: ColorRect
var _r_stripe: Polygon2D
var _r_div: ColorRect
var _r_ht: ColorRect
var _r_win := true
var _r_rays_mat: ShaderMaterial
var _r_ring: ColorRect
var _r_ring_mat: ShaderMaterial
var _r_ash: CPUParticles2D
var _r_bar_top: ColorRect
var _r_bar_bot: ColorRect
var _r_bar_lines: Array = []
var _r_card_rest := Vector2.ZERO
var _r_btn_base_y := 0.0
var _pulse_started := false
var _scale_mul := 1.0
var _result_shown := false

# race logic
var _pts3 := PackedVector3Array()
var _closed := true
var _track_len := 0.0
var _gate_pos := Vector3.ZERO
var _gate_fwd := Vector3.FORWARD
var _gate_right := Vector3.RIGHT
var _gate_half := 14.0
var _track_ok := false
var _states := {}
var _t := 0.0
var _scan_t := 0.0
var _finish_order := 0
var _race_t0 := -1.0
var _shown_laps := -1
var _shown_pct := -1.0
var _bar_tween: Tween
var _player_state: Dictionary = {}


# =========================================================
# LIFECYCLE
# =========================================================
func _ready() -> void:
	if Engine.is_editor_hint():
		return

	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _ui_ready:
		return

	_t += delta

	if get_tree().paused and not _result_shown:
		return

	if not _result_shown:
		_scan_t -= delta

		if _scan_t <= 0.0:
			_scan_t = 0.5

			if not _track_ok:
				_find_track()

			if _track_ok:
				_register_cars()

		if _track_ok:
			_update_cars(delta)

	# بعد الخسارة نجمّد الأرقام (الوقت واللفات) عشان ما تكمل تتحرك ورا الشاشة
	if _result_shown and not _r_win:
		return

	_update_ui()


# =========================================================
# TRACK / GATE
# =========================================================
func _scene_root() -> Node:
	if Engine.is_editor_hint() and is_inside_tree():
		return get_tree().edited_scene_root

	return get_tree().current_scene


func _find_track() -> void:
	var root := _scene_root()

	if root == null:
		return

	var lines := root.find_children("TrackCenterline", "Node3D", true, false)

	if lines.is_empty():
		return

	var line := lines[0] as Node
	_pts3 = line.get_meta("points", PackedVector3Array())
	_closed = bool(line.get_meta("closed", false))

	if _pts3.size() < 4:
		return

	_track_len = 0.0

	for i in range(_pts3.size() - 1):
		_track_len += Vector2(_pts3[i + 1].x - _pts3[i].x, _pts3[i + 1].z - _pts3[i].z).length()

	if _closed:
		_track_len += Vector2(_pts3[0].x - _pts3[_pts3.size() - 1].x, _pts3[0].z - _pts3[_pts3.size() - 1].z).length()

	var widths: PackedFloat32Array = line.get_meta("widths", PackedFloat32Array())

	if widths.size() > 0:
		var sum := 0.0

		for w in widths:
			sum += w

		_gate_half = clampf(sum / float(widths.size()) * 0.5 + 6.0, 8.0, 40.0)

	# بوابة خط النهاية = نفس خط البداية
	var marker: Node3D = خط_النهاية

	if marker == null:
		marker = root.find_child("StartPoint", true, false) as Node3D

	if marker != null:
		_gate_pos = marker.global_position
		var f := -marker.global_transform.basis.z
		f.y = 0.0
		_gate_fwd = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	else:
		_gate_pos = _pts3[0]
		var d := _pts3[mini(3, _pts3.size() - 1)] - _pts3[0]
		d.y = 0.0
		_gate_fwd = d.normalized() if d.length() > 0.01 else Vector3.FORWARD

	_gate_right = _gate_fwd.cross(Vector3.UP).normalized()
	_track_ok = true

	if _radar != null:
		_radar.set_track(_pts3, _closed, _gate_pos, _gate_fwd)


func _register_cars() -> void:
	for n in get_tree().get_nodes_in_group("race_car"):
		var car := n as Node3D

		if car == null:
			continue

		var id := car.get_instance_id()

		if _states.has(id):
			continue

		var p := car.global_position
		var d := (p - _gate_pos).dot(_gate_fwd) if _track_ok else 0.0
		var is_player := not bool(car.get("is_bot"))

		_states[id] = {
			"car": car,
			"player": is_player,
			"last": p,
			"last_d": d,
			"phase": "pre" if d < 0.0 else "run",
			"dist": 0.0,
			"laps": 0,
			"lap_t0": _t,
			"best": INF,
			"done": false,
			"order": 0,
			"finish_t": 0.0,
		}

		if is_player:
			_player_state = _states[id]

			if d >= 0.0 and _race_t0 < 0.0:
				_race_t0 = _t


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _update_cars(delta: float) -> void:
	var cars_info: Array = []
	var finished_now: Array = []

	for id in _states.keys():
		var st: Dictionary = _states[id]
		var car := st["car"] as Node3D

		if car == null or not is_instance_valid(car):
			continue

		var p := car.global_position
		var rel := p - _gate_pos
		var d := rel.dot(_gate_fwd)
		var lat := rel.dot(_gate_right)

		if not bool(st["done"]):
			st["dist"] = float(st["dist"]) + _flat_dist(p, st["last"])

			var crossed := float(st["last_d"]) < 0.0 and d >= 0.0 and absf(float(st["last_d"])) < 45.0 and absf(lat) < _gate_half

			if crossed:
				if st["phase"] == "pre":
					st["phase"] = "run"
					st["dist"] = 0.0
					st["lap_t0"] = _t

					if bool(st["player"]) and _race_t0 < 0.0:
						_race_t0 = _t
				elif float(st["dist"]) >= _track_len * نسبة_اللفة_الصحيحة:
					st["laps"] = int(st["laps"]) + 1
					var lt := _t - float(st["lap_t0"])
					st["best"] = minf(float(st["best"]), lt)
					st["lap_t0"] = _t
					st["dist"] = 0.0

					if int(st["laps"]) >= عدد_اللفات_المطلوبة:
						st["done"] = true
						_finish_order += 1
						st["order"] = _finish_order
						st["finish_t"] = _t
						finished_now.append(st)

		st["last"] = p
		st["last_d"] = d

		var fwd := Vector3.FORWARD

		if car.has_method("get_forward"):
			fwd = car.call("get_forward")

		cars_info.append({
			"p": Vector2(p.x, p.z),
			"player": bool(st["player"]),
			"done": bool(st["done"]),
			"dir": Vector2(fwd.x, fwd.z),
		})

	if _radar != null:
		_radar.cars = cars_info

		if not _player_state.is_empty() and _track_len > 1.0:
			_radar.lap_frac = clampf(float(_player_state["dist"]) / _track_len, 0.0, 1.0) if _player_state["phase"] == "run" else 0.0

	for st in finished_now:
		if bool(st["player"]):
			_on_player_finished(st)
		elif الخسارة_لما_بوت_يفوز and الفوز_يتطلب_المركز_الأول and int(st["order"]) == 1:
			_on_bot_won()


func _progress_key(st: Dictionary) -> float:
	if bool(st["done"]):
		return 1000.0 + float(100 - int(st["order"]))

	if st["phase"] == "pre":
		return -0.001 * absf(float(st["last_d"]))

	return float(st["laps"]) + clampf(float(st["dist"]) / maxf(_track_len, 1.0), 0.0, 0.999)


func _rank_of(st: Dictionary) -> int:
	var key := _progress_key(st)
	var rank := 1

	for id in _states.keys():
		var o: Dictionary = _states[id]

		if is_same(o, st):
			continue

		if _progress_key(o) > key:
			rank += 1

	return rank


# =========================================================
# HUD UPDATE
# =========================================================
func _update_ui() -> void:
	if _player_state.is_empty() or _lap_value == null:
		return

	_update_speedo()

	var laps := mini(int(_player_state["laps"]), عدد_اللفات_المطلوبة)
	var frac := 0.0

	if bool(_player_state["done"]):
		frac = 1.0
	elif _player_state["phase"] == "run":
		frac = clampf((float(laps) + clampf(float(_player_state["dist"]) / maxf(_track_len, 1.0), 0.0, 0.999)) / float(عدد_اللفات_المطلوبة), 0.0, 1.0)

	# تحديث العداد مع تأثير
	if laps != _shown_laps:
		var first := _shown_laps < 0
		_shown_laps = laps
		_set_lap_text(laps)

		if not first:
			_lap_pop()

			if laps < عدد_اللفات_المطلوبة:
				if laps == عدد_اللفات_المطلوبة - 1:
					_show_toast("اللفة الأخيرة!", true)
				else:
					_show_toast("اللفة %d من %d" % [laps + 1, عدد_اللفات_المطلوبة], false)

	# الشريط والنسبة
	if absf(frac - _shown_pct) > 0.002:
		_shown_pct = frac

		if _bar_tween != null and _bar_tween.is_valid():
			_bar_tween.kill()

		_bar_tween = create_tween()
		_bar_tween.tween_property(_bar_fill, "size:x", _bar_w * frac, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_pct_label.text = "%d%%" % int(round(frac * 100.0))

	# الوقت
	var elapsed := 0.0

	if bool(_player_state["done"]):
		elapsed = float(_player_state["finish_t"]) - (_race_t0 if _race_t0 >= 0.0 else 0.0)
	elif _race_t0 >= 0.0:
		elapsed = _t - _race_t0

	_time_label.text = _fmt_time(elapsed)

	# المركز
	var total := _states.size()

	if total > 1:
		_rank_label.text = "المركز %d / %d" % [_rank_of(_player_state), total]
	else:
		_rank_label.text = ""


func _fmt_time(sec: float) -> String:
	var m := int(sec / 60.0)
	var s := fmod(sec, 60.0)
	return "%02d:%04.1f" % [m, s]


func _set_lap_text(laps: int) -> void:
	var txt := "%d / %d" % [laps, عدد_اللفات_المطلوبة]
	_lap_value.text = txt
	_lap_ghost_r.text = txt
	_lap_ghost_c.text = txt


func _lap_pop() -> void:
	_lap_value.pivot_offset = _lap_value.size * 0.5
	var tw := create_tween()
	tw.tween_property(_lap_value, "scale", Vector2(1.45, 1.45), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_lap_value, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_glitch(_lap_value, _lap_ghost_r, _lap_ghost_c, 7.0 * _scale())

	var fl := create_tween()
	_laps_panel.modulate = Color(1.7, 1.2, 1.2, 1.0)
	fl.tween_property(_laps_panel, "modulate", Color.WHITE, 0.4)


func _glitch(main: Label, gr: Label, gc: Label, amp: float) -> void:
	if not main.has_meta("base_pos"):
		main.set_meta("base_pos", main.position)

	var base: Vector2 = main.get_meta("base_pos")
	gr.position = base + Vector2(-amp, randf_range(-amp * 0.3, amp * 0.3))
	gc.position = base + Vector2(amp, randf_range(-amp * 0.3, amp * 0.3))
	gr.modulate.a = 0.9
	gc.modulate.a = 0.9
	main.position = base + Vector2(randf_range(-amp * 0.4, amp * 0.4), 0.0)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(gr, "modulate:a", 0.0, 0.28)
	tw.tween_property(gc, "modulate:a", 0.0, 0.28)
	tw.tween_property(gr, "position", base, 0.28)
	tw.tween_property(gc, "position", base, 0.28)
	tw.tween_property(main, "position", base, 0.2)


func _show_toast(text: String, strong: bool) -> void:
	if _toast == null:
		return

	_toast_label.text = text
	_toast.modulate.a = 0.0
	_toast.position.y = _toast_rest_y() - 24.0 * _scale()
	_toast.scale = Vector2(0.8, 0.8)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_toast, "modulate:a", 1.0, 0.18)
	tw.tween_property(_toast, "position:y", _toast_rest_y(), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_toast, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(1.6 if strong else 1.1)
	tw.chain().tween_property(_toast, "modulate:a", 0.0, 0.35)


func _toast_rest_y() -> float:
	return (14.0 + (حجم_الرادار.y if إظهار_الرادار else 0.0) + 16.0) * _scale()


func _scale() -> float:
	return _k * حجم_الواجهة * _scale_mul


func _spoly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := _scale()

	for p in points:
		out.append((p as Vector2) * s)

	return out


# =========================================================
# BUILD UI
# =========================================================
func _remove_ui() -> void:
	for c in get_children():
		if str(c.name) == UI_NAME:
			remove_child(c)
			c.free()

	_ui_ready = false
	_ui = null
	_speedo = null


func _viewport_height() -> float:
	if Engine.is_editor_hint():
		return float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))

	return get_viewport().get_visible_rect().size.y


func _viewport_size() -> Vector2:
	if Engine.is_editor_hint():
		return Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
		)

	return get_viewport().get_visible_rect().size


func _build_ui() -> void:
	_remove_ui()
	_k = clampf(_viewport_height() / 720.0, 0.6, 4.0)
	_states.clear()
	_player_state = {}
	_shown_laps = -1
	_shown_pct = -1.0
	_result_shown = false

	_ui = Control.new()
	_ui.name = UI_NAME
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)

	_build_laps_panel()

	if إظهار_العداد:
		_build_speedo()

	if إظهار_الرادار:
		_build_radar()

	_build_toast()
	_build_result()

	_set_lap_text(0)
	_pct_label.text = "0%"
	_time_label.text = _fmt_time(0.0)
	_ui_ready = true

	if Engine.is_editor_hint():
		_find_track()


func _mk_label(parent: Node, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if الخط != null:
		l.add_theme_font_override("font", الخط)

	parent.add_child(l)
	return l


func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	var s := _scale()
	c.position = Vector2(x, y) * s
	c.size = Vector2(w, h) * s


func _rect(parent: Node, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _panel_box(parent: Node, bg: Color, border: Color, bw: int) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(int(round(float(bw) * _scale())))
	sb.set_corner_radius_all(int(round(4.0 * _scale())))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _halftone(parent: Node, color: Color, aspect: float, cells: float, dir: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = Color.WHITE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\n" \
		+ "uniform vec4 dot_color : source_color = vec4(1.0, 0.84, 0.04, 0.35);\n" \
		+ "uniform float cells = 18.0;\n" \
		+ "uniform float aspect = 2.0;\n" \
		+ "uniform vec2 grad_dir = vec2(1.0, 1.0);\n" \
		+ "void fragment() {\n" \
		+ "\tvec2 uv = UV * vec2(cells * aspect, cells);\n" \
		+ "\tvec2 g = fract(uv) - vec2(0.5);\n" \
		+ "\tfloat grad = clamp(dot(UV - vec2(0.5), normalize(grad_dir)) + 0.5, 0.0, 1.0);\n" \
		+ "\tfloat rad = 0.5 * grad;\n" \
		+ "\tfloat a = 1.0 - smoothstep(rad - 0.1, rad, length(g));\n" \
		+ "\tCOLOR = vec4(dot_color.rgb, dot_color.a * a);\n" \
		+ "}\n"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("dot_color", color)
	m.set_shader_parameter("cells", cells)
	m.set_shader_parameter("aspect", aspect)
	m.set_shader_parameter("grad_dir", dir)
	r.material = m
	parent.add_child(r)
	return r


# ----------------------------- laps panel (أعلى اليمين) -----------------------------
func _build_laps_panel() -> void:
	var s := _scale()
	var W := 260.0
	var H := 132.0

	_laps_panel = Control.new()
	_laps_panel.name = "LapsPanel"
	_laps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_laps_panel.anchor_left = 1.0
	_laps_panel.anchor_right = 1.0
	_laps_panel.anchor_top = 0.0
	_laps_panel.anchor_bottom = 0.0
	_laps_panel.offset_left = -(W + 16.0) * s
	_laps_panel.offset_right = -16.0 * s
	_laps_panel.offset_top = 12.0 * s
	_laps_panel.offset_bottom = (12.0 + H) * s
	_ui.add_child(_laps_panel)

	# ظل أزرق صلب
	var shadow := _rect(_laps_panel, C_BLUE)
	_place(shadow, 6, 6, W, H)

	var bg := _panel_box(_laps_panel, Color(C_NAVY.r, C_NAVY.g, C_NAVY.b, 0.93), C_YELLOW, 3)
	_place(bg, 0, 0, W, H)

	var ht := _halftone(_laps_panel, Color(C_YELLOW.r, C_YELLOW.g, C_YELLOW.b, 0.2), W / H, 12.0, Vector2(1, 1))
	_place(ht, 4, 4, W - 8, H - 8)

	# شريط جانبي أصفر مائل
	var accent := Polygon2D.new()
	accent.color = C_YELLOW
	accent.polygon = _spoly([Vector2(0, 0), Vector2(18, 0), Vector2(8, H), Vector2(0, H)])
	_laps_panel.add_child(accent)

	# --- الصف 1: العنوان ---
	var head := _mk_label(_laps_panel, نص_العنوان, int(round(13.0 * s)), C_WHITE)
	_place(head, 26, 5, W - 36, 20)

	# --- الصف 2: عدد اللفات (مساحة لوحده عشان ما يلمس العنوان ولا الشريط) ---
	_lap_ghost_c = _mk_label(_laps_panel, "0 / 3", int(round(38.0 * s)), C_CYAN)
	_place(_lap_ghost_c, 26, 26, W - 36, 50)
	_lap_ghost_c.modulate.a = 0.0

	_lap_ghost_r = _mk_label(_laps_panel, "0 / 3", int(round(38.0 * s)), C_YELLOW)
	_place(_lap_ghost_r, 26, 26, W - 36, 50)
	_lap_ghost_r.modulate.a = 0.0

	_lap_value = _mk_label(_laps_panel, "0 / 3", int(round(38.0 * s)), C_WHITE)
	_place(_lap_value, 26, 26, W - 36, 50)
	_lap_value.add_theme_constant_override("outline_size", int(round(5.0 * s)))
	_lap_value.add_theme_color_override("font_outline_color", C_NAVY)

	# --- الصف 3: شريط التقدم + النسبة ---
	var bar_x := 30.0
	var bar_w := W - 30.0 - 80.0
	_bar_w = bar_w * s

	var bar_bg := _rect(_laps_panel, Color(0.05, 0.12, 0.3, 1.0))
	_place(bar_bg, bar_x, 84, bar_w, 12)

	_bar_fill = _rect(_laps_panel, C_YELLOW)
	_place(_bar_fill, bar_x, 84, bar_w, 12)
	_bar_fill.size.x = 0.0

	var bar_hi := _rect(_bar_fill, Color(1, 1, 1, 0.28))
	bar_hi.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar_hi.offset_bottom = 3.0 * s

	var bar_frame := _panel_box(_laps_panel, Color(0, 0, 0, 0), C_WHITE, 2)
	_place(bar_frame, bar_x, 84, bar_w, 12)

	_pct_label = _mk_label(_laps_panel, "0%", int(round(16.0 * s)), C_WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(_pct_label, W - 74, 78, 64, 24)

	# --- الصف 4: الوقت (يسار) + المركز (يمين) - كل واحد في خانة لوحده ---
	_time_label = _mk_label(_laps_panel, "00:00.0", int(round(15.0 * s)), C_GREY, HORIZONTAL_ALIGNMENT_LEFT)
	_place(_time_label, 30, 104, 100, 22)

	_rank_label = _mk_label(_laps_panel, "", int(round(15.0 * s)), C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(_rank_label, 132, 104, W - 142, 22)


# ----------------------------- speedometer (أعلى اليمين، تحت لوحة اللفات) -----------------------------
func _build_speedo() -> void:
	var s := _scale()
	_speedo = Speedo.new()
	_speedo.name = "Speedo"
	_speedo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speedo.scale_k = s
	_speedo.unit_text = نص_وحدة_السرعة

	if الخط != null:
		_speedo.font = الخط

	_speedo.anchor_left = 1.0
	_speedo.anchor_right = 1.0
	_speedo.anchor_top = 0.0
	_speedo.anchor_bottom = 0.0
	_speedo.offset_left = -(260.0 + 16.0) * s
	_speedo.offset_right = -16.0 * s
	_speedo.offset_top = (12.0 + 132.0 + 16.0) * s
	_speedo.offset_bottom = (12.0 + 132.0 + 16.0 + 140.0) * s
	_ui.add_child(_speedo)


func _update_speedo() -> void:
	if _speedo == null or not is_instance_valid(_speedo) or _player_state.is_empty():
		return

	var car := _player_state["car"] as Node3D

	if car == null or not is_instance_valid(car):
		return

	var mps := absf(float(car.get("forward_speed")))
	var top := float(car.get("max_speed"))
	var mx := أقصى_سرعة_العداد

	if mx <= 0.0:
		mx = maxf(ceilf(top * 1.3 * 3.6 / 20.0) * 20.0, 40.0)

	_speedo.max_kmh = mx
	_speedo.speed_kmh = mps * 3.6
	_speedo.boost = float(car.get("boost_timer")) > 0.0
	_speedo.drift_level = int(car.get("drift_level"))


# ----------------------------- radar (أعلى المنتصف) -----------------------------
func _build_radar() -> void:
	var s := _scale()
	_radar = Minimap.new()
	_radar.name = "Radar"
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar.scale_k = s * clampf(حجم_الرادار.x / 300.0, 0.5, 1.5)
	_radar.anchor_left = 0.5
	_radar.anchor_right = 0.5
	_radar.anchor_top = 0.0
	_radar.anchor_bottom = 0.0
	_radar.offset_left = -حجم_الرادار.x * 0.5 * s
	_radar.offset_right = حجم_الرادار.x * 0.5 * s
	_radar.offset_top = 14.0 * s
	_radar.offset_bottom = (14.0 + حجم_الرادار.y) * s
	_ui.add_child(_radar)

	if _track_ok:
		_radar.set_track(_pts3, _closed, _gate_pos, _gate_fwd)


# ----------------------------- toast -----------------------------
func _build_toast() -> void:
	var s := _scale()
	_toast = Control.new()
	_toast.name = "Toast"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.0
	_toast.anchor_bottom = 0.0
	_toast.offset_left = -140.0 * s
	_toast.offset_right = 140.0 * s
	_toast.position.y = _toast_rest_y()
	_toast.size = Vector2(280.0, 42.0) * s
	_toast.pivot_offset = _toast.size * 0.5
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)

	var sh := _rect(_toast, C_BLUE)
	_place(sh, 4, 4, 280, 42)
	var bg := _panel_box(_toast, C_YELLOW, C_NAVY, 3)
	_place(bg, 0, 0, 280, 42)
	_toast_label = _mk_label(_toast, "", int(round(22.0 * s)), C_NAVY)
	_place(_toast_label, 0, 0, 280, 42)


# ----------------------------- result overlay -----------------------------
func _make_button(parent: Node, text: String, bg: Color, border: Color, fg: Color) -> Button:
	var s := _scale()
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(round(22.0 * s)))
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(fg.r, fg.g, fg.b, 0.7))

	if الخط != null:
		b.add_theme_font_override("font", الخط)

	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		var col := bg

		if state == "hover":
			col = bg.lightened(0.15)
		elif state == "pressed":
			col = bg.darkened(0.2)
		elif state == "disabled":
			col = bg.darkened(0.45)

		sb.bg_color = col
		sb.border_color = border
		sb.set_border_width_all(int(round(3.0 * s)))
		sb.set_corner_radius_all(int(round(4.0 * s)))
		sb.shadow_color = C_BLUE
		sb.shadow_offset = Vector2(5, 5) * s
		sb.shadow_size = 1
		b.add_theme_stylebox_override(state, sb)

	parent.add_child(b)
	return b


func _confetti(parent: Node, delay_color: int) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 70
	p.lifetime = 2.6
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(_viewport_size().x * 0.5, 8.0)
	p.direction = Vector2(0, 1)
	p.spread = 30.0
	p.gravity = Vector2(0, 520.0 * _scale())
	p.initial_velocity_min = 140.0 * _scale()
	p.initial_velocity_max = 420.0 * _scale()
	p.angular_velocity_min = -420.0
	p.angular_velocity_max = 420.0
	p.scale_amount_min = 5.0 * _scale()
	p.scale_amount_max = 11.0 * _scale()
	var g := Gradient.new()

	if delay_color == 0:
		g.colors = PackedColorArray([C_YELLOW, C_WHITE, C_BLUE, C_CYAN])
	else:
		g.colors = PackedColorArray([C_WHITE, C_YELLOW, C_BLUE, C_BLUE_DARK])

	g.offsets = PackedFloat32Array([0.0, 0.34, 0.67, 1.0])
	p.color_initial_ramp = g
	parent.add_child(p)
	return p


func _build_result() -> void:
	# لو الشاشة صغيرة (مثلاً موبايل بالطول) نصغّر الكارت عشان يدخل كله والأزرار تبان
	var vs := _viewport_size()
	var fit := minf(1.0, minf(vs.x * 0.94 / (660.0 * _scale()), vs.y * 0.94 / (420.0 * _scale())))
	_scale_mul = clampf(fit, 0.3, 1.0)
	var s := _scale()

	_result = Control.new()
	_result.name = "Result"
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.mouse_filter = Control.MOUSE_FILTER_STOP
	_result.visible = false
	_ui.add_child(_result)

	_r_dim = _rect(_result, Color(C_NAVY.r, C_NAVY.g, C_NAVY.b, 0.0))
	_r_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# أشعة كوميكس دوّارة
	_r_rays = ColorRect.new()
	_r_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_r_rays.color = Color.WHITE
	var rs := Shader.new()
	rs.code = """
shader_type canvas_item;
uniform vec4 color_a : source_color = vec4(1.0, 0.84, 0.04, 1.0);
uniform vec4 color_b : source_color = vec4(0.02, 0.07, 0.18, 1.0);
uniform float rays = 18.0;
uniform float spin = 0.06;
uniform float progress = 1.0;
uniform float intensity = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float twist = (1.0 - progress) * r * 0.9;
	float a = atan(p.y, p.x) / 6.2831853 + 0.5 + TIME * spin + twist;
	float tri = abs(fract(a * rays) - 0.5) * 2.0;
	float st = smoothstep(0.42, 0.58, tri);
	float edge = progress * 0.62;
	float reveal = 1.0 - smoothstep(edge - 0.14, edge, r);
	float fade = 1.0 - smoothstep(0.0, 0.5, r);
	float core = exp(-r * 6.0) * 0.5;
	vec3 col = mix(color_b.rgb, color_a.rgb, st) + color_a.rgb * core;
	float alpha = clamp((fade * 0.9 + core) * reveal * intensity, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
"""
	var rm := ShaderMaterial.new()
	rm.shader = rs
	rm.set_shader_parameter("color_a", C_YELLOW)
	rm.set_shader_parameter("color_b", C_NAVY)
	_r_rays.material = rm
	_r_rays_mat = rm
	_result.add_child(_r_rays)
	var rsize := maxf(vs.x, vs.y) * 1.5
	_r_rays.size = Vector2(rsize, rsize)
	_r_rays.position = vs * 0.5 - _r_rays.size * 0.5
	_r_rays.pivot_offset = _r_rays.size * 0.5
	_r_rays.modulate.a = 0.0

	# موجة صدمة (حلقة تتوسّع) وقت ضربة العنوان
	_r_ring = ColorRect.new()
	_r_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_r_ring.color = Color.WHITE
	var ring_sh := Shader.new()
	ring_sh.code = """
shader_type canvas_item;
uniform vec4 ring_color : source_color = vec4(1.0, 0.84, 0.04, 1.0);
uniform float t = 0.0;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float w = mix(0.12, 0.012, t);
	float ring = smoothstep(w, 0.0, abs(r - t));
	float a = ring * (1.0 - t) * smoothstep(0.0, 0.05, t);
	COLOR = vec4(ring_color.rgb, a);
}
"""
	_r_ring_mat = ShaderMaterial.new()
	_r_ring_mat.shader = ring_sh
	_r_ring_mat.set_shader_parameter("ring_color", C_YELLOW)
	_r_ring_mat.set_shader_parameter("t", 0.0)
	_r_ring.material = _r_ring_mat
	_result.add_child(_r_ring)

	# رماد/شرارات زرقاء تنزل ببطء في الخسارة
	_r_ash = CPUParticles2D.new()
	_r_ash.emitting = false
	_r_ash.amount = 55
	_r_ash.lifetime = 5.0
	_r_ash.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_r_ash.emission_rect_extents = Vector2(vs.x * 0.5, 6.0)
	_r_ash.direction = Vector2(0, 1)
	_r_ash.spread = 14.0
	_r_ash.gravity = Vector2(0, 10.0 * s)
	_r_ash.initial_velocity_min = 30.0 * s
	_r_ash.initial_velocity_max = 90.0 * s
	_r_ash.scale_amount_min = 2.0 * s
	_r_ash.scale_amount_max = 5.0 * s
	var ag := Gradient.new()
	ag.colors = PackedColorArray([
		Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.0), Color(C_CYAN.r, C_CYAN.g, C_CYAN.b, 0.85),
		Color(C_BLUE.r, C_BLUE.g, C_BLUE.b, 0.6), Color(C_BLUE.r, C_BLUE.g, C_BLUE.b, 0.0),
	])
	ag.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	_r_ash.color_ramp = ag
	_r_ash.position = Vector2(vs.x * 0.5, -10.0)
	_result.add_child(_r_ash)

	_r_conf_a = _confetti(_result, 0)
	_r_conf_a.position = Vector2(vs.x * 0.5, -10.0)
	_r_conf_b = _confetti(_result, 1)
	_r_conf_b.position = Vector2(vs.x * 0.5, -10.0)

	# الكارت
	var CW := 660.0
	var CH := 420.0
	_r_card = Control.new()
	_r_card.name = "Card"
	_r_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_r_card.size = Vector2(CW, CH) * s
	_r_card.position = vs * 0.5 - _r_card.size * 0.5
	_r_card.pivot_offset = _r_card.size * 0.5
	_result.add_child(_r_card)

	var shadow := _rect(_r_card, C_BLUE)
	_place(shadow, 12, 12, CW, CH)
	_r_shadow = shadow
	var bg := _panel_box(_r_card, Color(C_NAVY.r, C_NAVY.g, C_NAVY.b, 0.97), C_YELLOW, 4)
	_place(bg, 0, 0, CW, CH)
	_r_card_bg = bg
	var ht := _halftone(_r_card, Color(C_YELLOW.r, C_YELLOW.g, C_YELLOW.b, 0.3), CW / CH, 16.0, Vector2(-1, 1))
	_place(ht, 4, 4, CW - 8, CH - 8)
	_r_ht = ht

	var web_a := WebCorner.new()
	web_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	web_a.line_color = Color(1, 1, 1, 0.18)
	_r_card.add_child(web_a)
	_place(web_a, 6, 6, 150, 150)

	var web_b := WebCorner.new()
	web_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	web_b.line_color = Color(1, 1, 1, 0.18)
	_r_card.add_child(web_b)
	_place(web_b, CW - 6 - 130, CH - 6 - 130, 130, 130)
	web_b.scale = Vector2(-1, -1)
	web_b.position = Vector2(CW - 6, CH - 6) * s

	var stripe := Polygon2D.new()
	stripe.color = C_YELLOW
	stripe.polygon = _spoly([Vector2(0, 0), Vector2(CW, 0), Vector2(CW, 18), Vector2(0, 30)])
	_r_card.add_child(stripe)
	_r_stripe = stripe

	# العنوان + أشباح الجليتش
	_r_head_c = _mk_label(_r_card, نص_الفوز, int(round(92.0 * s)), C_CYAN)
	_place(_r_head_c, 20, 38, CW - 40, 110)
	_r_head_c.modulate.a = 0.0
	_r_head_r = _mk_label(_r_card, نص_الفوز, int(round(92.0 * s)), C_YELLOW)
	_place(_r_head_r, 20, 38, CW - 40, 110)
	_r_head_r.modulate.a = 0.0
	_r_head = _mk_label(_r_card, نص_الفوز, int(round(92.0 * s)), C_WHITE)
	_place(_r_head, 20, 38, CW - 40, 110)
	_r_head.add_theme_constant_override("outline_size", int(round(10.0 * s)))
	_r_head.add_theme_color_override("font_outline_color", C_NAVY)
	_r_head.pivot_offset = _r_head.size * 0.5

	_r_sub = _mk_label(_r_card, "", int(round(28.0 * s)), C_GOLD)
	_place(_r_sub, 20, 148, CW - 40, 36)

	var div := _rect(_r_card, C_YELLOW)
	_place(div, 50, 192, CW - 100, 4)
	_r_div = div

	_r_time = _mk_label(_r_card, "", int(round(26.0 * s)), C_WHITE)
	_place(_r_time, 50, 202, CW - 100, 36)
	_r_best = _mk_label(_r_card, "", int(round(26.0 * s)), C_WHITE)
	_place(_r_best, 50, 238, CW - 100, 36)
	_r_laps = _mk_label(_r_card, "", int(round(26.0 * s)), C_WHITE)
	_place(_r_laps, 50, 274, CW - 100, 36)
	_r_rows = [_r_time, _r_best, _r_laps]

	_r_btn_again = _make_button(_r_card, نص_الإعادة, C_BLUE_DARK, C_WHITE, C_WHITE)
	_place(_r_btn_again, 28, 334, 290, 62)
	_r_btn_again.pivot_offset = _r_btn_again.size * 0.5
	_r_btn_again.pressed.connect(_on_again)

	# الزر اليمين: في الفوز "المرحلة التالية"، وفي الخسارة "العودة للصفحة الرئيسية" (نفس المكان)
	_r_btn_next = _make_button(_r_card, نص_المرحلة_التالية, C_YELLOW, C_NAVY, C_NAVY)
	_place(_r_btn_next, 342, 334, 290, 62)
	_r_btn_next.pivot_offset = _r_btn_next.size * 0.5
	_r_btn_next.pressed.connect(_on_next)

	_r_btn_menu = _make_button(_r_card, نص_الصفحة_الرئيسية, C_YELLOW, C_NAVY, C_NAVY)
	_place(_r_btn_menu, 342, 334, 290, 62)
	_r_btn_menu.pivot_offset = _r_btn_menu.size * 0.5
	_r_btn_menu.pressed.connect(_on_menu)
	_r_btn_menu.visible = false

	# شريطان سينمائيان (فوق وتحت) ينزلقون وقت الظهور
	_r_bar_top = _rect(_result, Color(0.01, 0.04, 0.12, 1.0))
	_r_bar_bot = _rect(_result, Color(0.01, 0.04, 0.12, 1.0))
	_r_bar_lines.clear()

	for bar in [_r_bar_top, _r_bar_bot]:
		_r_bar_lines.append(_rect(bar, C_YELLOW))

	_r_flash = _rect(_result, Color(1, 1, 1, 0.0))
	_r_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_r_btn_base_y = _r_btn_again.position.y
	_scale_mul = 1.0
	_layout_result()


# =========================================================
# FINISH
# =========================================================
func _ordinal(n: int) -> String:
	var names := ["", "الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن", "التاسع", "العاشر"]

	if n >= 1 and n < names.size():
		return "المركز " + names[n]

	return "المركز %d" % n


func _on_player_finished(st: Dictionary) -> void:
	if _result_shown:
		return

	var rank := int(st["order"])
	var total := _states.size()
	var win := rank == 1 or not الفوز_يتطلب_المركز_الأول
	var elapsed := float(st["finish_t"]) - (_race_t0 if _race_t0 >= 0.0 else 0.0)
	var best := float(st["best"])
	_show_result(win, rank, total, elapsed, best if best < INF else 0.0, عدد_اللفات_المطلوبة)


# بوت خلّص اللفات قبلك → خسارة فورية
func _on_bot_won() -> void:
	if _result_shown or _player_state.is_empty():
		return

	var elapsed: float = (_t - _race_t0) if _race_t0 >= 0.0 else 0.0
	var best := float(_player_state["best"])
	var laps := mini(int(_player_state["laps"]), عدد_اللفات_المطلوبة)
	_show_result(false, _rank_of(_player_state), _states.size(), elapsed, best if best < INF else 0.0, laps)


# ألوان الكارت: أصفر للفوز، أزرق للخسارة
func _apply_result_theme(win: bool) -> void:
	var accent := C_YELLOW if win else C_BLUE

	var sb := _r_card_bg.get_theme_stylebox("panel") as StyleBoxFlat

	if sb != null:
		sb.border_color = accent

	_r_shadow.color = C_BLUE if win else C_BLUE_DARK
	_r_stripe.color = accent
	_r_div.color = accent
	_r_head_r.add_theme_color_override("font_color", accent)
	(_r_ht.material as ShaderMaterial).set_shader_parameter("dot_color", Color(accent.r, accent.g, accent.b, 0.3))
	(_r_rays.material as ShaderMaterial).set_shader_parameter("color_a", accent)
	_r_ring_mat.set_shader_parameter("ring_color", accent)

	for ln in _r_bar_lines:
		(ln as ColorRect).color = accent


# يضبط مواضع وأحجام عناصر شاشة النتيجة حسب حجم الشاشة الحالي (وقت الظهور)
func _layout_result() -> void:
	var vs := _viewport_size()
	var s := _scale()
	var bh := vs.y * 0.085

	_r_card_rest = vs * 0.5 - _r_card.size * 0.5
	_r_card.position = _r_card_rest

	var rsize := maxf(vs.x, vs.y) * 1.5
	_r_rays.size = Vector2(rsize, rsize)
	_r_rays.position = vs * 0.5 - _r_rays.size * 0.5
	_r_rays.pivot_offset = _r_rays.size * 0.5

	var gsize := maxf(vs.x, vs.y) * 1.3
	_r_ring.size = Vector2(gsize, gsize)
	_r_ring.position = vs * 0.5 - _r_ring.size * 0.5

	_r_conf_a.position = Vector2(vs.x * 0.5, -10.0)
	_r_conf_b.position = Vector2(vs.x * 0.5, -10.0)
	_r_conf_a.emission_rect_extents = Vector2(vs.x * 0.5, 8.0)
	_r_conf_b.emission_rect_extents = Vector2(vs.x * 0.5, 8.0)
	_r_ash.position = Vector2(vs.x * 0.5, -10.0)
	_r_ash.emission_rect_extents = Vector2(vs.x * 0.5, 6.0)

	_r_bar_top.size = Vector2(vs.x, bh)
	_r_bar_top.position = Vector2(0.0, -bh)
	_r_bar_bot.size = Vector2(vs.x, bh)
	_r_bar_bot.position = Vector2(0.0, vs.y)

	if _r_bar_lines.size() >= 2:
		var lt := _r_bar_lines[0] as ColorRect
		var lb := _r_bar_lines[1] as ColorRect
		lt.size = Vector2(vs.x, 3.0 * s)
		lt.position = Vector2(0.0, bh - 3.0 * s)
		lb.size = Vector2(vs.x, 3.0 * s)
		lb.position = Vector2.ZERO


func _set_rays_progress(v: float) -> void:
	if _r_rays_mat != null:
		_r_rays_mat.set_shader_parameter("progress", v)


func _set_rays_intensity(v: float) -> void:
	if _r_rays_mat != null:
		_r_rays_mat.set_shader_parameter("intensity", v)


func _set_ring_t(v: float) -> void:
	if _r_ring_mat != null:
		_r_ring_mat.set_shader_parameter("t", v)


func _show_result(win: bool, rank: int, total: int, elapsed: float, best: float, laps_done: int) -> void:
	_result_shown = true
	_r_win = win
	_pulse_started = false
	_apply_result_theme(win)

	if win:
		_shown_pct = 1.0
		_pct_label.text = "100%"
		_bar_fill.size.x = _bar_w
		_set_lap_text(عدد_اللفات_المطلوبة)

	var head_text := نص_الفوز if win else نص_الخسارة

	for l in [_r_head, _r_head_r, _r_head_c]:
		(l as Label).text = head_text

	_r_head.add_theme_color_override("font_color", C_WHITE if win else C_GOLD)
	_r_sub.text = _ordinal(rank) + ("  من  %d" % total if total > 1 else "")
	_r_time.text = "الوقت الكلي :  " + _fmt_time(0.0)
	_r_best.text = "أفضل لفة :  " + (_fmt_time(best) if best > 0.0 else "--")
	_r_laps.text = "اللفات :  %d / %d" % [laps_done, عدد_اللفات_المطلوبة]

	_r_btn_again.text = نص_الإعادة if win else نص_إعادة_المحاولة
	_r_btn_next.visible = win
	_r_btn_menu.visible = not win
	_r_btn_next.disabled = false
	_r_btn_menu.disabled = false
	_r_btn_next.tooltip_text = ""
	_r_btn_menu.tooltip_text = ""

	_result.visible = true
	_result.modulate = Color.WHITE
	_layout_result()

	var s := _scale()
	var vs := _viewport_size()
	var bh := _r_bar_top.size.y
	var right_btn := _r_btn_next if win else _r_btn_menu

	# ---------------- الحالة الابتدائية ----------------
	_r_dim.color.a = 0.0
	_r_rays.modulate.a = 0.0
	_r_rays.scale = Vector2(0.45, 0.45)
	_r_rays.rotation = deg_to_rad(-30.0 if win else 30.0)
	_set_rays_progress(0.0)
	_set_rays_intensity(1.0)
	_r_rays_mat.set_shader_parameter("spin", 0.07 if win else -0.035)
	_set_ring_t(0.0)

	_r_card.modulate.a = 0.0
	_r_head.scale = Vector2(3.2, 3.2)
	_r_head.modulate.a = 0.0
	_r_head_r.modulate.a = 0.0
	_r_head_c.modulate.a = 0.0
	_r_sub.modulate.a = 0.0

	if win:
		_r_card.scale = Vector2(0.4, 0.4)
		_r_card.rotation = deg_to_rad(-6.0)
	else:
		# في الخسارة الكارت "يقع" من فوق ويرتد
		_r_card.scale = Vector2(1.25, 1.25)
		_r_card.rotation = deg_to_rad(4.0)
		_r_card.position = _r_card_rest - Vector2(0.0, 170.0 * s)

	for r in _r_rows:
		r.modulate.a = 0.0
		r.position.x -= 40.0 * s

	for b in [_r_btn_again, right_btn]:
		var bt := b as Button
		bt.modulate.a = 0.0
		bt.scale = Vector2(0.7, 0.7)
		bt.position.y = _r_btn_base_y + 26.0 * s

	if إيقاف_اللعبة_عند_النهاية:
		get_tree().paused = true

	# ---------------- الدخول: خلفية + أشعة + شريطين + كارت ----------------
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_r_dim, "color:a", 0.8, 0.45)
	tw.tween_property(_r_rays, "modulate:a", 0.62 if win else 0.5, 0.8)
	tw.tween_property(_r_rays, "scale", Vector2.ONE, 1.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(_r_rays, "rotation", 0.0, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_rays_progress, 0.0, 1.0, 1.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(_r_bar_top, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_r_bar_bot, "position:y", vs.y - bh, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_r_card, "modulate:a", 1.0, 0.25)

	if win:
		tw.tween_property(_r_card, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_r_card, "rotation", 0.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(_r_card, "position:y", _r_card_rest.y, 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_r_card, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(_r_card, "rotation", 0.0, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# نبض خفيف للأشعة بعد ما تظهر (مستمر)
	var tw_pulse := create_tween().set_loops()
	tw_pulse.tween_method(_set_rays_intensity, 0.85, 1.12, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_pulse.tween_method(_set_rays_intensity, 1.12, 0.85, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# ---------------- العنوان: ضربة (Slam) + فلاش + موجة صدمة ----------------
	var tw2 := create_tween()
	tw2.tween_interval(0.35 if win else 0.55)
	tw2.tween_callback(_slam_effects)
	tw2.tween_property(_r_head, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw2.parallel().tween_property(_r_flash, "color:a", 0.0, 0.5)
	tw2.parallel().tween_method(_set_ring_t, 0.0, 1.0, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw2.tween_callback(_shake_card)
	tw2.tween_property(_r_sub, "modulate:a", 1.0, 0.3)

	# ---------------- الصفوف: واحدة واحدة، والوقت يعدّ لحد القيمة ----------------
	var tw3 := create_tween()
	tw3.tween_interval(1.0 if win else 1.2)

	for i in range(_r_rows.size()):
		var row: Control = _r_rows[i]
		tw3.tween_property(row, "modulate:a", 1.0, 0.2)
		tw3.parallel().tween_property(row, "position:x", row.position.x + 40.0 * s, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		if i == 0:
			tw3.parallel().tween_method(_set_time_text, 0.0, elapsed, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

		tw3.tween_interval(0.06)

	# ---------------- الأزرار: تنسّق لوحدها (مش آخر سلسلة الصفوف) ----------------
	var tw4 := create_tween()
	tw4.tween_interval(1.9 if win else 2.2)
	tw4.tween_property(_r_btn_again, "modulate:a", 1.0, 0.3)
	tw4.parallel().tween_property(_r_btn_again, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw4.parallel().tween_property(_r_btn_again, "position:y", _r_btn_base_y, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw4.parallel().tween_property(right_btn, "modulate:a", 1.0, 0.3).set_delay(0.12)
	tw4.parallel().tween_property(right_btn, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.12)
	tw4.parallel().tween_property(right_btn, "position:y", _r_btn_base_y, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.12)
	tw4.tween_callback(_ensure_buttons)

	# شبكة أمان: لو لأي سبب الأنيميشن ما كمل، الأزرار تظهر بعد ثواني
	get_tree().create_timer(4.5, true).timeout.connect(_ensure_buttons)

	_glitch_loop()


func _slam_effects() -> void:
	_r_head.modulate.a = 1.0

	if _r_win:
		_r_flash.color = Color(1, 1, 1, 0.85)
		_r_conf_a.restart()
		_r_conf_a.emitting = true
		_r_conf_b.restart()
		_r_conf_b.emitting = true
	else:
		_r_flash.color = Color(C_BLUE.r, C_BLUE.g, C_BLUE.b, 0.7)
		_r_ash.restart()
		_r_ash.emitting = true


# يتأكد إن الأزرار ظاهرة وفي مكانها النهائي (ويشغّل نبض الزر الرئيسي مرة وحدة)
func _ensure_buttons() -> void:
	if not _result_shown or _r_btn_again == null:
		return

	var right_btn := _r_btn_next if _r_win else _r_btn_menu

	for b in [_r_btn_again, right_btn]:
		var bt := b as Button
		bt.modulate.a = 1.0
		bt.position.y = _r_btn_base_y

		if bt.scale.x < 0.95:
			bt.scale = Vector2.ONE

	if not _pulse_started:
		_pulse_started = true
		_pulse_button(right_btn)


func _set_time_text(v: float) -> void:
	_r_time.text = "الوقت الكلي :  " + _fmt_time(v)


func _shake_card() -> void:
	var base := _r_card_rest
	var amp := (9.0 if _r_win else 15.0) * _scale()
	var steps := 6 if _r_win else 9
	var tw := create_tween()

	for i in range(steps):
		var off := Vector2(randf_range(-amp, amp), randf_range(-amp, amp)) * (1.0 - float(i) / float(steps))
		tw.tween_property(_r_card, "position", base + off, 0.03)

	tw.tween_property(_r_card, "position", base, 0.04)


func _pulse_button(btn: Button) -> void:
	if btn == null or not _result_shown:
		return

	var tw := create_tween().set_loops()
	tw.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)


func _glitch_loop() -> void:
	while _result_shown and is_inside_tree():
		await get_tree().create_timer(randf_range(0.9, 2.1), true).timeout

		if not _result_shown:
			return

		_glitch(_r_head, _r_head_r, _r_head_c, 9.0 * _scale())


func _go_home_or_reload() -> void:
	if الصفحة_الرئيسية != null:
		get_tree().change_scene_to_packed(الصفحة_الرئيسية)
		return

	# ما حددت صفحة رئيسية: نستخدم المشهد الرئيسي للمشروع، ولو مش موجود نعيد المشهد الحالي
	var main_path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	push_warning("RACE HUD: حدد الصفحة الرئيسية من الإنسبكتور (خانة الصفحة_الرئيسية).")

	if main_path != "" and ResourceLoader.exists(main_path):
		get_tree().change_scene_to_file(main_path)
	else:
		get_tree().reload_current_scene()


func _on_next() -> void:
	get_tree().paused = false

	if المرحلة_التالية != null:
		get_tree().change_scene_to_packed(المرحلة_التالية)
	else:
		_go_home_or_reload()


func _on_menu() -> void:
	get_tree().paused = false
	_go_home_or_reload()


func _on_again() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
