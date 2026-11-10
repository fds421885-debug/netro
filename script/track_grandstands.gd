@tool
extends Node3D

# =========================================================
# TRACK GRANDSTANDS v2  (Godot 4.x)
# ---------------------------------------------------------
# استادات كبيرة حوالين المضمار كله، لازقة في الجدار الخارجي، وبـ 8 تصاميم مختلفة:
#   1 Lusail      - سقف ذهبي ضخم + زعانف رأسية (شكل الفانوس)
#   2 Mercedes    - سقف بتلات زاوية + شبكة X فضية على واجهة سودا
#   3 Camp Nou    - طبقات مفتوحة بخطوط أزرق/عنابي + أعمدة وأبراج إنارة
#   4 Wembley     - سقف أبيض ضخم بجمالون (Truss) وإضاءة
#   5 Allianz     - واجهة معينات مضيئة (أحمر/أبيض/أزرق)
#   6 Bird's Nest - شبكة حديد متقاطعة على الواجهة والسقف
#   7 Colosseum   - واجهة أقواس حجرية + مظلات قماش مقلّمة
#   8 Neon        - واجهة زجاجية داكنة بإضاءة نيون وأضواء ملاعب
# - بيستبعد المدرجات اللي في وسط الحلبة (جوه المضمار): بس برّه
# - لازق في الجدار (offset_from_wall صغير)
# - بيتجنب التداخل، المنحنيات الحادة، وأي طريق تاني
# - الأداء للموبايل: مجموعات رسم، جمهور MultiMesh بمدى رؤية خاص، من غير ظلال
# =========================================================

const GENERATED_NAME := "_GRANDSTANDS_GENERATED"
const META_GENERATED := "_grandstands_generated"

const GLOW_WARM := Color(1.0, 0.92, 0.65, 0.99)
const GLOW_WHITE := Color(1.0, 1.0, 1.0, 0.99)
const GLOW_CYAN := Color(0.0, 0.9, 1.0, 0.99)
const GLOW_MAGENTA := Color(1.0, 0.17, 0.84, 0.99)
const GLOW_RED := Color(0.89, 0.02, 0.07, 0.99)
const GLOW_BLUE := Color(0.11, 0.3, 0.9, 0.99)


# =========================================================
# 01 - SOURCE
# =========================================================
@export_group("01 - SOURCE")

# عقدة SMART TRACK GENERATOR (اللي عليها rybvgh.gd). لو سبتها فاضية بيدوّر عليها لوحده
@export var track_generator: Node3D


# =========================================================
# 02 - GENERATE
# =========================================================
@export_group("02 - GENERATE")

@export var generate_now: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_generate")
		generate_now = false

@export var clear_generated: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_clear_generated")
		clear_generated = false

# التصميم: 0 = مختلط (كل مجموعة بتصميم من اللي مفعّلين تحت)، أو اختار تصميم واحد لكل المدرجات
@export_enum("مختلط", "1 - Lusail", "2 - Mercedes-Benz", "3 - Camp Nou", "4 - Wembley", "5 - Allianz", "6 - Bird's Nest", "7 - Colosseum", "8 - Neon") var design: int = 0

# التصاميم المشاركة في وضع "مختلط"
@export_flags("Lusail", "Mercedes", "Camp Nou", "Wembley", "Allianz", "Bird's Nest", "Colosseum", "Neon") var mixed_designs: int = 255

# يولّد وقت تشغيل اللعبة (لو ما ضغطت Generate Now وحفظت المشهد). لو المدرجات محفوظة في المشهد ما بيعيد التوليد
@export var generate_on_game_start: bool = false


# =========================================================
# 03 - PLACEMENT
# =========================================================
@export_group("03 - PLACEMENT")

# غيّر الرقم = توزيع تصاميم وألوان مختلفة بنفس الإعدادات
@export var seed_value: int = 7

# المسافة بين حافة الطريق وأول المدرج. 0.8 = لازق في الجدار (الجدار بيبدأ 0.15 من الحافة وسمكه 0.5)
@export_range(0.3, 40.0, 0.1) var offset_from_wall: float = 0.8

# بيوصّل جدران القطع المتتالية في سلسلة واحدة لو الفاصل بينها أقل من الرقم ده (متر)، عشان المدرجات تلزق عند وصلات القطع
@export_range(0.0, 20.0, 0.5) var join_distance: float = 3.5

# عرض المدرج الواحد والفاصل بين مدرج والتاني (0 = لازقين في بعض زي الاستادات الحقيقية)
@export_range(6.0, 60.0, 0.5) var stand_width: float = 22.0
@export_range(0.0, 10.0, 0.05) var gap_between: float = 0.0
@export_range(3.0, 30.0, 0.5) var min_stand_width: float = 6.0

# أكبر انحناء للجدار تحت المدرج الواحد (درجة). أكتر منه = يقصّر المدرج، ولو لسه أكتر يتخطاه
@export_range(5.0, 70.0, 1.0) var max_bend_deg: float = 30.0

# أقل مسافة بين المدرج وأي طريق/جدار تاني (متر)
@export_range(0.5, 20.0, 0.5) var keep_clear: float = 2.0

# مدرجات بره المضمار بس: بيرمي شعاع من المدرج لبره، ولو لقى طريق في طريقه يبقى المدرج جوه الحلبة ويتشال.
# ده أقصى طول للشعاع (متر). 0 = تعطيل (مدرجات على الجهتين)
@export_range(0.0, 1500.0, 10.0) var infield_probe_distance: float = 400.0

@export_range(2.0, 60.0, 1.0) var min_part_length: float = 8.0

# نسبة التغطية: 1 = حوالين المضمار كله. أقل = فراغات بين مجموعات
@export_range(0.0, 1.0, 0.05) var fill_ratio: float = 1.0

# حجم المجموعة (عدد مدرجات متتالية بنفس التصميم)
@export_range(1, 30, 1) var cluster_min: int = 5
@export_range(1, 40, 1) var cluster_max: int = 10

@export var max_stands: int = 300


# =========================================================
# 04 - SHAPE
# =========================================================
@export_group("04 - SHAPE")

# مقياس حجم الاستاد (يضرب عدد الصفوف وارتفاع الواجهة). 1 = الحجم الأساسي (حوالي 10 م ارتفاع)
@export_range(0.5, 2.5, 0.05) var size_scale: float = 1.0

@export_range(0.2, 1.2, 0.05) var row_height: float = 0.5
@export_range(0.5, 2.0, 0.05) var row_depth: float = 0.9
@export_range(0.0, 3.0, 0.1) var aisle_width: float = 1.2

# الأسقف الكبيرة والمظلات
@export var create_roofs: bool = true

# لوحات إعلانات LED قدام الصف الأول (لو مقفولة: سور حديد)
@export var create_banners: bool = true
@export var create_fence: bool = true


# =========================================================
# 05 - COLORS
# =========================================================
@export_group("05 - COLORS")

# true = ألوان كل تصميم الأصلية. false = ألوان الكراسي من القائمة تحت (عشوائي لكل مجموعة)
@export var use_design_colors: bool = true

@export var seat_colors: PackedColorArray = PackedColorArray([
	Color("e63946"), Color("1d6fb8"), Color("f2b134"), Color("2a9d8f"),
	Color("f4f1de"), Color("6a4c93"), Color("ef7b45"), Color("3a86ff"),
])

@export var accent_colors: PackedColorArray = PackedColorArray([
	Color("ffd166"), Color("ef476f"), Color("06d6a0"), Color("118ab2"), Color("f8f9fa"),
])

@export var concrete_color: Color = Color("b9bcc2")
@export var metal_color: Color = Color("8f98a3")


# =========================================================
# 06 - CROWD
# =========================================================
@export_group("06 - CROWD")

@export var create_crowd: bool = true
@export_range(0.0, 1.0, 0.05) var crowd_density: float = 0.8

# المسافة بين كل متفرج والتاني (أكبر = جمهور أقل وأخف)
@export_range(0.4, 1.5, 0.05) var crowd_spacing: float = 0.7

# أبعد مسافة بيتشاف منها الجمهور (متر). بعدها بتفضل المدرجات بس. 0 = من غير حد
@export var crowd_visibility_range: float = 90.0

@export var crowd_colors: PackedColorArray = PackedColorArray([
	Color("ffffff"), Color("e63946"), Color("1d6fb8"), Color("f2b134"),
	Color("2a9d8f"), Color("ef7b45"), Color("6a4c93"), Color("222831"),
])


# =========================================================
# 07 - PERFORMANCE
# =========================================================
@export_group("07 - PERFORMANCE")

# عدد المدرجات في كل مجموعة رسم (أصغر = culling أحسن، أكبر = draw calls أقل)
@export_range(1, 40, 1) var chunk_size: int = 4

# أبعد مسافة بتتشاف منها المدرجات (0 = من غير حد). على الموبايل جرّب 220
@export var visibility_range: float = 0.0

@export var cast_shadows: bool = false

@export var create_collision: bool = false
@export_flags_3d_physics var collision_layer_stands: int = 4

# رسم الوجهين (أأمن لو شكل المدرج غريب). قفله أخف شوية
@export var double_sided: bool = true

@export var show_report: bool = true


# =========================================================
# INTERNAL
# =========================================================
const KEEP_CELL := 6.0
const DESIGN_NAMES := ["", "Lusail", "Mercedes-Benz", "Camp Nou", "Wembley", "Allianz", "Bird's Nest", "Colosseum", "Neon"]

var _mats := {}
var _samples := PackedVector3Array()
var _hash := {}

# "مروحة" المدرج: المدرج بيتشكّل كشبه منحرف بحيث حافته اليمين والشمال تمشي على اتجاه عمودي الجدار عند طرفيه،
# فالمدرجات المتجاورة تتقابل على نفس الخط وتلزق في بعض حتى في المنحنيات (من غير فجوات ولا تداخل)
var _fan_on := false
var _f_hw := 1.0
var _f_xl := 0.0
var _f_zl := 0.0
var _f_sl := 0.0
var _f_xr := 0.0
var _f_zr := 0.0
var _f_sr := 0.0


class _Poly extends RefCounted:
	var pts := PackedVector3Array()
	var outs := PackedVector3Array()
	var cum := PackedFloat32Array()
	var total := 0.0

	func setup(p: PackedVector3Array, o: PackedVector3Array, closed: bool) -> void:
		pts = PackedVector3Array()
		outs = PackedVector3Array()
		for i in range(p.size()):
			if pts.size() > 0:
				var d := Vector2(p[i].x - pts[pts.size() - 1].x, p[i].z - pts[pts.size() - 1].z).length()
				if d < 0.02:
					continue
			pts.append(p[i])
			outs.append(o[i])

		if closed and pts.size() > 2:
			pts.append(pts[0])
			outs.append(outs[0])

		cum = PackedFloat32Array()
		cum.resize(pts.size())
		var acc := 0.0

		for i in range(pts.size()):
			if i > 0:
				acc += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
			cum[i] = acc

		total = acc

	func _seg(s: float) -> int:
		var lo := 0
		var hi := pts.size() - 2

		while lo < hi:
			var mid := (lo + hi + 1) >> 1

			if cum[mid] <= s:
				lo = mid
			else:
				hi = mid - 1

		return lo

	func _t(s: float, i: int) -> float:
		var l := cum[i + 1] - cum[i]

		if l < 0.0001:
			return 0.0

		return clampf((s - cum[i]) / l, 0.0, 1.0)

	func pos_at(s: float) -> Vector3:
		s = clampf(s, 0.0, total)
		var i := _seg(s)
		return pts[i].lerp(pts[i + 1], _t(s, i))

	func out_at(s: float) -> Vector3:
		s = clampf(s, 0.0, total)
		var i := _seg(s)
		return outs[i].lerp(outs[i + 1], _t(s, i))

	func tan_at(s: float) -> Vector3:
		var a := pos_at(s - 0.6)
		var b := pos_at(s + 0.6)
		var d := b - a
		d.y = 0.0

		if d.length_squared() < 0.000001:
			return Vector3.RIGHT

		return d.normalized()


func _ready() -> void:
	if Engine.is_editor_hint() or not generate_on_game_start:
		return

	if _find_generated() != null:
		return

	await get_tree().process_frame
	_generate()


# =========================================================
# MAIN
# =========================================================
func _generate() -> void:
	_clear_generated()

	var edges := _find_edges_node()

	if edges == null:
		push_error("GRANDSTANDS: ما لقيت TrackOuterEdges. استبدل rybvgh.gd بالنسخة المعدّلة واضغط Generate Now في المولّد الأول.")
		return

	var parts: Array = edges.get_meta("parts", [])
	_samples = edges.get_meta("road_samples", PackedVector3Array())
	_build_hash()

	if parts.is_empty():
		push_error("GRANDSTANDS: مفيش جدران خارجية في بيانات المولّد.")
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var stands: Array = []
	var stats := {"parts": 0, "skip_bend": 0, "skip_clear": 0, "skip_overlap": 0, "skip_gap": 0, "skip_infield": 0, "joined": 0}

	var chains := _stitch(parts, stats)

	for ch in chains:
		var d := ch as Dictionary
		var poly := _Poly.new()
		poly.setup(d["pts"], d["outs"], bool(d.get("closed", false)))

		if poly.pts.size() < 2 or poly.total < min_part_length:
			continue

		stats["parts"] += 1
		_place_along(poly, rng, stands, stats)

		if stands.size() >= max_stands:
			break

	if stands.is_empty():
		push_warning("GRANDSTANDS: ما اتحطش ولا مدرج. جرّب تقلّل keep_clear أو تقفل infield_probe_distance (0).")
		return

	_build_all(stands, rng)

	if show_report:
		_print_report(stands, stats)


func _enabled_designs() -> Array[int]:
	var out: Array[int] = []

	if design > 0:
		out.append(design)
		return out

	for i in range(8):
		if (mixed_designs >> i) & 1:
			out.append(i + 1)

	if out.is_empty():
		out.append(1)

	return out


func _pick_design(rng: RandomNumberGenerator, list: Array[int], last: int) -> int:
	if list.size() == 1:
		return list[0]

	var d := list[rng.randi() % list.size()]
	var guard := 0

	while d == last and guard < 6:
		d = list[rng.randi() % list.size()]
		guard += 1

	return d


func _rand_col(rng: RandomNumberGenerator, arr: PackedColorArray, fallback: Color) -> Color:
	if arr.size() == 0:
		return fallback

	return arr[rng.randi() % arr.size()]


# =========================================================
# توصيل الجدران: المولّد بيدّي جدار منفصل لكل قطعة طريق. هنا بنوصّل الجدران اللي نهايتها قريبة من بداية التانية
# (نفس الجهة واتجاه متقارب) في سلسلة واحدة، عشان المدرجات تعدّي وصلات القطع من غير فراغ.
# =========================================================
func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _end_tangent(pts: PackedVector3Array, at_end: bool) -> Vector3:
	var n := pts.size()
	var t: Vector3

	if at_end:
		t = pts[n - 1] - pts[maxi(n - 3, 0)]
	else:
		t = pts[mini(2, n - 1)] - pts[0]

	t.y = 0.0

	if t.length_squared() < 0.000001:
		return Vector3.ZERO

	return t.normalized()


func _stitch(parts: Array, stats: Dictionary) -> Array:
	var raw: Array = []

	for pr in parts:
		var d := pr as Dictionary
		var pp: PackedVector3Array = d["pts"]

		if pp.size() < 2:
			continue

		raw.append({"pts": pp.duplicate(), "outs": (d["outs"] as PackedVector3Array).duplicate(), "closed": bool(d.get("closed", false))})

	var used: Array[bool] = []
	used.resize(raw.size())
	used.fill(false)

	var chains: Array = []

	for i in range(raw.size()):
		if used[i]:
			continue

		used[i] = true
		var cur := raw[i] as Dictionary

		if bool(cur["closed"]) or join_distance <= 0.0:
			chains.append(cur)
			continue

		var pts: PackedVector3Array = cur["pts"]
		var outs: PackedVector3Array = cur["outs"]

		# نكمّل من الآخر، وبعدين نعكس ونكمّل من الأول
		for pass_i in range(2):
			var extended := true

			while extended:
				extended = false
				var ep := pts[pts.size() - 1]
				var et := _end_tangent(pts, true)
				var eo := outs[outs.size() - 1]
				var best := -1
				var best_rev := false
				var best_d := join_distance

				for j in range(raw.size()):
					if used[j]:
						continue

					var cand := raw[j] as Dictionary

					if bool(cand["closed"]):
						continue

					var cp: PackedVector3Array = cand["pts"]
					var co: PackedVector3Array = cand["outs"]

					for rev in [false, true]:
						var sp: Vector3 = cp[cp.size() - 1] if rev else cp[0]
						var so: Vector3 = co[co.size() - 1] if rev else co[0]
						var d2 := _flat_dist(ep, sp)

						if d2 >= best_d or absf(ep.y - sp.y) > 3.0:
							continue

						var tc: Vector3

						if rev:
							var cr := cp.duplicate()
							cr.reverse()
							tc = _end_tangent(cr, false)
						else:
							tc = _end_tangent(cp, false)

						if et != Vector3.ZERO and tc != Vector3.ZERO and et.dot(tc) < 0.5:
							continue

						if eo.dot(so) < 0.4:
							continue

						best = j
						best_rev = rev
						best_d = d2

				if best >= 0:
					var bp := (raw[best] as Dictionary)["pts"] as PackedVector3Array
					var bo := (raw[best] as Dictionary)["outs"] as PackedVector3Array
					bp = bp.duplicate()
					bo = bo.duplicate()

					if best_rev:
						bp.reverse()
						bo.reverse()

					pts.append_array(bp)
					outs.append_array(bo)
					used[best] = true
					extended = true
					stats["joined"] += 1

			if pass_i == 0:
				pts.reverse()
				outs.reverse()

		chains.append({"pts": pts, "outs": outs, "closed": false})

	return chains


# =========================================================
# التوزيع: بنقسّم السلسلة من أولها لآخرها من غير بقايا ولا فراغات
# =========================================================
func _place_along(poly: _Poly, rng: RandomNumberGenerator, stands: Array, stats: Dictionary) -> void:
	var list := _enabled_designs()
	var s := 0.0
	var run_left := rng.randi_range(cluster_min, maxi(cluster_min, cluster_max))
	var skip_left := 0
	var cur_design := _pick_design(rng, list, -1)
	var pal_a := _rand_col(rng, seat_colors, Color.RED)
	var pal_b := _rand_col(rng, seat_colors, Color.BLUE)
	var layout := _layout(cur_design, pal_a, pal_b)

	while poly.total - s > 0.8 and stands.size() < max_stands:
		var rem := poly.total - s
		var w := minf(stand_width, rem)

		# المنحنيات: بنقصّر المدرج لحد ما الانحناء يبقى مقبول (من غير ما نسيب فراغ: لو لسه كتير بناخد أقل عرض)
		var tries := 0
		var bend := _bend_deg(poly, s, w)

		while bend > max_bend_deg and w > min_stand_width and tries < 10:
			w = maxf(w * 0.85, min_stand_width)
			bend = _bend_deg(poly, s, w)
			tries += 1

		# لو اللي فاضل بعد المدرج ده صغير: نمدّ المدرج لآخر السلسلة بدل ما نسيب بقية
		if rem - w < min_stand_width:
			w = rem

		# فراغ مقصود بين مجموعات (لو fill_ratio < 1)
		if skip_left > 0:
			skip_left -= 1
			s += w + gap_between
			continue

		var p0 := poly.pos_at(s)
		var p1 := poly.pos_at(s + w)
		var pc := p0.lerp(p1, 0.5)
		var t := p1 - p0
		t.y = 0.0

		if t.length_squared() < 0.0001:
			s += w + gap_between
			continue

		t = t.normalized()

		var n := Vector3(-t.z, 0.0, t.x)
		var o_mid := poly.out_at(s + w * 0.5)
		o_mid.y = 0.0

		if n.dot(o_mid) < 0.0:
			n = -n

		# في المنحنيات الجدار بيبرز قدام الخط المستقيم بين طرفي المدرج: نبعد المدرج بقد البروز عشان ما يدخلش في الجدار
		var bulge := 0.0
		var ns := maxi(int(w / 2.0), 2)

		for k in range(ns + 1):
			var pk := poly.pos_at(s + w * float(k) / float(ns))
			bulge = maxf(bulge, (pk - pc).dot(n))

		var base := pc + n * (offset_from_wall + bulge)
		base.y = minf(p0.y, p1.y) - 0.02

		var xf := Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), base)
		var z_front := -0.3
		var z_back := float(layout["depth"]) + 3.0
		var fan := _make_fan(poly, s, w, n, xf, offset_from_wall + bulge, z_back)

		# جوه الحلبة؟ (لو في طريق قدام المدرج على نفس اتجاهه)
		if infield_probe_distance > 0.0 and _faces_track(base, n, z_back):
			stats["skip_infield"] += 1
			s += w + gap_between
			continue

		if not _is_clear(xf, fan, z_front, z_back, base.y):
			stats["skip_clear"] += 1
			s += w + gap_between
			continue

		if _overlaps(stands, xf, fan, z_front, z_back):
			stats["skip_overlap"] += 1
			s += w + gap_between
			continue

		stands.append({
			"xf": xf,
			"w": w,
			"z0": z_front,
			"z1": z_back,
			"design": cur_design,
			"layout": layout,
			"fan": fan,
			"accent": _rand_col(rng, accent_colors, Color.WHITE),
			"fill": clampf(crowd_density * rng.randf_range(0.7, 1.15), 0.0, 1.0),
			"mast": rng.randf() < 0.4,
		})

		s += w + gap_between
		run_left -= 1

		if run_left <= 0:
			run_left = rng.randi_range(cluster_min, maxi(cluster_min, cluster_max))
			cur_design = _pick_design(rng, list, cur_design)
			pal_a = _rand_col(rng, seat_colors, Color.RED)
			pal_b = _rand_col(rng, seat_colors, Color.BLUE)
			layout = _layout(cur_design, pal_a, pal_b)

			if rng.randf() > fill_ratio:
				skip_left = rng.randi_range(1, 3)
				stats["skip_gap"] += skip_left


func _bend_deg(poly: _Poly, s: float, w: float) -> float:
	var a := poly.tan_at(s + 0.6)
	var b := poly.tan_at(s + w - 0.6)
	return rad_to_deg(a.angle_to(b))


# =========================================================
# CLEARANCE / OVERLAP / INFIELD
# =========================================================
func _build_hash() -> void:
	_hash.clear()

	for i in range(_samples.size()):
		var key := Vector2i(int(floor(_samples[i].x / KEEP_CELL)), int(floor(_samples[i].z / KEEP_CELL)))

		if not _hash.has(key):
			_hash[key] = PackedInt32Array()

		var arr: PackedInt32Array = _hash[key]
		arr.append(i)
		_hash[key] = arr


func _has_road_near(p: Vector3, radius: float, base_y: float) -> bool:
	var cx := int(floor(p.x / KEEP_CELL))
	var cz := int(floor(p.z / KEEP_CELL))
	var r2 := radius * radius

	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)

			if not _hash.has(key):
				continue

			for idx in (_hash[key] as PackedInt32Array):
				var sp := _samples[idx]

				if absf(sp.y - base_y) > 8.0:
					continue

				var ddx := sp.x - p.x
				var ddz := sp.z - p.z

				if ddx * ddx + ddz * ddz <= r2:
					return true

	return false


# المدرج ده وشّه ناحية طريق تاني (يعني هو جوه الحلبة)؟ بنرمي شعاع من وراه لقدام (اتجاه n) ونشوف لو بيقابل طريق
func _faces_track(base: Vector3, n: Vector3, z_back: float) -> bool:
	var start := z_back + 2.0
	var steps := int(infield_probe_distance / 4.0)

	for i in range(steps):
		var p := base + n * (start + 4.0 * float(i))

		if _has_road_near(p, 5.0, base.y):
			return true

	return false


func _norm_at(poly: _Poly, s: float, ref_n: Vector3) -> Vector3:
	var t := poly.tan_at(s)
	var nn := Vector3(-t.z, 0.0, t.x)

	if nn.dot(ref_n) < 0.0:
		nn = -nn

	return nn


# [x, z, slope] لحافة المدرج عند طرف: نقطة الجدار + عمودي الجدار × المسافة
func _end_params(pt: Vector3, nn: Vector3, d_front: float, base: Vector3, x_axis: Vector3, n: Vector3) -> Array:
	var c := pt + nn * d_front - base
	var den := maxf(nn.dot(n), 0.3)
	return [c.dot(x_axis), c.dot(n), nn.dot(x_axis) / den]


func _make_fan(poly: _Poly, s: float, w: float, n: Vector3, xf: Transform3D, d_front: float, z_back: float) -> Dictionary:
	var x_axis := xf.basis.x
	var base := xf.origin
	var ps := poly.pos_at(s)
	var pe := poly.pos_at(s + w)
	var ns := _norm_at(poly, s, n)
	var ne := _norm_at(poly, s + w, n)
	var lp := ps
	var rp := pe
	var ln := ns
	var rn := ne

	if (pe - ps).dot(x_axis) < 0.0:
		lp = pe
		rp = ps
		ln = ne
		rn = ns

	var left := _end_params(lp, ln, d_front, base, x_axis, n)
	var right := _end_params(rp, rn, d_front, base, x_axis, n)

	# حد التقارب: في المنحنيات الداخلية الحواف بتقرّب من بعض، ما نخليهاش تقفل المدرج
	var conv := 0.3 * w / maxf(z_back, 1.0)
	var sl := minf(float(left[2]), conv)
	var sr := maxf(float(right[2]), -conv)

	var wf := (float(right[0]) + sr * (0.0 - float(right[1]))) - (float(left[0]) + sl * (0.0 - float(left[1])))
	var wb := (float(right[0]) + sr * (z_back - float(right[1]))) - (float(left[0]) + sl * (z_back - float(left[1])))

	return {
		"hw": w * 0.5,
		"xl": float(left[0]), "zl": float(left[1]), "sl": sl,
		"xr": float(right[0]), "zr": float(right[1]), "sr": sr,
		"wmax": maxf(wf, wb),
	}


func _fan_edge(f: Dictionary, z: float, left: bool) -> float:
	if left:
		return float(f["xl"]) + float(f["sl"]) * (z - float(f["zl"]))

	return float(f["xr"]) + float(f["sr"]) * (z - float(f["zr"]))


func _set_fan(f: Dictionary) -> void:
	_fan_on = true
	_f_hw = float(f["hw"])
	_f_xl = float(f["xl"])
	_f_zl = float(f["zl"])
	_f_sl = float(f["sl"])
	_f_xr = float(f["xr"])
	_f_zr = float(f["zr"])
	_f_sr = float(f["sr"])


func _clear_fan() -> void:
	_fan_on = false


# تحويل نقطة من إحداثيات التصميم (مستطيل) لإحداثيات المدرج الفعلي (شبه منحرف)
func _fan_map(p: Vector3) -> Vector3:
	if not _fan_on:
		return p

	var u := (p.x + _f_hw) / (_f_hw * 2.0)
	var xl := _f_xl + _f_sl * (p.z - _f_zl)
	var xr := _f_xr + _f_sr * (p.z - _f_zr)
	return Vector3(lerpf(xl, xr, u), p.y, p.z)


# شبه منحرف المدرج على المستوى الأفقي (للتداخل والمسافات). inset موجب = بيصغّر، سالب = بيكبّر
func _trap2d(xf: Transform3D, f: Dictionary, z0: float, z1: float, inset: float) -> PackedVector2Array:
	var c := PackedVector2Array()

	for p in [
		Vector3(_fan_edge(f, z0, true) + inset, 0.0, z0),
		Vector3(_fan_edge(f, z0, false) - inset, 0.0, z0),
		Vector3(_fan_edge(f, z1, false) - inset, 0.0, z1),
		Vector3(_fan_edge(f, z1, true) + inset, 0.0, z1),
	]:
		var q := xf * (p as Vector3)
		c.append(Vector2(q.x, q.z))

	return c


# فيه طريق/جدار قريب من المدرج؟ (بنتجاهل حافة الطريق بتاعتنا اللي المدرج لازق فيها)
func _is_clear(xf: Transform3D, f: Dictionary, z0: float, z1: float, base_y: float) -> bool:
	var c := _trap2d(xf, f, z0 - keep_clear, z1 + keep_clear, -keep_clear)
	var mn := c[0]
	var mx := c[0]

	for p in c:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))

	var x_axis := xf.basis.x
	var z_axis := xf.basis.z
	var own_edge := -offset_from_wall + 0.4

	for cx in range(int(floor(mn.x / KEEP_CELL)), int(floor(mx.x / KEEP_CELL)) + 1):
		for cz in range(int(floor(mn.y / KEEP_CELL)), int(floor(mx.y / KEEP_CELL)) + 1):
			var key := Vector2i(cx, cz)

			if not _hash.has(key):
				continue

			for idx in (_hash[key] as PackedInt32Array):
				var sp := _samples[idx]

				if absf(sp.y - base_y) > 6.0:
					continue

				var rel := sp - xf.origin
				var lz := rel.dot(z_axis)

				# قدام حافة الطريق بتاعتنا = المضمار نفسه، مش عائق
				if lz < own_edge:
					continue

				var lx := rel.dot(x_axis)
				var zc := clampf(lz, z0, z1)
				var dx := maxf(maxf(_fan_edge(f, zc, true) - lx, lx - _fan_edge(f, zc, false)), 0.0)
				var dz := maxf(maxf(z0 - lz, lz - z1), 0.0)

				if Vector2(dx, dz).length() < keep_clear:
					return false

	return true


func _overlaps(stands: Array, xf: Transform3D, f: Dictionary, z0: float, z1: float) -> bool:
	var mine := _trap2d(xf, f, z0, z1, 0.06)
	var my_c := Vector2(xf.origin.x, xf.origin.z)
	var my_r := Vector2(float(f["wmax"]) * 0.5, maxf(absf(z0), absf(z1))).length() + 6.0

	for other in stands:
		var o := other as Dictionary
		var oxf: Transform3D = o["xf"]
		var ofan := o["fan"] as Dictionary
		var oc := Vector2(oxf.origin.x, oxf.origin.z)
		var o_r := Vector2(float(ofan["wmax"]) * 0.5, maxf(absf(float(o["z0"])), absf(float(o["z1"])))).length() + 6.0

		if my_c.distance_to(oc) > my_r + o_r:
			continue

		var theirs := _trap2d(oxf, ofan, float(o["z0"]), float(o["z1"]), 0.06)

		if not Geometry2D.intersect_polygons(mine, theirs).is_empty():
			return true

	return false


# =========================================================
# LAYOUT: طبقات المدرج (بتتحسب مرة لكل مجموعة)
# =========================================================
func _design_cfg(d: int) -> Dictionary:
	match d:
		1:
			return {"tiers": [[8, Color("e4b84d"), Color("f6efdc")], [9, Color("c99a3c"), Color("f6efdc")]], "wall": Color("c99a3c"), "walk": 2.4}
		2:
			return {"tiers": [[8, Color("c8102e"), Color("1b1d22")], [8, Color("1b1d22"), Color("d9dde3")]], "wall": Color("1b1d22"), "walk": 2.4}
		3:
			return {"tiers": [[7, Color("004d98"), Color("a50044")], [6, Color("a50044"), Color("004d98")], [7, Color("004d98"), Color("a50044")]], "wall": Color("c9ccd2"), "walk": 1.8}
		4:
			return {"tiers": [[8, Color("d1202f"), Color("f2f4f7")], [8, Color("c21a29"), Color("e9ecf1")]], "wall": Color("e6e9ee"), "walk": 2.4}
		5:
			return {"tiers": [[7, Color("e30613"), Color("ffffff")], [8, Color("e30613"), Color("f1f1f1")]], "wall": Color("eceff3"), "walk": 2.2}
		6:
			return {"tiers": [[8, Color("b4161b"), Color("3a3d44")], [8, Color("b4161b"), Color("3a3d44")]], "wall": Color("7d1a1a"), "walk": 2.2}
		7:
			return {"tiers": [[9, Color("c1693c"), Color("e8d5a8")], [8, Color("d9b47a"), Color("e8d5a8")]], "wall": Color("d9c4a0"), "walk": 2.2}
		8:
			return {"tiers": [[8, Color("16213e"), Color("00a8c6")], [8, Color("0f1a33"), Color("7a2bd6")]], "wall": Color("0b1020"), "walk": 2.4}

	return {"tiers": [[8, Color.RED, Color.WHITE], [8, Color.RED, Color.WHITE]], "wall": concrete_color, "walk": 2.4}


func _layout(d: int, pal_a: Color, pal_b: Color) -> Dictionary:
	var cfg := _design_cfg(d)
	var walk: float = cfg["walk"]
	var tiers: Array = []
	var walks: Array = []
	var z := 0.0
	var y := 0.0
	var ti := 0

	for t in (cfg["tiers"] as Array):
		var rows_n := maxi(int(round(float(t[0]) * size_scale)), 2)
		var rh := row_height * (1.0 + 0.12 * float(ti))

		if ti > 0:
			walks.append({"z0": z, "z1": z + walk, "y": y})
			z += walk
			y += 0.6

		var a: Color = t[1]
		var b: Color = t[2]

		if not use_design_colors:
			a = pal_a
			b = pal_b

		tiers.append({"z0": z, "y0": y, "rows": rows_n, "rh": rh, "a": a, "b": b})
		z += float(rows_n) * row_depth
		y += float(rows_n) * rh
		ti += 1

	var last := tiers[tiers.size() - 1] as Dictionary

	return {
		"tiers": tiers,
		"walks": walks,
		"depth": z,
		"top_y": y,
		"upper_z0": last["z0"],
		"upper_y0": last["y0"],
		"wall": cfg["wall"],
	}


# =========================================================
# BUILD
# =========================================================
func _build_all(stands: Array, rng: RandomNumberGenerator) -> void:
	var generated := Node3D.new()
	generated.name = GENERATED_NAME
	generated.set_meta(META_GENERATED, true)
	generated.top_level = true
	add_child(generated)
	generated.global_transform = Transform3D.IDENTITY

	var torso_mesh := _person_mesh(false)
	var head_mesh := _person_mesh(true)
	var crowd_mat := StandardMaterial3D.new()
	crowd_mat.vertex_color_use_as_albedo = true
	crowd_mat.roughness = 1.0
	crowd_mat.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK

	var chunk_index := 0
	var i := 0

	while i < stands.size():
		var tools := {}
		var t_xf: Array[Transform3D] = []
		var t_col: Array[Color] = []
		var h_xf: Array[Transform3D] = []
		var h_col: Array[Color] = []
		var body: StaticBody3D = null

		if create_collision:
			body = StaticBody3D.new()
			body.name = "StandColliders_%d" % chunk_index
			body.collision_layer = collision_layer_stands
			body.collision_mask = 0

		for k in range(chunk_size):
			if i >= stands.size():
				break

			var st := stands[i] as Dictionary
			_build_stand(tools, st)

			if create_crowd and crowd_density > 0.0:
				_add_crowd(st, rng, t_xf, t_col, h_xf, h_col)

			if body != null:
				var lay: Dictionary = st["layout"]
				var w: float = st["w"]
				var depth: float = lay["depth"]
				var h: float = float(lay["top_y"]) + 1.6
				var shape := BoxShape3D.new()
				shape.size = Vector3(w, h, depth + 0.5)
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.transform = Transform3D(Basis(), Vector3(0.0, h * 0.5, depth * 0.5))
				var holder := Node3D.new()
				holder.transform = st["xf"]
				holder.add_child(cs)
				body.add_child(holder)

			i += 1

		var mi := MeshInstance3D.new()
		mi.name = "Stands_%d" % chunk_index
		mi.mesh = _commit(tools)
		_apply_visibility(mi, visibility_range)
		generated.add_child(mi)

		if t_xf.size() > 0:
			_add_multimesh(generated, "Crowd_%d" % chunk_index, torso_mesh, t_xf, t_col, crowd_mat)
			_add_multimesh(generated, "CrowdHeads_%d" % chunk_index, head_mesh, h_xf, h_col, crowd_mat)

		if body != null:
			generated.add_child(body)

		chunk_index += 1

	_set_owner(generated, _scene_root())


func _apply_visibility(g: GeometryInstance3D, range_end: float) -> void:
	if range_end > 0.0:
		g.visibility_range_end = range_end

	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, xfs: Array[Transform3D], cols: Array[Color], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()

	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])

	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	_apply_visibility(inst, crowd_visibility_range if crowd_visibility_range > 0.0 else visibility_range)
	parent.add_child(inst)


# ---------------------------------------------------------
# الجزء المشترك لكل التصاميم: أساس + طبقات + ممرات + جدار خلفي + سور/لوحات
# (إحداثيات محلية: x عرض، y فوق، z لورا بعيد عن الطريق، z=0 الصف الأول)
# ---------------------------------------------------------
func _bowl(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var depth: float = L["depth"]
	var top_y: float = L["top_y"]
	var wall: Color = L["wall"]
	var conc_d := concrete_color.darkened(0.22)
	var conc_l := concrete_color.lightened(0.14)
	var aisle := aisle_width if w >= 9.0 else 0.0

	# أساس
	_box(tools, xf, -hw, hw, -1.6, 0.05, -0.3, depth + 0.8, conc_d, conc_d)

	# ممرات بين الطبقات
	for wk in (L["walks"] as Array):
		var wd := wk as Dictionary
		_box(tools, xf, -hw, hw, 0.0, float(wd["y"]), float(wd["z0"]), float(wd["z1"]), conc_d, conc_l)

	var tiers: Array = L["tiers"]

	for ti in range(tiers.size()):
		var t := tiers[ti] as Dictionary
		var rows_n: int = t["rows"]
		var rh: float = t["rh"]
		var z0: float = t["z0"]
		var y0: float = t["y0"]
		var sa: Color = t["a"]
		var sb: Color = t["b"]

		for r in range(rows_n):
			var za := z0 + float(r) * row_depth
			var zb := za + row_depth
			var yt := y0 + float(r + 1) * rh
			var seat := sa if r % 2 == 0 else sb
			var riser := seat.darkened(0.45)
			var back := seat.darkened(0.2)

			if aisle > 0.0:
				var ha := aisle * 0.5
				_box(tools, xf, -hw, -ha, 0.0, yt, za, zb, riser, seat)
				_box(tools, xf, ha, hw, 0.0, yt, za, zb, riser, seat)
				_box(tools, xf, -ha, ha, 0.0, yt, za, zb, conc_d, conc_l)
				_box(tools, xf, -hw, -ha, yt, yt + 0.34, zb - 0.12, zb, back, back)
				_box(tools, xf, ha, hw, yt, yt + 0.34, zb - 0.12, zb, back, back)
			else:
				_box(tools, xf, -hw, hw, 0.0, yt, za, zb, riser, seat)
				_box(tools, xf, -hw, hw, yt, yt + 0.34, zb - 0.12, zb, back, back)

		# سور زجاجي/معدن قدام كل طبقة بعد الأولى
		if ti > 0:
			var wy := y0 - 0.6
			_box(tools, xf, -hw, hw, wy, wy + 0.95, z0 - 0.16, z0 - 0.06, metal_color, metal_color.lightened(0.2))

	# جدار خلفي
	_box(tools, xf, -hw, hw, 0.0, top_y + 1.6, depth, depth + 0.5, wall, wall.lightened(0.1))

	# قدام الصف الأول: لوحات LED أو سور
	if create_banners:
		var ac: Color = st["accent"]
		_box(tools, xf, -hw, hw, 0.0, 0.95, -0.24, -0.04, ac, ac)
		_box(tools, xf, -hw, hw, 0.42, 0.56, -0.27, -0.24, Color.WHITE, Color.WHITE)
	elif create_fence:
		var posts := maxi(int(w / 2.5) + 1, 2)

		for p in range(posts):
			var x := -hw + w * float(p) / float(posts - 1)
			_box(tools, xf, x - 0.04, x + 0.04, 0.0, 0.9, -0.14, -0.06, metal_color, metal_color)

		_box(tools, xf, -hw, hw, 0.8, 0.9, -0.16, -0.04, metal_color.lightened(0.15), metal_color.lightened(0.15))


func _build_stand(tools: Dictionary, st: Dictionary) -> void:
	_set_fan(st["fan"])
	_bowl(tools, st)

	match int(st["design"]):
		1:
			_d_lusail(tools, st)
		2:
			_d_mercedes(tools, st)
		3:
			_d_campnou(tools, st)
		4:
			_d_wembley(tools, st)
		5:
			_d_allianz(tools, st)
		6:
			_d_birdsnest(tools, st)
		7:
			_d_colosseum(tools, st)
		8:
			_d_neon(tools, st)

	_clear_fan()


# ---------------------------------------------------------
# 1) LUSAIL: واجهة ذهبية بزعانف رأسية + سقف ضخم مائل بحافة مضيئة
# ---------------------------------------------------------
func _d_lusail(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var gold := Color("d9a93f")
	var gold_d := Color("8a6420")
	var gold_l := Color("f3d98a")

	var nf := maxi(int(w / 0.9), 4)
	var step := w / float(nf)

	for i in range(nf):
		var x := -hw + (float(i) + 0.5) * step
		var col := gold_d if i % 2 == 0 else gold_l
		_box(tools, xf, x - step * 0.38, x + step * 0.38, 0.0, H + 3.4, zo, zo + 0.32, col, col)

	_box(tools, xf, -hw, hw, H + 3.4, H + 4.1, zb, zo + 0.6, gold_d, gold)

	if create_roofs:
		var zf := uz - 1.8
		var yf := uy + 5.4
		var yb := H + 5.2
		var zr := zb + 2.2
		_slab(tools, xf, -hw, hw, zf, yf, zr, yb, 0.5, gold_d.darkened(0.45), gold_l)
		_box(tools, xf, -hw, hw, yf - 0.14, yf + 0.14, zf - 0.08, zf + 0.12, GLOW_WARM, GLOW_WARM)

		var nm := maxi(int(w / 6.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.4 + (w - 0.8) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.22, x + 0.22, 0.0, yb - 0.4, zo + 0.35, zo + 0.8, metal_color, metal_color)


# ---------------------------------------------------------
# 2) MERCEDES-BENZ: واجهة سودا بشبكة X فضية + سقف بتلات زاوية
# ---------------------------------------------------------
func _d_mercedes(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var silver := Color("d9dde3")
	var black := Color("1b1d22")
	var Hf := H + 2.6

	var np := maxi(int(w / 4.0), 2)
	var sw := w / float(np)

	for i in range(np):
		var x0 := -hw + float(i) * sw
		var x1 := x0 + sw
		_rod(tools, xf, Vector3(x0, 0.0, zo + 0.08), Vector3(x1, Hf, zo + 0.08), 0.1, silver)
		_rod(tools, xf, Vector3(x0, Hf, zo + 0.08), Vector3(x1, 0.0, zo + 0.08), 0.1, silver)
		_box(tools, xf, x0 - 0.1, x0 + 0.1, 0.0, Hf, zo, zo + 0.2, silver.darkened(0.15), silver)

	_box(tools, xf, hw - 0.1, hw + 0.1, 0.0, Hf, zo, zo + 0.2, silver.darkened(0.15), silver)
	_box(tools, xf, -hw, hw, Hf, Hf + 0.6, zb, zo + 0.4, silver.darkened(0.1), silver)

	if create_roofs:
		var n := maxi(int(w / 3.0), 3)
		var pw := w / float(n)

		for i in range(n):
			var x0 := -hw + float(i) * pw
			var up := float(i % 2)
			var yf := uy + 4.8 + up * 1.4
			var yb := H + 3.8 + up * 1.8
			var col := silver if i % 2 == 0 else Color("f4f6f9")
			_slab(tools, xf, x0 + 0.04, x0 + pw - 0.04, uz - 0.6, yf, zb + 2.0, yb, 0.35, black, col)
			_box(tools, xf, x0 + 0.04, x0 + pw - 0.04, yf - 0.1, yf + 0.1, uz - 0.66, uz - 0.5, GLOW_WHITE, GLOW_WHITE)

		var nm := maxi(int(w / 7.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.3 + (w - 0.6) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.18, x + 0.18, 0.0, H + 3.6, zo + 0.3, zo + 0.7, silver, silver)


# ---------------------------------------------------------
# 3) CAMP NOU: طبقات مفتوحة، أعمدة خرسانية، أبراج إنارة، مظلة خفيفة في الصفوف الأخيرة
# ---------------------------------------------------------
func _d_campnou(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var blue := Color("004d98")
	var garnet := Color("a50044")
	var conc := Color("d5d8de")

	var nb := maxi(int(w / 4.0) + 1, 2)

	for i in range(nb):
		var x := -hw + 0.35 + (w - 0.7) * float(i) / float(nb - 1)
		_box(tools, xf, x - 0.4, x + 0.4, 0.0, H + 2.4, zo, zo + 0.7, conc, conc)

	_box(tools, xf, -hw, hw, H + 1.6, H + 2.0, zb, zo + 0.8, blue, blue)
	_box(tools, xf, -hw, hw, H + 2.0, H + 2.4, zb, zo + 0.8, garnet, garnet)

	if create_roofs:
		var yf := H + 1.7
		var yb := H + 2.6
		_slab(tools, xf, -hw, hw, zb - 4.4, yf, zb + 1.2, yb, 0.22, blue.darkened(0.3), Color("f4f6fa"))

		var nm := maxi(int(w / 8.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.4 + (w - 0.8) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.12, x + 0.12, 0.0, yb - 0.2, zb + 0.9, zb + 1.1, metal_color, metal_color)

	if bool(st["mast"]):
		for sx in [-1.0, 1.0]:
			var x := (hw - 0.8) * float(sx)
			_box(tools, xf, x - 0.16, x + 0.16, 0.0, H + 9.5, zo + 0.9, zo + 1.3, metal_color, metal_color)
			_box(tools, xf, x - 1.4, x + 1.4, H + 8.0, H + 9.6, zo + 0.7, zo + 0.9, GLOW_WHITE, GLOW_WHITE)


# ---------------------------------------------------------
# 4) WEMBLEY: سقف أبيض عملاق بجمالون وإضاءة LED تحته
# ---------------------------------------------------------
func _d_wembley(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var white := Color("f2f4f7")
	var steel := Color("c5cbd3")
	var red := Color("c21a29")

	_box(tools, xf, -hw, hw, H * 0.5, H * 0.5 + 0.7, zo, zo + 0.15, red, red)
	_box(tools, xf, -hw, hw, H + 1.6, H + 2.4, zb, zo + 0.5, steel, white)

	if create_roofs:
		var zf := uz - 2.4
		var yf := uy + 4.2
		var yb := H + 4.6
		var zr := zb + 2.6
		_slab(tools, xf, -hw, hw, zf, yf, zr, yb, 0.3, steel.darkened(0.2), white)

		# جمالون الحافة الأمامية
		var nz := maxi(int(w / 2.0), 4)
		var sz := w / float(nz)
		_rod(tools, xf, Vector3(-hw, yf - 1.5, zf), Vector3(hw, yf - 1.5, zf), 0.1, steel)
		_rod(tools, xf, Vector3(-hw, yf - 0.15, zf), Vector3(hw, yf - 0.15, zf), 0.1, steel)

		for i in range(nz):
			var x0 := -hw + float(i) * sz
			var x1 := x0 + sz
			var a := Vector3(x0, yf - 1.5 if i % 2 == 0 else yf - 0.15, zf)
			var b := Vector3(x1, yf - 0.15 if i % 2 == 0 else yf - 1.5, zf)
			_rod(tools, xf, a, b, 0.08, steel)

		_box(tools, xf, -hw, hw, yf - 1.62, yf - 1.52, zf + 0.1, zf + 0.5, GLOW_WHITE, GLOW_WHITE)

		var nm := maxi(int(w / 5.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.4 + (w - 0.8) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.2, x + 0.2, 0.0, yb - 0.3, zo + 0.35, zo + 0.8, steel, steel)


# ---------------------------------------------------------
# 5) ALLIANZ: واجهة معينات مضيئة + سقف أبيض ناعم بحافة حمرا
# ---------------------------------------------------------
func _d_allianz(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var Hf := H + 3.2
	var cell := 1.8
	var cols_n := maxi(int(w / cell), 3)
	var cw := w / float(cols_n)
	var rows_n := maxi(int(Hf / cell), 2)
	var ch := Hf / float(rows_n)
	var palette: Array[Color] = [GLOW_RED, GLOW_WHITE, GLOW_BLUE]

	_box(tools, xf, -hw, hw, H + 1.6, Hf, zb, zo, Color("eceff3"), Color("eceff3"))

	for iy in range(rows_n):
		for ix in range(cols_n + 1):
			var cx := -hw + (float(ix) + (0.5 if iy % 2 == 1 else 0.0)) * cw
			var cy := (float(iy) + 0.5) * ch
			var hx := cw * 0.46
			var hy := ch * 0.46

			if cx - hx < -hw or cx + hx > hw:
				continue

			var col := palette[(ix * 7 + iy * 13) % 3]
			var z := zo + 0.04
			_flat(tools, xf, [Vector3(cx - hx, cy, z), Vector3(cx, cy - hy, z), Vector3(cx + hx, cy, z), Vector3(cx, cy + hy, z)], col, Vector3(0, 0, 1))

	if create_roofs:
		var zf := uz - 1.0
		var yf := uy + 4.2
		var yb := H + 3.6
		_slab(tools, xf, -hw, hw, zf, yf, zb + 1.6, yb, 0.42, Color("cfd4db"), Color("ffffff"))
		_box(tools, xf, -hw, hw, yf - 0.14, yf + 0.14, zf - 0.06, zf + 0.14, GLOW_RED, GLOW_RED)

		var nm := maxi(int(w / 6.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.4 + (w - 0.8) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.2, x + 0.2, 0.0, yb - 0.3, zo + 0.3, zo + 0.7, Color("dfe3e8"), Color("dfe3e8"))


# ---------------------------------------------------------
# 6) BIRD'S NEST: شبكة حديد متقاطعة على الواجهة + طوق سقف
# ---------------------------------------------------------
func _d_birdsnest(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var steel := Color("6b7078")
	var dark := Color("2d3036")
	var Hf := H + 3.6

	var n := maxi(int(w / 2.4), 3)
	var step := w / float(n)

	for i in range(n + 1):
		var x0 := -hw + float(i) * step
		var x1 := minf(x0 + step * 1.6, hw)
		var x2 := maxf(x0 - step * 1.6, -hw)

		if x1 - x0 > 0.3:
			_rod(tools, xf, Vector3(x0, 0.0, zo + 0.12), Vector3(x1, Hf, zo + 0.12), 0.16, steel)
			_rod(tools, xf, Vector3(x0, Hf, zo + 0.38), Vector3(x1, 0.0, zo + 0.38), 0.14, dark)

		if x0 - x2 > 0.3:
			_rod(tools, xf, Vector3(x0, 0.0, zo + 0.25), Vector3(x2, Hf, zo + 0.25), 0.15, dark)

		_rod(tools, xf, Vector3(x0, 0.0, zo + 0.05), Vector3(x0, Hf, zo + 0.05), 0.12, steel)

	_box(tools, xf, -hw, hw, Hf, Hf + 0.7, zb, zo + 0.6, dark, steel)

	if create_roofs:
		var zf := uz - 0.6
		var yf := uy + 4.6
		var yb := H + 4.3
		_slab(tools, xf, -hw, hw, zf, yf, zb + 1.8, yb, 0.4, dark, steel.lightened(0.2))

		for i in range(n):
			var x0 := -hw + float(i) * step
			_rod(tools, xf, Vector3(x0, yf - 1.2, zf), Vector3(x0 + step * 0.5, yf, zf), 0.1, steel)
			_rod(tools, xf, Vector3(x0 + step * 0.5, yf, zf), Vector3(x0 + step, yf - 1.2, zf), 0.1, steel)

		_rod(tools, xf, Vector3(-hw, yf - 1.2, zf), Vector3(hw, yf - 1.2, zf), 0.1, steel)
		_box(tools, xf, -hw, hw, yf - 1.3, yf - 1.2, zf + 0.05, zf + 0.35, GLOW_WARM, GLOW_WARM)


# ---------------------------------------------------------
# 7) COLOSSEUM: واجهة 3 طوابق أقواس حجرية + مظلات قماش مقلّمة
# ---------------------------------------------------------
func _d_colosseum(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var stone_d := Color("b79f78")
	var dark := Color("2a2118")
	var Ht := H + 2.0
	var lh := Ht / 3.0
	var na := maxi(int(w / 3.2), 3)
	var aw := w / float(na)

	for lvl in range(3):
		var y0 := float(lvl) * lh

		for k in range(na + 1):
			var x := -hw + float(k) * aw
			_box(tools, xf, maxf(x - 0.42, -hw), minf(x + 0.42, hw), y0, y0 + lh, zo, zo + 0.5, stone_d, stone_d.lightened(0.1))

		for k in range(na):
			var xc := -hw + (float(k) + 0.5) * aw
			var r := minf(aw * 0.32, lh * 0.38)
			var cy := y0 + lh * 0.55
			var z := zo + 0.04
			var pts: Array = [Vector3(xc - r, y0 + 0.35, z), Vector3(xc - r, cy, z)]

			for a in range(1, 6):
				var ang := PI * float(a) / 6.0
				pts.append(Vector3(xc - r * cos(ang), cy + r * sin(ang), z))

			pts.append(Vector3(xc + r, cy, z))
			pts.append(Vector3(xc + r, y0 + 0.35, z))
			_flat(tools, xf, pts, dark, Vector3(0, 0, 1))

		_box(tools, xf, -hw, hw, y0 + lh - 0.22, y0 + lh, zo, zo + 0.75, stone_d, stone_d.lightened(0.15))

	if create_roofs:
		var n := maxi(int(w / 2.0), 4)
		var sw := w / float(n)
		var cream := Color("f1e7d0")
		var red := Color("b3261e")

		for i in range(n):
			var x0 := -hw + float(i) * sw
			var col := cream if i % 2 == 0 else red
			_slab(tools, xf, x0 + 0.02, x0 + sw - 0.02, uz - 1.0, uy + 3.9, zb + 1.2, H + 3.1, 0.12, col.darkened(0.2), col)

		var nm := maxi(int(w / 5.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.3 + (w - 0.6) * float(i) / float(nm - 1)
			_rod(tools, xf, Vector3(x, 0.0, zo + 0.9), Vector3(x, H + 3.0, zo + 0.9), 0.14, stone_d)
			_rod(tools, xf, Vector3(x, H + 3.0, zo + 0.9), Vector3(x, uy + 3.8, uz - 0.9), 0.07, metal_color)


# ---------------------------------------------------------
# 8) NEON: واجهة زجاجية داكنة بأضلاع نيون وأضواء ملاعب
# ---------------------------------------------------------
func _d_neon(tools: Dictionary, st: Dictionary) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var L: Dictionary = st["layout"]
	var zb: float = L["depth"]
	var zo := zb + 0.5
	var H: float = L["top_y"]
	var uz: float = L["upper_z0"]
	var uy: float = L["upper_y0"]
	var navy := Color("0b1020")
	var Hf := H + 3.2

	_box(tools, xf, -hw, hw, H + 1.6, Hf, zb, zo, navy, navy.lightened(0.08))

	var nf := maxi(int(w / 1.5), 4)
	var step := w / float(nf)

	for i in range(nf + 1):
		var x := -hw + float(i) * step
		var col := GLOW_CYAN if i % 2 == 0 else GLOW_MAGENTA
		_box(tools, xf, maxf(x - 0.07, -hw), minf(x + 0.07, hw), 0.0, Hf, zo, zo + 0.14, col, col)

	for fr in [0.34, 0.68]:
		var y := Hf * float(fr)
		_box(tools, xf, -hw, hw, y, y + 0.14, zo, zo + 0.2, GLOW_CYAN, GLOW_CYAN)

	if create_roofs:
		var zf := uz - 1.4
		var yf := uy + 4.6
		var yb := H + 4.2
		_slab(tools, xf, -hw, hw, zf, yf, zb + 2.0, yb, 0.45, Color("070b17"), Color("1b2646"))
		_box(tools, xf, -hw, hw, yf - 0.12, yf + 0.12, zf - 0.1, zf + 0.12, GLOW_CYAN, GLOW_CYAN)
		_box(tools, xf, -hw, hw, yb - 0.55, yb - 0.43, zb + 0.9, zb + 1.1, GLOW_MAGENTA, GLOW_MAGENTA)

		var nl := maxi(int(w / 4.0), 2)

		for i in range(nl):
			var x := -hw + (float(i) + 0.5) * w / float(nl)
			_box(tools, xf, x - 0.5, x + 0.5, yf - 0.4, yf - 0.16, zf + 0.2, zf + 0.7, GLOW_WHITE, GLOW_WHITE)

		var nm := maxi(int(w / 6.0) + 1, 2)

		for i in range(nm):
			var x := -hw + 0.4 + (w - 0.8) * float(i) / float(nm - 1)
			_box(tools, xf, x - 0.18, x + 0.18, 0.0, yb - 0.3, zo + 0.35, zo + 0.75, Color("1f2a4d"), Color("1f2a4d"))


# ---------------------------------------------------------
# الجمهور: على كل طبقات الاستاد
# ---------------------------------------------------------
func _add_crowd(st: Dictionary, rng: RandomNumberGenerator, t_xf: Array[Transform3D], t_col: Array[Color], h_xf: Array[Transform3D], h_col: Array[Color]) -> void:
	var xf: Transform3D = st["xf"]
	var w: float = st["w"]
	var hw := w * 0.5
	var fill: float = st["fill"]
	var L: Dictionary = st["layout"]
	var aisle := aisle_width if w >= 9.0 else 0.0
	var skins: Array[Color] = [Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("8d5524"), Color("ffdbac")]
	_set_fan(st["fan"])

	for tr in (L["tiers"] as Array):
		var t := tr as Dictionary
		var rows_n: int = t["rows"]
		var rh: float = t["rh"]
		var z0: float = t["z0"]
		var y0: float = t["y0"]

		for r in range(rows_n):
			var y := y0 + float(r + 1) * rh
			var z := z0 + float(r) * row_depth + row_depth * 0.42
			var x := -hw + 0.55

			while x <= hw - 0.5:
				if aisle > 0.0 and absf(x) < aisle * 0.5 + 0.25:
					x += crowd_spacing
					continue

				if rng.randf() < fill:
					var yaw := rng.randf_range(-0.25, 0.25)
					var sc := rng.randf_range(0.9, 1.12)
					var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
					var local := _fan_map(Vector3(x + rng.randf_range(-0.06, 0.06), y, z))
					var person := xf * Transform3D(basis, local)
					t_xf.append(person)
					t_col.append(crowd_colors[rng.randi() % crowd_colors.size()] if crowd_colors.size() > 0 else Color.WHITE)
					h_xf.append(person)
					h_col.append(skins[rng.randi() % skins.size()])

				x += crowd_spacing

	_clear_fan()


func _person_mesh(head: bool) -> ArrayMesh:
	var tools := {}

	if head:
		var c := Color.WHITE
		var rings := 2
		var segs := 5
		var r := 0.11
		var cy := 0.6

		for ri in range(rings):
			var a0 := PI * float(ri) / float(rings)
			var a1 := PI * float(ri + 1) / float(rings)

			for si in range(segs):
				var b0 := TAU * float(si) / float(segs)
				var b1 := TAU * float(si + 1) / float(segs)
				var p00 := Vector3(sin(a0) * cos(b0), cos(a0), sin(a0) * sin(b0)) * r + Vector3(0, cy, 0)
				var p01 := Vector3(sin(a0) * cos(b1), cos(a0), sin(a0) * sin(b1)) * r + Vector3(0, cy, 0)
				var p10 := Vector3(sin(a1) * cos(b0), cos(a1), sin(a1) * sin(b0)) * r + Vector3(0, cy, 0)
				var p11 := Vector3(sin(a1) * cos(b1), cos(a1), sin(a1) * sin(b1)) * r + Vector3(0, cy, 0)
				var n := ((p00 + p01 + p10 + p11) * 0.25 - Vector3(0, cy, 0)).normalized()
				_tri(tools, c, p00, p01, p11, n)
				_tri(tools, c, p00, p11, p10, n)
	else:
		_box(tools, Transform3D.IDENTITY, -0.17, 0.17, 0.0, 0.48, -0.1, 0.1, Color.WHITE, Color.WHITE, true)

	return _commit(tools)


# ---------------------------------------------------------
# أدوات الرسم: SurfaceTool لكل لون (ماتيريال واحد لكل لون يشتغل مع أي تحويل Toon)
# لون بـ alpha أقل من 1 = ماتيريال مضيء (Emission)
# ---------------------------------------------------------
func _tool(tools: Dictionary, col: Color) -> SurfaceTool:
	var key := col.to_html(true)

	if not tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_mat(col))
		tools[key] = {"st": st}

	return (tools[key] as Dictionary)["st"]


func _mat(col: Color) -> StandardMaterial3D:
	var key := col.to_html(true)

	if _mats.has(key):
		return _mats[key]

	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 1.0)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK

	if col.a < 0.999:
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		m.emission_energy_multiplier = 1.4

	_mats[key] = m

	return m


func _commit(tools: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()

	for key in tools.keys():
		((tools[key] as Dictionary)["st"] as SurfaceTool).commit(mesh)

	return mesh


func _tri(tools: Dictionary, col: Color, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var st := _tool(tools, col)

	# جودو بيعتبر الوجه الأمامي = ترتيب الرؤوس مع عقارب الساعة (يعني الـ cross عكس الـ normal الخارجي)
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t

	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func _quad(tools: Dictionary, col: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3, centroid: Vector3) -> void:
	var n := (b - a).cross(c - a)

	if n.length_squared() < 0.0000001:
		n = (c - a).cross(d - a)

	if n.length_squared() < 0.0000001:
		return

	n = n.normalized()
	var fc := (a + b + c + d) * 0.25

	if n.dot(fc - centroid) < 0.0:
		n = -n

	_tri(tools, col, a, b, c, n)
	_tri(tools, col, a, c, d, n)


func _box(tools: Dictionary, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, side: Color, top: Color, bottom: bool = false) -> void:
	var c: Array = [
		Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
	]
	_poly_box(tools, xf, c, side, top, bottom)


# لوح مائل (سقف): الأمام عند zf بارتفاع yf، الخلف عند zb بارتفاع yb، السمك th
func _slab(tools: Dictionary, xf: Transform3D, x0: float, x1: float, zf: float, yf: float, zb: float, yb: float, th: float, under: Color, topc: Color) -> void:
	var c: Array = [
		Vector3(x0, yf - th, zf), Vector3(x1, yf - th, zf), Vector3(x1, yf, zf), Vector3(x0, yf, zf),
		Vector3(x0, yb - th, zb), Vector3(x1, yb - th, zb), Vector3(x1, yb, zb), Vector3(x0, yb, zb),
	]
	_poly_box(tools, xf, c, under, topc, true)


# عمود/سيخ بين نقطتين (للجمالونات والشبكات)
func _rod(tools: Dictionary, xf: Transform3D, a: Vector3, b: Vector3, th: float, col: Color) -> void:
	var d := b - a

	if d.length() < 0.01:
		return

	d = d.normalized()
	var u := d.cross(Vector3.UP)

	if u.length() < 0.2:
		u = d.cross(Vector3.RIGHT)

	u = u.normalized() * th
	var v := d.cross(u).normalized() * th
	var c: Array = [a - u - v, a + u - v, a + u + v, a - u + v, b - u - v, b + u - v, b + u + v, b - u + v]
	_poly_box(tools, xf, c, col, col, true)


# مضلع مسطح (واجهات: معينات، فتحات الأقواس). nloc = اتجاه الوجه في الإحداثيات المحلية
func _flat(tools: Dictionary, xf: Transform3D, pts: Array, col: Color, nloc: Vector3) -> void:
	var w: Array[Vector3] = []

	for p in pts:
		w.append(xf * _fan_map(p as Vector3))

	var n := (xf.basis * nloc).normalized()

	for i in range(1, w.size() - 1):
		_tri(tools, col, w[0], w[i], w[i + 1], n)


# مجسم من 8 زوايا (0-3 الوجه الأمامي z0، 4-7 الوجه الخلفي z1)
func _poly_box(tools: Dictionary, xf: Transform3D, c: Array, side: Color, top: Color, bottom: bool = false) -> void:
	var w: Array[Vector3] = []
	var centroid := Vector3.ZERO

	for p in c:
		var q := xf * _fan_map(p as Vector3)
		w.append(q)
		centroid += q

	centroid /= 8.0

	_quad(tools, top, w[3], w[2], w[6], w[7], centroid)
	_quad(tools, side, w[0], w[1], w[2], w[3], centroid)
	_quad(tools, side, w[4], w[5], w[6], w[7], centroid)
	_quad(tools, side, w[0], w[3], w[7], w[4], centroid)
	_quad(tools, side, w[1], w[5], w[6], w[2], centroid)

	if bottom:
		_quad(tools, side, w[0], w[1], w[5], w[4], centroid)


# =========================================================
# FIND / CLEAR / REPORT
# =========================================================
func _find_edges_node() -> Node:
	var roots: Array[Node] = []

	if track_generator != null and is_instance_valid(track_generator):
		roots.append(track_generator)

	var scene_root := _scene_root()

	if scene_root == null:
		scene_root = get_tree().current_scene

	if scene_root != null:
		roots.append(scene_root)

	for r in roots:
		var found := r.find_children("TrackOuterEdges", "Node3D", true, false)

		if not found.is_empty():
			return found[0]

	return null


func _find_generated() -> Node:
	for c in get_children():
		if c.has_meta(META_GENERATED) or str(c.name).begins_with(GENERATED_NAME):
			return c

	return null


func _clear_generated() -> void:
	var removed := 0

	for c in get_children():
		if c.has_meta(META_GENERATED) or str(c.name).begins_with(GENERATED_NAME):
			remove_child(c)
			c.free()
			removed += 1

	_mats.clear()

	if show_report and removed > 0:
		print("GRANDSTANDS: cleared ", removed, " generated group(s).")


func _set_owner(node: Node, scene_root: Node) -> void:
	if scene_root == null:
		return

	node.owner = scene_root

	for child in node.get_children():
		_set_owner(child, scene_root)


func _scene_root() -> Node:
	if Engine.is_editor_hint() and is_inside_tree():
		return get_tree().edited_scene_root

	return null


func _print_report(stands: Array, stats: Dictionary) -> void:
	var counts := {}
	var length := 0.0

	for s in stands:
		var sd := s as Dictionary
		length += float(sd["w"])
		var nm: String = DESIGN_NAMES[int(sd["design"])]
		counts[nm] = int(counts.get(nm, 0)) + 1

	print("")
	print("================================")
	print("TRACK GRANDSTANDS")
	print("================================")
	print("Stands placed:        ", stands.size())

	for k in counts.keys():
		print("   ", k, ": ", counts[k])

	print("Total stand length:   ", snappedf(length, 1.0), " m")
	print("Wall parts used:      ", stats["parts"])
	print("Skipped - inside the track (infield): ", stats["skip_infield"])
	print("Walls joined into chains: ", stats["joined"])
	print("Skipped - too close to a road/wall: ", stats["skip_clear"])
	print("Skipped - overlap:    ", stats["skip_overlap"])
	print("Intentional gaps:     ", stats["skip_gap"])
	print("Draw groups:          ", int(ceil(float(stands.size()) / float(chunk_size))))
	print("================================")
