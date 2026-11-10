@tool
extends Node3D

# =========================================================
# TRACK MAPS  (Godot 4.x)
# ---------------------------------------------------------
# اختار رقم الماب (1 - 5) واضغط Generate Now. الأداة بتعمل كل حاجة في خطوة واحدة:
#   1) بتبني الطريق (قطع طريق بالأسفلت) بشكل الماب المختار بالظبط
#   2) بتشغّل SMART TRACK GENERATOR: كوليدر الطريق + الجدران + خط منتصف البوتات
#   3) بتحط حواف الطريق الحمرا/البيضا + الخط المتقطع + خط البداية بالمربعات
#   4) بتشغّل TrackGrandstands: مدرجات حوالين المضمار كله
#   5) بتحط نقاط بداية السباق (StartPoint + StartGrid_1..8) في اتجاه حركة البوتات
#
# الخرائط:
#   1 - Rookie Circuit      : حلبة بيضاوية بسيطة
#   2 - Downtown Rush       : شوارع مدينة بلفّات وتعرّجات
#   3 - Industrial Zone     : مسار زاوي بلفّات حادة وقطرية
#   4 - Grand Prix          : خط مستقيم طويل + منحنيات وتعرجات وسطية
#   5 - World Championship  : أطول مسار: مستقيم طويل وتعرجات متتالية
# =========================================================

const GENERATED_NAME := "_MAP_GENERATED"
const META_GENERATED := "_track_maps_generated"
const META_OLD_ROOT := "_track_maps_old_road_root"

const MAP_NAMES := ["Rookie Circuit", "Downtown Rush", "Industrial Zone", "Grand Prix", "World Championship"]


# =========================================================
# 01 - MAP
# =========================================================
@export_group("01 - MAP")

@export_enum("1 - Rookie Circuit", "2 - Downtown Rush", "3 - Industrial Zone", "4 - Grand Prix", "5 - World Championship") var map_choice: int = 0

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


# =========================================================
# 02 - CONNECTIONS
# =========================================================
@export_group("02 - CONNECTIONS")

# عقدة SMART TRACK GENERATOR (rybvgh.gd). لو فاضية بيدوّر عليها لوحده
@export var track_generator: Node3D

# عقدة TrackGrandstands (track_grandstands.gd). لو فاضية بيدوّر عليها لوحده
@export var grandstands: Node3D

@export var run_track_generator: bool = true
@export var run_grandstands: bool = true


# =========================================================
# 03 - ROAD
# =========================================================
@export_group("03 - ROAD")

@export_range(6.0, 40.0, 0.5) var road_width: float = 14.0

# تكبير/تصغير الماب كله (الأطوال ونصف أقطار اللفات، عرض الطريق ثابت). 1 = الحجم الأساسي
@export_range(0.3, 3.0, 0.05) var track_scale: float = 1.0

@export var road_y: float = 0.0

# أقصى طول لقطعة الطريق الواحدة (متر)، وأقصى زاوية لقطعة المنحنى (درجة)
@export_range(10.0, 100.0, 1.0) var piece_length: float = 30.0
@export_range(8.0, 45.0, 0.5) var max_piece_angle: float = 22.5

# تقسيم المنحنى داخل القطعة (درجة بين كل مقطعين)
@export_range(1.0, 10.0, 0.5) var arc_step_deg: float = 4.0

@export var road_color: Color = Color("2b2d33")


# =========================================================
# 04 - MARKINGS
# =========================================================
@export_group("04 - MARKINGS")

@export var create_kerbs: bool = true
@export_range(0.4, 3.0, 0.1) var kerb_width: float = 1.2
@export_range(0.5, 4.0, 0.1) var kerb_length: float = 1.6
@export var kerb_red: Color = Color("d92b2b")
@export var kerb_white: Color = Color("f5f5f5")

@export var create_center_line: bool = true
@export var create_start_line: bool = true

# عدد نقاط الشبكة (StartGrid_1..N) قبل خط البداية
@export_range(0, 24, 1) var start_grid_cars: int = 8
@export_range(3.0, 20.0, 0.5) var start_grid_spacing: float = 8.0

# ارتفاع نقاط البداية فوق الطريق (عشان العربية ما تدخلش في الأسفلت)
@export var start_marker_height: float = 0.8


# =========================================================
# 05 - GROUND
# =========================================================
@export_group("05 - GROUND")

# أرضية خضرا بكوليدر تحت الماب (لو مشهدك عنده أرض خلّيها مقفولة)
@export var create_ground: bool = false
@export var ground_color: Color = Color("5da64a")
@export_range(20.0, 1000.0, 10.0) var ground_margin: float = 220.0
@export_range(0.05, 3.0, 0.05) var ground_drop: float = 0.3


var _road_mat: StandardMaterial3D
var _prims: Array = []
var _start_pos := Vector2.ZERO
var _start_dir := Vector2.RIGHT


# =========================================================
# MAP DATA: رؤوس مضلع مقفول + نصف قطر كل لفة (متر). بيتحوّل لخط مستقيمات وأقواس
# =========================================================
func _map_data(i: int) -> Dictionary:
	match i:
		0:
			return {
				"V": [Vector2(-170, -70), Vector2(170, -70), Vector2(170, 70), Vector2(-170, 70)],
				"R": [68.0, 68.0, 68.0, 68.0],
				"start": 2,
			}
		1:
			return {
				"V": [
					Vector2(-320, 170), Vector2(300, 170), Vector2(350, -20), Vector2(300, -200), Vector2(130, -210),
					Vector2(70, -110), Vector2(150, -20), Vector2(40, 50), Vector2(-60, -30), Vector2(-60, -130),
					Vector2(-170, -210), Vector2(-320, -150), Vector2(-260, -50), Vector2(-340, 50),
				],
				"R": [50.0, 55.0, 55.0, 50.0, 40.0, 32.0, 32.0, 28.0, 30.0, 32.0, 45.0, 50.0, 32.0, 45.0],
				"start": 0,
			}
		2:
			return {
				"V": [
					Vector2(-300, 150), Vector2(250, 150), Vector2(330, 60), Vector2(330, -60), Vector2(220, -150),
					Vector2(100, -150), Vector2(40, -80), Vector2(-60, -80), Vector2(-130, -150), Vector2(-240, -150),
					Vector2(-330, -60), Vector2(-270, 20), Vector2(-180, -10), Vector2(-120, 60), Vector2(-300, 60),
				],
				"R": [40.0, 50.0, 45.0, 45.0, 40.0, 30.0, 30.0, 30.0, 30.0, 40.0, 45.0, 30.0, 30.0, 30.0, 30.0],
				"start": 0,
			}
		3:
			return {
				"V": [
					Vector2(-390, 150), Vector2(330, 150), Vector2(430, 30), Vector2(350, -130), Vector2(170, -175),
					Vector2(70, -70), Vector2(-60, -120), Vector2(-150, -35), Vector2(-250, -160), Vector2(-400, -140),
					Vector2(-450, 0),
				],
				"R": [55.0, 60.0, 60.0, 55.0, 45.0, 35.0, 32.0, 30.0, 40.0, 50.0, 60.0],
				"start": 0,
			}

	return {
		"V": [
			Vector2(-430, 140), Vector2(400, 140), Vector2(485, 0), Vector2(405, -120), Vector2(250, -75),
			Vector2(120, -160), Vector2(-20, -75), Vector2(-160, -160), Vector2(-300, -75), Vector2(-430, -150),
			Vector2(-510, -20),
		],
		"R": [55.0, 60.0, 60.0, 55.0, 60.0, 55.0, 60.0, 55.0, 60.0, 55.0, 60.0],
		"start": 0,
	}


# =========================================================
# MAIN
# =========================================================
func _generate() -> void:
	_clear_generated()

	var data := _map_data(map_choice)
	var V: Array = data["V"]
	var R: Array = data["R"]
	var start_edge: int = data["start"]

	_prims = _build_prims(V, R, track_scale, start_edge)

	if _prims.is_empty():
		push_error("TRACK MAPS: فشل بناء المسار.")
		return

	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_color = road_color
	_road_mat.roughness = 1.0
	_road_mat.resource_name = "road"

	var root := Node3D.new()
	root.name = GENERATED_NAME
	root.set_meta(META_GENERATED, true)
	root.top_level = true
	add_child(root)
	root.global_transform = Transform3D.IDENTITY

	var pieces_node := Node3D.new()
	pieces_node.name = "RoadPieces"
	root.add_child(pieces_node)

	var piece_count := _build_pieces(pieces_node)

	var marks := Node3D.new()
	marks.name = "Markings"
	root.add_child(marks)
	_build_markings(marks)

	var starts := Node3D.new()
	starts.name = "StartPoints"
	root.add_child(starts)

	if create_ground:
		_build_ground(root, V)

	_set_owner(root, _scene_root())

	print("")
	print("================================")
	print("TRACK MAPS")
	print("================================")
	print("Map: ", MAP_NAMES[map_choice])
	print("Road pieces: ", piece_count, "   Track length: ", snappedf(_total_length(), 1.0), " m")

	var gen := _get_generator()

	if run_track_generator:
		if gen == null:
			push_error("TRACK MAPS: ما لقيت عقدة SMART TRACK GENERATOR. حطها في خانة Track Generator.")
		else:
			if not gen.has_meta(META_OLD_ROOT):
				gen.set_meta(META_OLD_ROOT, gen.get("road_root"))

			gen.set("road_root", pieces_node)
			gen.call("_generate_track")

	_place_start_points(starts)

	if run_grandstands:
		var gs := _get_grandstands()

		if gs == null:
			push_warning("TRACK MAPS: ما لقيت TrackGrandstands. حطها في خانة Grandstands أو عطّل run_grandstands.")
		else:
			gs.call("_generate")

	print("TRACK MAPS: done.")
	print("================================")


func _total_length() -> float:
	var total := 0.0

	for p in _prims:
		total += float((p as Dictionary)["len"])

	return total


# =========================================================
# PRIMITIVES: مستقيمات وأقواس من رؤوس المضلع
# =========================================================
func _build_prims(V: Array, R: Array, sc: float, start_edge: int) -> Array:
	var n := V.size()
	var corners: Array = []

	for i in range(n):
		var p: Vector2 = (V[(i - 1 + n) % n] as Vector2) * sc
		var c: Vector2 = (V[i] as Vector2) * sc
		var q: Vector2 = (V[(i + 1) % n] as Vector2) * sc
		var d1 := (c - p).normalized()
		var d2 := (q - c).normalized()
		var phi := acos(clampf(d1.dot(d2), -1.0, 1.0))
		var r := float(R[i]) * sc
		var t := r * tan(phi * 0.5) if phi > 0.0001 else 0.0
		var a := c - d1 * t
		var b := c + d2 * t
		var cr := d1.x * d2.y - d1.y * d2.x
		var sg := 1.0 if cr > 0.0 else -1.0
		var nrm := Vector2(-d1.y, d1.x) * sg
		corners.append({"a": a, "b": b, "c": a + nrm * r, "r": r, "phi": phi, "sg": sg, "t": t})

	# تحذير لو ضلع أقصر من مجموع مماسّي اللفتين عليه
	for i in range(n):
		var e := ((V[(i + 1) % n] as Vector2) * sc).distance_to((V[i] as Vector2) * sc)
		var need := float((corners[i] as Dictionary)["t"]) + float((corners[(i + 1) % n] as Dictionary)["t"])

		if need > e + 0.01:
			push_warning("TRACK MAPS: الضلع %d أقصر من المطلوب للفات (محتاج %.1f م وفيه %.1f م). قلّل track_scale أو زوّد الحجم." % [i, need, e])

	var prims: Array = []

	for i in range(n):
		var prev := (i - 1 + n) % n
		var cp := corners[prev] as Dictionary
		var cn := corners[i] as Dictionary
		var s0: Vector2 = cp["b"]
		var s1: Vector2 = cn["a"]

		if s0.distance_to(s1) > 0.05:
			prims.append({"t": "S", "p0": s0, "p1": s1, "len": s0.distance_to(s1), "edge": prev})

		if float(cn["phi"]) > 0.0001:
			var c: Vector2 = cn["c"]
			var a: Vector2 = cn["a"]
			var a0 := atan2(a.y - c.y, a.x - c.x)
			var ang := float(cn["phi"]) * float(cn["sg"])
			prims.append({"t": "A", "c": c, "r": float(cn["r"]), "a0": a0, "ang": ang, "len": absf(ang) * float(cn["r"]), "edge": -1})

	# نقطة البداية: منتصف أطول مستقيم في ضلع البداية
	var best_len := -1.0

	for p in prims:
		var d := p as Dictionary

		if d["t"] == "S" and int(d["edge"]) == start_edge and float(d["len"]) > best_len:
			best_len = float(d["len"])
			_start_pos = ((d["p0"] as Vector2) + (d["p1"] as Vector2)) * 0.5
			_start_dir = ((d["p1"] as Vector2) - (d["p0"] as Vector2)).normalized()

	return prims


func _prim_point(p: Dictionary, t: float) -> Vector2:
	if p["t"] == "S":
		return (p["p0"] as Vector2).lerp(p["p1"] as Vector2, t)

	var a := float(p["a0"]) + float(p["ang"]) * t
	return (p["c"] as Vector2) + Vector2(cos(a), sin(a)) * float(p["r"])


# اتجاه الحركة (مماس) ومتّجه الجنب عند نقطة
func _prim_frame(p: Dictionary, t: float) -> Dictionary:
	if p["t"] == "S":
		var d := ((p["p1"] as Vector2) - (p["p0"] as Vector2)).normalized()
		return {"dir": d, "side": Vector2(-d.y, d.x)}

	var a := float(p["a0"]) + float(p["ang"]) * t
	var rad := Vector2(cos(a), sin(a))
	var sg := 1.0 if float(p["ang"]) > 0.0 else -1.0
	return {"dir": Vector2(-rad.y, rad.x) * sg, "side": rad}


# =========================================================
# ROAD PIECES
# =========================================================
func _build_pieces(parent: Node3D) -> int:
	var count := 0
	var hw := road_width * 0.5
	var dist := 0.0

	for pi in range(_prims.size()):
		var p := _prims[pi] as Dictionary
		var L: float = p["len"]
		var k := 1

		if p["t"] == "S":
			k = maxi(int(ceil(L / piece_length)), 1)
		else:
			k = maxi(int(ceil(absf(float(p["ang"])) / deg_to_rad(max_piece_angle))), int(ceil(L / piece_length)))
			k = maxi(k, 1)

		for j in range(k):
			var t0 := float(j) / float(k)
			var t1 := float(j + 1) / float(k)
			var secs: Array = []

			if p["t"] == "S":
				for tt in [t0, t1]:
					var pos := _prim_point(p, tt)
					var fr := _prim_frame(p, tt)
					var sd: Vector2 = fr["side"]
					secs.append([pos + sd * hw, pos - sd * hw])
			else:
				var span := absf(float(p["ang"])) * (t1 - t0)
				var m := maxi(int(ceil(span / deg_to_rad(arc_step_deg))), 1)

				for s in range(m + 1):
					var tt := lerpf(t0, t1, float(s) / float(m))
					var pos := _prim_point(p, tt)
					var fr := _prim_frame(p, tt)
					var sd: Vector2 = fr["side"]
					secs.append([pos + sd * hw, pos - sd * hw])

			var mesh := _strip_mesh(secs, road_y, dist / road_width)
			dist += L / float(k)

			var mi := MeshInstance3D.new()
			mi.name = "RoadPiece_%03d" % count
			mi.mesh = mesh
			parent.add_child(mi)
			count += 1

	return count


func _strip_mesh(secs: Array, y: float, v0: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var v := v0

	for k in range(secs.size()):
		var l: Vector2 = secs[k][0]
		var r: Vector2 = secs[k][1]

		if k > 0:
			var pl: Vector2 = secs[k - 1][0]
			var pr: Vector2 = secs[k - 1][1]
			v += ((l + r) * 0.5).distance_to((pl + pr) * 0.5) / road_width

		verts.append(Vector3(l.x, y, l.y))
		verts.append(Vector3(r.x, y, r.y))
		norms.append(Vector3.UP)
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.0, v))
		uvs.append(Vector2(1.0, v))

	for k in range(secs.size() - 1):
		var i0 := k * 2
		_add_tri(idx, verts, i0, i0 + 1, i0 + 2)
		_add_tri(idx, verts, i0 + 1, i0 + 3, i0 + 2)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(0, "road")
	mesh.surface_set_material(0, _road_mat)
	return mesh


# جودو: الوجه الأمامي = ترتيب مع عقارب الساعة (الـ cross بيبص لتحت لو الوجه بيبص لفوق)
func _add_tri(idx: PackedInt32Array, verts: PackedVector3Array, a: int, b: int, c: int) -> void:
	var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])

	if n.y > 0.0:
		var t := b
		b = c
		c = t

	idx.append(a)
	idx.append(b)
	idx.append(c)


# =========================================================
# MARKINGS: حواف حمرا/بيضا، خط منتصف متقطع، خط بداية مربعات (طبقة فوق الأسفلت، خارج road_root)
# =========================================================
func _surf_new() -> Dictionary:
	return {"v": PackedVector3Array(), "i": PackedInt32Array()}


func _surf_quad(s: Dictionary, a: Vector2, b: Vector2, c: Vector2, d: Vector2, y: float) -> void:
	var verts: PackedVector3Array = s["v"]
	var idx: PackedInt32Array = s["i"]
	var base := verts.size()
	verts.append(Vector3(a.x, y, a.y))
	verts.append(Vector3(b.x, y, b.y))
	verts.append(Vector3(c.x, y, c.y))
	verts.append(Vector3(d.x, y, d.y))
	_add_tri(idx, verts, base, base + 1, base + 2)
	_add_tri(idx, verts, base, base + 2, base + 3)
	s["v"] = verts
	s["i"] = idx


func _build_markings(parent: Node3D) -> void:
	var red := _surf_new()
	var white := _surf_new()
	var black := _surf_new()
	var hw := road_width * 0.5
	var y := road_y + 0.04
	var counter := 0
	var dash_counter := 0

	for pi in range(_prims.size()):
		var p := _prims[pi] as Dictionary
		var L: float = p["len"]

		if create_kerbs:
			var kn := maxi(int(ceil(L / kerb_length)), 1)

			for j in range(kn):
				var t0 := float(j) / float(kn)
				var t1 := float(j + 1) / float(kn)
				var q0 := _prim_point(p, t0)
				var q1 := _prim_point(p, t1)
				var s0: Vector2 = _prim_frame(p, t0)["side"]
				var s1: Vector2 = _prim_frame(p, t1)["side"]
				var target := red if counter % 2 == 0 else white
				counter += 1

				for sg in [1.0, -1.0]:
					var f: float = float(sg)
					_surf_quad(
						target,
						q0 + s0 * (f * hw), q1 + s1 * (f * hw),
						q1 + s1 * (f * (hw - kerb_width)), q0 + s0 * (f * (hw - kerb_width)),
						y
					)

		if create_center_line:
			var dn := maxi(int(ceil(L / 1.5)), 1)

			for j in range(dn):
				dash_counter += 1

				if dash_counter % 6 >= 2:
					continue

				var t0 := float(j) / float(dn)
				var t1 := float(j + 1) / float(dn)
				var q0 := _prim_point(p, t0)
				var q1 := _prim_point(p, t1)
				var s0: Vector2 = _prim_frame(p, t0)["side"]
				var s1: Vector2 = _prim_frame(p, t1)["side"]
				_surf_quad(white, q0 + s0 * 0.15, q1 + s1 * 0.15, q1 - s1 * 0.15, q0 - s0 * 0.15, y - 0.005)

	if create_start_line:
		var usable := road_width - 2.0 * (kerb_width if create_kerbs else 0.0)
		var cols := maxi(int(round(usable / 1.0)), 2)
		var cw := usable / float(cols)
		var side := Vector2(-_start_dir.y, _start_dir.x)

		for r in range(2):
			for c in range(cols):
				var x0 := -usable * 0.5 + float(c) * cw
				var x1 := x0 + cw
				var a0 := _start_pos + _start_dir * (float(r) - 1.0)
				var a1 := _start_pos + _start_dir * float(r)
				var target := white if (r + c) % 2 == 0 else black
				_surf_quad(target, a0 + side * x0, a1 + side * x0, a1 + side * x1, a0 + side * x1, y + 0.005)

	var mesh := ArrayMesh.new()
	_add_overlay_surface(mesh, red, kerb_red)
	_add_overlay_surface(mesh, white, kerb_white)
	_add_overlay_surface(mesh, black, Color("15161a"))

	var mi := MeshInstance3D.new()
	mi.name = "RoadMarkings"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_overlay_surface(mesh: ArrayMesh, s: Dictionary, col: Color) -> void:
	var verts: PackedVector3Array = s["v"]

	if verts.size() < 3:
		return

	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = s["i"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	m.resource_name = "marking"
	mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "marking")


# =========================================================
# GROUND
# =========================================================
func _build_ground(parent: Node3D, V: Array) -> void:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)

	for v in V:
		var q := (v as Vector2) * track_scale
		mn = Vector2(minf(mn.x, q.x), minf(mn.y, q.y))
		mx = Vector2(maxf(mx.x, q.x), maxf(mx.y, q.y))

	mn -= Vector2(ground_margin, ground_margin)
	mx += Vector2(ground_margin, ground_margin)
	var size := mx - mn
	var center := (mn + mx) * 0.5
	var top := road_y - ground_drop

	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 1.0, size.y)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = Vector3(center.x, top - 0.5, center.y)

	var pm := PlaneMesh.new()
	pm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground_color
	mat.roughness = 1.0
	mat.resource_name = "grass"
	pm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(0.0, 0.5, 0.0)
	body.add_child(mi)

	parent.add_child(body)


# =========================================================
# START POINTS (بعد المولّد، حسب اتجاه خط المنتصف عشان تطابق حركة البوتات)
# =========================================================
func _place_start_points(parent: Node3D) -> void:
	var scene_root := _scene_root()

	if scene_root == null:
		return

	var pos := Vector3(_start_pos.x, road_y, _start_pos.y)
	var forward := Vector3(_start_dir.x, 0.0, _start_dir.y)

	var lines := scene_root.find_children("TrackCenterline", "Node3D", true, false)

	if not lines.is_empty():
		var line := lines[0] as Node
		var pts: PackedVector3Array = line.get_meta("points", PackedVector3Array())
		var closed: bool = bool(line.get_meta("closed", false))

		if pts.size() > 4:
			var best := 0
			var bd := INF

			for i in range(pts.size()):
				var d := Vector2(pts[i].x - pos.x, pts[i].z - pos.z).length_squared()

				if d < bd:
					bd = d
					best = i

			var a := pts[best]
			var b: Vector3

			if best + 3 < pts.size():
				b = pts[best + 3]
			elif closed:
				b = pts[(best + 3) % pts.size()]
			else:
				b = pts[best]
				a = pts[maxi(best - 3, 0)]

			var f := b - a
			f.y = 0.0

			if f.length_squared() > 0.0001:
				forward = f.normalized()
				pos = Vector3(pts[best].x, pts[best].y, pts[best].z)

	var basis := Basis.looking_at(forward, Vector3.UP)
	var right := forward.cross(Vector3.UP).normalized()

	var sp := Marker3D.new()
	sp.name = "StartPoint"
	parent.add_child(sp)
	sp.global_transform = Transform3D(basis, pos + Vector3.UP * start_marker_height)

	for i in range(start_grid_cars):
		var row := int(i / 2)
		var col := i % 2
		var side := (-1.0 if col == 0 else 1.0) * road_width * 0.2
		var p := pos - forward * (start_grid_spacing * float(row + 1)) + right * side
		var m := Marker3D.new()
		m.name = "StartGrid_%d" % (i + 1)
		parent.add_child(m)
		m.global_transform = Transform3D(basis, p + Vector3.UP * start_marker_height)

	_set_owner(parent, scene_root)


# =========================================================
# FIND / CLEAR
# =========================================================
func _find_by_script(suffix: String) -> Node:
	var root := _scene_root()

	if root == null:
		root = get_tree().current_scene

	if root == null:
		return null

	var all: Array[Node] = [root]
	all.append_array(root.find_children("*", "Node3D", true, false))

	for n in all:
		var sc = n.get_script()

		if sc != null and str((sc as Script).resource_path).ends_with(suffix):
			return n

	return null


func _get_generator() -> Node3D:
	if track_generator != null and is_instance_valid(track_generator):
		return track_generator

	return _find_by_script("rybvgh.gd") as Node3D


func _get_grandstands() -> Node3D:
	if grandstands != null and is_instance_valid(grandstands):
		return grandstands

	return _find_by_script("track_grandstands.gd") as Node3D


func _clear_generated() -> void:
	var removed := 0

	for c in get_children():
		if c.has_meta(META_GENERATED) or str(c.name) == GENERATED_NAME:
			remove_child(c)
			c.free()
			removed += 1

	var gen := _get_generator()

	if gen != null and gen.has_meta(META_OLD_ROOT):
		var old = gen.get_meta(META_OLD_ROOT)

		if old != null and is_instance_valid(old):
			gen.set("road_root", old)

		gen.remove_meta(META_OLD_ROOT)

		if gen.has_method("_clear_generated"):
			gen.call("_clear_generated")

	var gs := _get_grandstands()

	if gs != null and gs.has_method("_clear_generated"):
		gs.call("_clear_generated")

	if removed > 0:
		print("TRACK MAPS: cleared the generated map.")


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
