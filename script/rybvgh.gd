@tool
extends Node3D

# =========================================================
# SMART TRACK GENERATOR  (Godot 4.x)
# ---------------------------------------------------------
# بيقرأ مجسمات الطريق، ويولّد:
#   1) كوليدر دقيق لسطح الطريق
#   2) جدران جانبية (كوليدر) وحواجز مرئية على الحواف الخارجية الحقيقية، حتى في المنحنيات
#   3) وصلات ذكية بين قطع الطريق:
#        SEAM  = نفس الطريق مكسور بفرق ارتفاع بسيط  -> يتسوّى (القطعة تتحرك لفوق/تحت) ويتعمل رقعة وصل
#        SLOPE = فرق ارتفاع متوسط (نزلة/طلعة مقصودة) -> ما يتحرك شي، بس رقعة وصل مائلة
#        DROP  = فرق كبير (درجة/سقوط مقصود)           -> ما يتلمس
#        JUMP  = فجوة كبيرة بين نهاية طريق وبداية طريق -> نطة! ما تتحذف ولا تتسوّى ولا يتحط عليها حاجز
#   4) نقاط JumpLip عند كل نطة، وتقرير مفصل في Output
# النزلات والطلعات والبنك داخل القطعة الواحدة ما تتغير أبدا. التسوية بس عند الوصلات.
# =========================================================

const GENERATED_NAME := "_SMART_TRACK_GENERATED"
const META_ORIG_Y := "_smart_track_orig_y"
const META_GENERATED := "_smart_track_generated"


# =========================================================
# 01 - ROAD SOURCE
# =========================================================
@export_group("01 - ROAD SOURCE")

@export var road_root: Node3D

# أسماء الـ Surface أو الماتيريال اللي تعتبر "طريق" (جزء من الاسم يكفي، بدون حساسية للحروف)
@export var road_surface_names: PackedStringArray = PackedStringArray(["road"])

# لو ما لقى أي سطح بهذا الاسم: يستخدم كل الأسطح المواجهة لفوق
@export var use_all_surfaces_if_none_match: bool = true

@export var skip_hidden_meshes: bool = true


# =========================================================
# 02 - GENERATION
# =========================================================
@export_group("02 - GENERATION")

@export var generate_now: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_generate_track")
		generate_now = false

@export var clear_generated: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_clear_generated")
		clear_generated = false

# يرجّع ارتفاعات القطع اللي سوّاها التسوية التلقائية لوضعها الأصلي
@export var restore_original_heights: bool = false:
	set(value):
		if value and is_inside_tree():
			call_deferred("_restore_heights")
		restore_original_heights = false

# يولّد وقت تشغيل اللعبة (لو ما حفظت النتيجة داخل المشهد)
@export var generate_on_game_start: bool = false


# =========================================================
# 03 - SMART JOINTS (الوصل والتسوية)
# =========================================================
@export_group("03 - SMART JOINTS")

# رقع وصل (كوليدر + شكل) تسد الفجوات الصغيرة بين القطع
@export var connect_road_pieces: bool = true

# أقصى فجوة أفقية تعتبر "نفس الطريق" (متر). أكبر منها = نطة
@export var seam_gap: float = 1.5

# أقصى مسافة بحث عن قطعة تكمل الطريق (متر). النطات الطويلة لازم تكون أقل منها
@export var jump_search_distance: float = 45.0

# فرق الارتفاع اللي يعتبر "طريق مش متساوي" ويتسوّى (متر)
@export var level_tolerance: float = 1.0

# عدد مرات إعادة التسوية (كل مرة يعيد قياس الوصلات بعد ما اتحركت القطع، عشان الفروقات الصغيرة الباقية تصفّر)
@export_range(1, 8, 1) var leveling_passes: int = 4

# فرق ارتفاع أكبر منه بس أقل من هذا = نزلة/طلعة، تتوصل برقعة مائلة بدون ما تتحرك القطع
@export var max_bridge_step: float = 3.0

# النطات: لو الفجوة أقل من هذا الرقم تتسد برقعة (0 = ما تتسد أبدا، تظل نطة)
@export var fill_jump_gaps_up_to: float = 0.0

# تسوية القطع (تحريك رأسي فقط عند الوصلات، وتحفظ شكل كل قطعة)
@export var enable_auto_leveling: bool = true
@export var keep_first_segment_fixed: bool = true
@export_range(5, 2000, 5) var leveling_iterations: int = 400
@export var max_vertical_correction: float = 3.0

# توافق الاتجاه والعرض عند الوصل
@export_range(0.0, 1.0, 0.05) var min_ahead_alignment: float = 0.6
@export_range(0.1, 3.0, 0.05) var width_tolerance: float = 0.6

# أي فرق ارتفاع يبقى بين قطعتين (بعد التسوية، أو لو القطعتين ما تتحركان) يتغطى برامب ناعم بدل الدرجة
@export var smooth_steps_with_ramps: bool = true

# طول الرامب لكل متر فرق ارتفاع (12 = ميل حوالي 5 درجات)
@export var ramp_length_per_meter: float = 12.0
@export var ramp_min_length: float = 0.8
@export var ramp_max_length: float = 8.0
@export var ramp_visible: bool = true

# كل قطعة طريق تتحرك لحالها (بدل ما تتحرك مع باقي القطع اللي معها في نفس العقدة الأب)
@export var level_individual_meshes: bool = true

# أي درجة عمودية موجودة جوه مجسم الطريق نفسه (قطعة طالعة عن اللي قبلها) تتحول في الكوليدر لنزلة/طلعة ناعمة
# بحيث العربية ما تخبط فيها حتى لو الشكل المرئي مش متساوي
@export var soften_risers_in_collision: bool = true

# أي درجة متبقية (بعد التسوية، أو جوه المجسم، أو بين قطعتين ما اتلقت وصلتهم): يتعمل لها رامب كوليدر على طول الحافة العليا
# بحيث العربية ما تحس بها حتى لو التسوية ما نفعت. بيشتغل على أي حافة قدامها طريق أوطى داخل seam_gap وفرق الارتفاع لحد max_bridge_step
@export var smooth_residual_steps: bool = true

# خط منتصف المسار (التفاف القطع بالترتيب). البوتات بتمشي عليه، ومنه هنحسب الدورات والمراكز بعدين
@export var create_centerline: bool = true
@export var show_centerline: bool = false   # يرسم خط المنتصف بلون وردي عشان تتأكد إنه ماشي صح على المضمار

# أصغر درجة تتعمل لها رامب (متر)
@export_range(0.0, 0.5, 0.005) var residual_step_min: float = 0.02


# =========================================================
# 04 - ROAD COLLISION
# =========================================================
@export_group("04 - ROAD COLLISION")

@export var create_road_collision: bool = true

@export_flags_3d_physics var road_collision_layer: int = 1


# =========================================================
# 05 - INVISIBLE SIDE WALLS
# =========================================================
@export_group("05 - INVISIBLE SIDE WALLS")

@export var create_side_walls: bool = true
@export var wall_height: float = 1.5
@export var wall_thickness: float = 0.5
@export var wall_offset: float = 0.15
@export var wall_vertical_offset: float = 0.0

# يمشي الجدار مع ميل الطريق (للبنك). غير مفعّل = جدار عمودي على العالم
@export var walls_follow_surface: bool = false

@export_flags_3d_physics var wall_collision_layer: int = 1
@export_flags_3d_physics var wall_collision_mask: int = 1

# جدار عند نهاية الطريق المقطوعة (اللي ما لها أي قطعة تكملها). النطات ما يتحط عليها أبدا
@export var block_dead_ends: bool = false

# جدار واحد بس على أقصى حافة للطريق: أي حافة يكون وراها طريق (نص الطريق، قطعة جنب قطعة، رصيف) ما يتحط عليها جدار
@export var outer_walls_only: bool = true

# المسافة اللي يدوّر فيها وراء الحافة على طريق (متر). لو في طريق جوّاها = مش حافة خارجية
@export_range(0.5, 10.0, 0.1) var outer_probe_distance: float = 2.5
@export_range(0.1, 1.0, 0.05) var outer_probe_step: float = 0.3

# فرق الارتفاع اللي يعتبر الطريق اللي وراء الحافة "نفس الطريق" (كباري/طرق فوق بعض ما تتحسب)
@export_range(0.1, 5.0, 0.1) var outer_height_tolerance: float = 1.0

# يمنع تكرار الجدران لو في مجسمات طريق فوق بعض أو متكررة في نفس المكان
@export var skip_duplicate_walls: bool = true
@export_range(0.1, 3.0, 0.05) var duplicate_distance: float = 0.6

# فجوة/جزيرة صغيرة محاطة بالطريق من أغلب الجهات (علامات، معابر، فتحات، فاصل ضيق): ما يتحط عليها جدار
# هذا أقصى حجم للفجوة (متر). 0 = تعطيل
@export_range(0.0, 15.0, 0.5) var outer_hole_max_size: float = 6.0


# =========================================================
# 06 - VISIBLE GUARDRAILS
# =========================================================
@export_group("06 - VISIBLE GUARDRAILS")

@export var create_guardrails: bool = true
@export var rail_height: float = 0.8
@export var rail_thickness: float = 0.25
@export var rail_offset: float = 0.15
@export var rail_color: Color = Color(0.8, 0.85, 0.9)


# =========================================================
# 07 - GEOMETRY SETTINGS
# =========================================================
@export_group("07 - GEOMETRY SETTINGS")

# زاوية الانعطاف اللي تعتبر "ركن" يفصل بين جانب الطريق ونهايته (درجة)
@export_range(20.0, 85.0, 1.0) var corner_angle: float = 55.0

# الجزء من الحافة اللي أقصر من هذي النسبة × أطول حافة يعتبر نهاية (cap) مو جانب
@export_range(0.1, 0.95, 0.05) var cap_length_ratio: float = 0.6

# أقل ميل لسطح يعتبر طريق (قيمة y للـ normal). المنحدرات الشديدة تحتاج رقم أقل
@export_range(0.05, 0.95, 0.05) var min_up_normal: float = 0.25

@export var min_chain_length: float = 0.3

# يمدد نهايات الجدران عشان ما يبقى فيها ثقب عند الوصلات
@export var wall_end_extend: float = 0.25

# سد الفجوات بين الجدران عند الوصلات والدورات: أي نهايتين جدار قريبين من بعض (ومش متلامسين) يتوصلوا بجدار
@export var close_wall_gaps: bool = true
@export_range(0.1, 8.0, 0.1) var wall_close_distance: float = 3.0

@export var vertex_precision: float = 0.001


# =========================================================
# 08 - DEBUG
# =========================================================
@export_group("08 - DEBUG")

@export var show_report: bool = true
@export var create_jump_markers: bool = true


# =========================================================
# INTERNAL DATA
# =========================================================

var _cap_counter: int = 0

const GRID_CELL := 4.0

# كل كم متر نقيس الدرجة المتبقية على طول الحافة (للرامب العام)
const EDGE_RAMP_SAMPLE := 1.0

var _grid := {}
var _grid_tris: Array = []
var _wall_segs: Array = []
var _wall_grid := {}


class Piece extends RefCounted:
	var mesh: MeshInstance3D
	var unit: int = -1
	var faces := PackedVector3Array()      # مثلثات الطريق بإحداثيات العالم (للكوليدر)
	var material: Material
	var flip: bool = false                 # الوجوه معكوسة (اللفة للأسفل)
	var sides: Array = []                  # Dictionary: pts, outs, ups, closed
	var caps: Array = []                   # Dictionary: a, b, center, out, width, piece
	var edges: Array = []                  # كل الحواف الخارجية للمجسم: [a, b, out]


func _ready() -> void:
	if not Engine.is_editor_hint() and generate_on_game_start:
		_generate_track()


# =========================================================
# MAIN
# =========================================================

func _generate_track() -> void:

	if road_root == null or not is_instance_valid(road_root):
		push_error("SMART TRACK: Assign Road Root!")
		return

	_clear_generated()

	var pieces := _collect_pieces()

	if pieces.is_empty():
		push_error("SMART TRACK: No road meshes found! (check road_surface_names)")
		return

	var units := _assign_units(pieces)

	for p in pieces:
		_analyze_piece(p as Piece)

	var joints := _find_joints(pieces)

	# تسوية الطريق عند الوصلات، وبعدها نعيد التحليل لأن القطع اتحركت
	var moved := 0

	if enable_auto_leveling:

		for _pass_index in range(maxi(leveling_passes, 1)):

			var step_moved := _apply_leveling(units, joints)

			if step_moved == 0:
				break

			moved += step_moved

			# القطع اتحركت: نعيد القراءة والتحليل ونقيس الوصلات من جديد
			pieces = _collect_pieces()
			units = _assign_units(pieces)

			for p in pieces:
				_analyze_piece(p as Piece)

			joints = _find_joints(pieces)

	# حاوية النتائج (بإحداثيات العالم مباشرة)
	var scene_root := _scene_root()

	var generated := Node3D.new()
	generated.name = GENERATED_NAME
	generated.set_meta(META_GENERATED, true)
	generated.top_level = true
	add_child(generated)
	generated.global_transform = Transform3D.IDENTITY

	var stats := {
		"road_colliders": 0,
		"wall_chains": 0,
		"patches": 0,
		"jumps": 0,
		"edge_ramps": 0,
		"max_step": 0.0,
		"wall_closures": 0,
		"centerline_points": 0,
	}

	# فهرس سطح الطريق كله (يستخدم للجدران الخارجية وتنعيم الدرجات)
	_build_road_index(pieces)
	_wall_segs.clear()
	_wall_grid.clear()

	# 1) كوليدر الطريق
	if create_road_collision:
		for p in pieces:
			var piece := p as Piece

			var col_faces := piece.faces

			if soften_risers_in_collision:
				col_faces = _soften_risers(piece)

			if col_faces.size() >= 3:
				_add_body(
					generated,
					"RoadCollision_" + str(piece.mesh.name),
					col_faces,
					road_collision_layer,
					road_collision_layer
				)
				stats["road_colliders"] += 1

	# 2) الجدران والحواجز على جوانب الطريق
	var wall_faces := PackedVector3Array()
	var rail_tris := PackedVector3Array()
	var rail_norms := PackedVector3Array()

	var all_parts: Array = []

	for p in pieces:
		var piece := p as Piece

		for chain in piece.sides:
			var parts := _outer_parts(chain as Dictionary)

			for part in parts:
				_add_chain_walls(_extend_chain(part as Dictionary), wall_faces, rail_tris, rail_norms)
				stats["wall_chains"] += 1
				all_parts.append(part)

			for part in parts:
				_register_wall_part(part as Dictionary)

	# 2b) سد فجوات الجدران عند الوصلات والدورات
	if create_side_walls and close_wall_gaps:
		stats["wall_closures"] = _close_wall_gaps(all_parts, wall_faces, rail_tris, rail_norms)

	# 3) الوصلات: رقع + نطات
	var patch_faces := PackedVector3Array()
	var patch_vis := PackedVector3Array()
	var patch_norms := PackedVector3Array()
	var patch_material: Material = null
	var jump_index := 0
	var joined_caps := {}
	var patched_caps: Array = []

	for j in joints:
		var joint := j as Dictionary
		var e: Dictionary = joint["e"]
		var f: Dictionary = joint["f"]
		var jtype: String = joint["type"]

		joined_caps[e["uid"]] = true
		joined_caps[f["uid"]] = true

		var do_patch := false

		if connect_road_pieces:
			if jtype == "SEAM" or jtype == "SLOPE":
				do_patch = true
			elif jtype == "JUMP" and fill_jump_gaps_up_to > 0.0 and float(joint["gap"]) <= fill_jump_gaps_up_to:
				do_patch = true

		var gap_h: float = joint["gap"]
		var dy_abs := absf(float(joint["dy"]))

		if do_patch and (gap_h > 0.03 or dy_abs > 0.004):
			_build_patch(e, f, patch_faces, patch_vis, patch_norms, wall_faces, rail_tris, rail_norms)
			stats["patches"] += 1
			patched_caps.append([e["a"], e["b"]])
			patched_caps.append([f["a"], f["b"]])

			if patch_material == null:
				var src := (e["piece"] as Piece).material
				patch_material = _flat_copy(src)

		if jtype == "JUMP":
			jump_index += 1
			stats["jumps"] += 1

			if create_jump_markers:
				_add_jump_marker(generated, jump_index, e, f, joint)

	# 3b) درجات متبقية: رامب كوليدر على أي حافة قدامها طريق أوطى (العربية ما تحس بالدرجة)
	if smooth_residual_steps:

		var ramp_info := _build_residual_ramps(pieces, patched_caps, patch_faces, patch_vis, patch_norms)

		stats["edge_ramps"] = ramp_info["count"]
		stats["max_step"] = ramp_info["max_step"]

		if patch_vis.size() >= 3 and patch_material == null:
			patch_material = _flat_copy((pieces[0] as Piece).material)

	# 3c) خط منتصف المسار
	if create_centerline:
		stats["centerline_points"] = _build_centerline(generated, pieces, joints)

	# 3d) بيانات الحواف الخارجية لأدوات تانية (مثلا المدرجات TrackGrandstands)
	_export_edges_meta(generated, pieces, all_parts)

	# 4) نهايات مقطوعة بدون أي قطعة تكملها
	if block_dead_ends and create_side_walls:
		for p in pieces:
			var piece := p as Piece

			for cap in piece.caps:
				var cd := cap as Dictionary

				if joined_caps.has(cd["uid"]):
					continue

				if outer_walls_only and _has_road_beyond(cd["center"], cd["out"]):
					continue

				_add_dead_end_wall(cd, wall_faces)

	# 5) إنشاء العقد
	if create_side_walls and wall_faces.size() >= 3:
		var body := _add_body(
			generated,
			"SideWalls",
			wall_faces,
			wall_collision_layer,
			wall_collision_mask
		)

		body.add_to_group("track_wall")

	if create_guardrails and rail_tris.size() >= 3:
		var rail_mat := StandardMaterial3D.new()
		rail_mat.albedo_color = rail_color
		rail_mat.metallic = 0.45
		rail_mat.roughness = 0.4
		rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		_add_mesh(generated, "VisibleGuardrails", rail_tris, rail_norms, rail_mat)

	if patch_faces.size() >= 3:
		_add_body(
			generated,
			"GapPatchCollision",
			patch_faces,
			road_collision_layer,
			road_collision_layer
		)

		if patch_vis.size() >= 3:
			_add_mesh(generated, "GapPatchVisual", patch_vis, patch_norms, patch_material)

	_set_owner(generated, scene_root)

	if show_report:
		_print_report(pieces, joints, moved, stats)


# =========================================================
# COLLECT ROAD MESHES
# =========================================================

func _collect_roads(node: Node, result: Array[MeshInstance3D]) -> void:

	for child in node.get_children():

		if _is_generated_branch(child):
			continue

		if child is MeshInstance3D:
			result.append(child)

		_collect_roads(child, result)


func _is_generated_branch(node: Node) -> bool:
	return node.name == GENERATED_NAME \
		or node.name == "_AUTO_TRACK_GENERATED" \
		or node.name == "_SMART_TRACK_GENERATED"


func _collect_pieces() -> Array:

	var meshes: Array[MeshInstance3D] = []
	_collect_roads(road_root, meshes)

	var pieces: Array = []

	for mi in meshes:

		if mi.mesh == null:
			continue

		if skip_hidden_meshes and not mi.is_visible_in_tree():
			continue

		var piece := Piece.new()
		piece.mesh = mi

		_extract_road_faces(piece)

		if piece.faces.size() >= 3:
			pieces.append(piece)

	# قطع مكررة فوق بعض في نفس المكان بالظبط: نسيب واحدة بس (التكرار بيبوّظ الوصلات والجدران وخط المنتصف)
	var unique: Array = []

	for p in pieces:

		var pc := p as Piece
		var dup := false
		var xf := pc.mesh.global_transform

		for q in unique:

			var qc := q as Piece
			var qx := qc.mesh.global_transform

			if qc.mesh.mesh == pc.mesh.mesh \
					and qx.origin.distance_to(xf.origin) < 0.2 \
					and qx.basis.x.distance_to(xf.basis.x) < 0.01 \
					and qx.basis.z.distance_to(xf.basis.z) < 0.01:
				dup = true
				break

		if dup:
			push_warning("SMART TRACK: قطعة مكررة فوق قطعة تانية في نفس المكان، اتجاهلت: " + str(pc.mesh.get_path()))
		else:
			unique.append(pc)

	return unique


# مجموعات التحريك: كل قطعة تتبع أول عقدة تحت road_root (هي اللي تتحرك عند التسوية)
func _assign_units(pieces: Array) -> Array[Node3D]:

	var units: Array[Node3D] = []

	for p in pieces:

		var piece := p as Piece
		var n: Node = piece.mesh

		if level_individual_meshes:

			# نطلع للأب فقط لو ما فيه غير هذي القطعة من الطريق تحته
			while n.get_parent() != null and n.get_parent() != road_root \
					and _pieces_under(n.get_parent(), pieces) == 1:
				n = n.get_parent()

		else:

			while n.get_parent() != null and n.get_parent() != road_root:
				n = n.get_parent()

		var unit := n as Node3D
		var index := units.find(unit)

		if index == -1:
			units.append(unit)
			index = units.size() - 1

		piece.unit = index

	return units


func _pieces_under(node: Node, pieces: Array) -> int:

	var count := 0

	for p in pieces:

		var mesh_node := (p as Piece).mesh

		if mesh_node == node or node.is_ancestor_of(mesh_node):
			count += 1

	return count


func _surface_matches(label: String) -> bool:

	var lowered := label.to_lower()

	if lowered == "":
		return false

	# لو القائمة فاضية نستخدم الاسم الافتراضي "road": الأسطح التانية (عشب، رصيف) مش جزء من الطريق
	var names := road_surface_names

	if names.is_empty():
		names = PackedStringArray(["road"])

	for wanted in names:
		if lowered.contains(wanted.to_lower()):
			return true

	return false


func _surface_label(mesh: Mesh, surface: int) -> String:

	if mesh is ArrayMesh:
		return (mesh as ArrayMesh).surface_get_name(surface)

	return ""


func _extract_road_faces(piece: Piece) -> void:

	var mesh := piece.mesh.mesh
	var xf := piece.mesh.global_transform

	var chosen: Array[int] = []

	for s in range(mesh.get_surface_count()):

		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var label := _surface_label(mesh, s)
		var mat := mesh.surface_get_material(s)

		if _surface_matches(label) or (mat != null and _surface_matches(mat.resource_name)):
			chosen.append(s)

	var by_name := not chosen.is_empty()

	if not by_name:

		if not use_all_surfaces_if_none_match:
			return

		for s in range(mesh.get_surface_count()):
			if mesh.surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES:
				chosen.append(s)

	var out_faces := PackedVector3Array()

	for s in chosen:

		var arrays := mesh.surface_get_arrays(s)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

		var indices := PackedInt32Array()
		var index_variant = arrays[Mesh.ARRAY_INDEX]

		if index_variant != null:
			indices = index_variant

		var tri_vertices := PackedVector3Array()

		if indices.is_empty():
			for i in range(0, vertices.size() - 2, 3):
				tri_vertices.append(vertices[i])
				tri_vertices.append(vertices[i + 1])
				tri_vertices.append(vertices[i + 2])
		else:
			for i in range(0, indices.size() - 2, 3):
				tri_vertices.append(vertices[indices[i]])
				tri_vertices.append(vertices[indices[i + 1]])
				tri_vertices.append(vertices[indices[i + 2]])

		for i in range(0, tri_vertices.size() - 2, 3):

			var a := xf * tri_vertices[i]
			var b := xf * tri_vertices[i + 1]
			var c := xf * tri_vertices[i + 2]

			if not by_name:
				# بدون اسم: نكتفي بالأسطح المواجهة لفوق فقط
				var n := (b - a).cross(c - a)

				if n.length_squared() < 0.0000001:
					continue

				if absf(n.normalized().y) < 0.35:
					continue

			out_faces.append(a)
			out_faces.append(b)
			out_faces.append(c)

		if piece.material == null:
			piece.material = mesh.surface_get_material(s)

	piece.faces = out_faces


# =========================================================
# ANALYZE ONE PIECE: boundary loops -> corners -> sides / caps
# =========================================================

func _analyze_piece(piece: Piece) -> void:

	piece.sides.clear()
	piece.caps.clear()
	piece.edges.clear()

	var faces := piece.faces
	var tri_count := int(faces.size() / 3.0)

	# اتجاه الوجوه: لو أغلبها مقلوبة (للأسفل) نقلب
	var up_count := 0
	var down_count := 0

	for t in range(tri_count):

		var n := (faces[t * 3 + 1] - faces[t * 3]).cross(faces[t * 3 + 2] - faces[t * 3])

		if n.length_squared() < 0.000000001:
			continue

		n = n.normalized()

		if n.y >= min_up_normal:
			up_count += 1
		elif n.y <= -min_up_normal:
			down_count += 1

	var flip := down_count > up_count
	piece.flip = flip

	# دمج النقاط وبناء المثلثات
	var pts := PackedVector3Array()
	var lookup := {}
	var tv := PackedInt32Array()
	var tn := PackedVector3Array()

	for t in range(tri_count):

		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]

		var n := (b - a).cross(c - a)

		if n.length_squared() < 0.000000001:
			continue

		n = n.normalized()

		if flip:
			n = -n

		if n.y < min_up_normal:
			continue

		var ia := _vertex_id(a, pts, lookup)
		var ib := _vertex_id(b, pts, lookup)
		var ic := _vertex_id(c, pts, lookup)

		if ia == ib or ib == ic or ia == ic:
			continue

		tv.append(ia)
		tv.append(ib)
		tv.append(ic)
		tn.append(n)

	if tn.is_empty():
		return

	# عدّ الحواف
	var edge_index := {}
	var ea := PackedInt32Array()
	var eb := PackedInt32Array()
	var ec := PackedInt32Array()
	var et := PackedInt32Array()

	for t in range(tn.size()):

		for k in range(3):

			var a := tv[t * 3 + k]
			var b := tv[t * 3 + (k + 1) % 3]

			var key := (mini(a, b) << 32) | maxi(a, b)

			if edge_index.has(key):
				var existing: int = edge_index[key]
				ec[existing] += 1
			else:
				edge_index[key] = ea.size()
				ea.append(a)
				eb.append(b)
				ec.append(1)
				et.append(t)

	# الحواف الخارجية (حافة تنتمي لمثلث واحد فقط)
	var vertex_edges := {}
	var boundary: Array[int] = []

	for e in range(ea.size()):

		if ec[e] != 1:
			continue

		boundary.append(e)

		var out_dir := _edge_outward(pts, tv, ea, eb, et, e)

		if out_dir.length_squared() > 0.000001:
			piece.edges.append([pts[ea[e]], pts[eb[e]], out_dir])

		for v in [ea[e], eb[e]]:
			if not vertex_edges.has(v):
				vertex_edges[v] = []

			(vertex_edges[v] as Array).append(e)

	if boundary.is_empty():
		return

	# تتبع الحواف وتكوين حلقات
	var used := {}

	for e0 in boundary:

		if used.has(e0):
			continue

		used[e0] = true

		var verts: Array[int] = [ea[e0], eb[e0]]
		var edges: Array[int] = [e0]
		var closed := false
		var cur: int = eb[e0]

		while true:

			var next_edge := -1

			for candidate in vertex_edges[cur]:
				if not used.has(candidate):
					next_edge = candidate
					break

			if next_edge == -1:
				break

			used[next_edge] = true
			edges.append(next_edge)

			var other: int = ea[next_edge] if eb[next_edge] == cur else eb[next_edge]

			if other == verts[0]:
				closed = true
				break

			verts.append(other)
			cur = other

		if not closed:

			cur = verts[0]

			while true:

				var prev_edge := -1

				for candidate in vertex_edges[cur]:
					if not used.has(candidate):
						prev_edge = candidate
						break

				if prev_edge == -1:
					break

				used[prev_edge] = true
				edges.insert(0, prev_edge)

				var other2: int = ea[prev_edge] if eb[prev_edge] == cur else eb[prev_edge]

				verts.insert(0, other2)
				cur = other2

		_process_loop(piece, pts, tv, tn, ea, eb, et, verts, edges, closed)


func _process_loop(
	piece: Piece,
	pts: PackedVector3Array,
	tv: PackedInt32Array,
	tn: PackedVector3Array,
	ea: PackedInt32Array,
	eb: PackedInt32Array,
	et: PackedInt32Array,
	verts: Array[int],
	edges: Array[int],
	closed: bool
) -> void:

	var n := verts.size()

	if n < 2:
		return

	# اتجاه الخارج وميل السطح لكل حافة
	var edge_out: Array[Vector3] = []
	var edge_up: Array[Vector3] = []

	for e in edges:
		edge_out.append(_edge_outward(pts, tv, ea, eb, et, e))
		edge_up.append(tn[et[e]])

	var lp := PackedVector3Array()
	var lo := PackedVector3Array()
	var lu := PackedVector3Array()

	for i in range(n):

		lp.append(pts[verts[i]])

		var o := Vector3.ZERO
		var u := Vector3.ZERO

		if closed or i < edges.size():
			o += edge_out[i]
			u += edge_up[i]

		if closed or i > 0:
			var prev := (i - 1 + n) % n
			o += edge_out[prev]
			u += edge_up[prev]

		o.y = 0.0

		if o.length_squared() < 0.000001:
			o = Vector3.RIGHT

		if u.length_squared() < 0.000001:
			u = Vector3.UP

		lo.append(o.normalized())
		lu.append(u.normalized())

	var split := _split_chain(lp, closed)
	var subs: Array = split["subs"]
	var no_corners: bool = split["no_corners"]

	var lengths: Array[float] = []

	for s in subs:
		var seg_indices: PackedInt32Array = s
		lengths.append(_chain_length(lp, seg_indices))

	var kinds: Array[int] = []

	for i in range(subs.size()):
		kinds.append(0)

	if not no_corners and subs.size() >= 2:

		if subs.size() == 4 and closed:

			# شريط عادي: أضلاع متبادلة جانب / نهاية / جانب / نهاية
			var s02 := lengths[0] + lengths[2]
			var s13 := lengths[1] + lengths[3]

			if s02 >= s13:
				kinds[1] = 1
				kinds[3] = 1
			else:
				kinds[0] = 1
				kinds[2] = 1

		else:

			var longest := 0.0

			for l in lengths:
				longest = maxf(longest, l)

			for i in range(subs.size()):
				if lengths[i] < cap_length_ratio * longest:
					kinds[i] = 1

	for i in range(subs.size()):

		if lengths[i] < min_chain_length:
			continue

		var indices: PackedInt32Array = subs[i]

		var cp := PackedVector3Array()
		var co := PackedVector3Array()
		var cu := PackedVector3Array()

		for k in indices:
			cp.append(lp[k])
			co.append(lo[k])
			cu.append(lu[k])

		if kinds[i] == 0:

			piece.sides.append({
				"pts": cp,
				"outs": co,
				"ups": cu,
				"closed": no_corners
			})

		else:

			var a := cp[0]
			var b := cp[cp.size() - 1]

			var out_sum := Vector3.ZERO

			for o in co:
				out_sum += o

			out_sum.y = 0.0

			if out_sum.length_squared() < 0.000001:
				continue

			_cap_counter += 1

			piece.caps.append({
				"uid": _cap_counter,
				"a": a,
				"b": b,
				"center": (a + b) * 0.5,
				"out": out_sum.normalized(),
				"width": a.distance_to(b),
				"piece": piece
			})


# الاتجاه الأفقي للخارج من حافة (عكس المثلث اللي تنتمي له)
func _edge_outward(
	pts: PackedVector3Array,
	tv: PackedInt32Array,
	ea: PackedInt32Array,
	eb: PackedInt32Array,
	et: PackedInt32Array,
	e: int
) -> Vector3:

	var a := pts[ea[e]]
	var b := pts[eb[e]]
	var t := et[e]

	var third := a

	for k in range(3):

		var v := tv[t * 3 + k]

		if v != ea[e] and v != eb[e]:
			third = pts[v]

	var dir := b - a
	dir.y = 0.0

	if dir.length_squared() < 0.0000001:
		return Vector3.ZERO

	dir = dir.normalized()

	var out := Vector3(-dir.z, 0.0, dir.x)

	var to_third := third - (a + b) * 0.5
	to_third.y = 0.0

	if out.dot(to_third) > 0.0:
		out = -out

	return out


# تقسيم الحلقة عند الأركان (زاوية الانعطاف الأفقية أكبر من corner_angle)
func _split_chain(pts: PackedVector3Array, closed: bool) -> Dictionary:

	var n := pts.size()
	var corners: Array[int] = []

	var first := 0 if closed else 1
	var last := n if closed else n - 1

	for i in range(first, last):

		var prev := pts[(i - 1 + n) % n]
		var cur := pts[i]
		var nxt := pts[(i + 1) % n]

		var d1 := Vector2(cur.x - prev.x, cur.z - prev.z)
		var d2 := Vector2(nxt.x - cur.x, nxt.z - cur.z)

		if d1.length_squared() < 0.000001 or d2.length_squared() < 0.000001:
			continue

		if absf(rad_to_deg(d1.angle_to(d2))) > corner_angle:
			corners.append(i)

	var subs: Array = []

	if corners.is_empty():

		var whole := PackedInt32Array()

		for i in range(n):
			whole.append(i)

		subs.append(whole)

		return {"subs": subs, "no_corners": closed}

	if closed:

		var m := corners.size()

		for k in range(m):

			var c0 := corners[k]
			var c1 := corners[(k + 1) % m]

			var seg := PackedInt32Array()
			var i := c0

			seg.append(i)

			while true:

				i = (i + 1) % n
				seg.append(i)

				if i == c1:
					break

			subs.append(seg)

	else:

		var bounds: Array[int] = [0]
		bounds.append_array(corners)
		bounds.append(n - 1)

		for k in range(bounds.size() - 1):

			var seg := PackedInt32Array()

			for i in range(bounds[k], bounds[k + 1] + 1):
				seg.append(i)

			subs.append(seg)

	return {"subs": subs, "no_corners": false}


func _chain_length(pts: PackedVector3Array, indices: PackedInt32Array) -> float:

	var total := 0.0

	for i in range(indices.size() - 1):
		total += pts[indices[i]].distance_to(pts[indices[i + 1]])

	return total


func _vertex_id(point: Vector3, points: PackedVector3Array, lookup: Dictionary) -> int:

	var precision := maxf(vertex_precision, 0.000001)

	var key := Vector3i(
		roundi(point.x / precision),
		roundi(point.y / precision),
		roundi(point.z / precision)
	)

	if lookup.has(key):
		return lookup[key]

	var id := points.size()

	points.append(point)
	lookup[key] = id

	return id


# =========================================================
# JOINTS: يلاقي القطعة اللي تكمل كل نهاية، ويصنّف الوصلة
# =========================================================

func _find_joints(pieces: Array) -> Array:

	var caps: Array = []

	for p in pieces:
		for c in (p as Piece).caps:
			caps.append(c)

	var best: Array[int] = []

	for i in range(caps.size()):

		var ci: Dictionary = caps[i]
		var best_cost := INF
		var best_j := -1

		for j in range(caps.size()):

			if i == j:
				continue

			var cj: Dictionary = caps[j]

			if ci["piece"] == cj["piece"]:
				continue

			var cost := _joint_cost(ci, cj)

			if cost < best_cost:
				best_cost = cost
				best_j = j

		best.append(best_j)

	var joints: Array = []
	var matched := {}

	for i in range(caps.size()):

		var j := best[i]

		if j <= i:
			continue

		if best[j] != i:
			continue

		var e: Dictionary = caps[i]
		var f: Dictionary = caps[j]

		joints.append(_make_joint(e, f))
		matched[e["uid"]] = true
		matched[f["uid"]] = true

	# مرحلة ثانية: نهايات بدون شريك لكنها تلامس نهاية ثانية تقريبا (فجوة صغيرة)
	for i in range(caps.size()):

		var ci: Dictionary = caps[i]

		if matched.has(ci["uid"]):
			continue

		var pick := -1
		var pick_gap := INF

		for j in range(caps.size()):

			if i == j:
				continue

			var cj: Dictionary = caps[j]

			if matched.has(cj["uid"]) or ci["piece"] == cj["piece"]:
				continue

			var near_gap := _flat_distance(ci["center"], cj["center"])

			if near_gap > seam_gap or near_gap >= pick_gap:
				continue

			var oi: Vector3 = ci["out"]
			var oj: Vector3 = cj["out"]

			if oi.dot(oj) > 0.3:
				continue

			var wi: float = ci["width"]
			var wj: float = cj["width"]

			if wi < 0.01 or wj < 0.01:
				continue

			var wide := 1.0 + width_tolerance * 2.0
			var wr := wi / wj

			if wr > wide or wr < 1.0 / wide:
				continue

			pick = j
			pick_gap = near_gap

		if pick != -1:

			var cj2: Dictionary = caps[pick]

			joints.append(_make_joint(ci, cj2))
			matched[ci["uid"]] = true
			matched[cj2["uid"]] = true

	return joints


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


func _make_joint(e: Dictionary, f: Dictionary) -> Dictionary:

	var ec: Vector3 = e["center"]
	var fc: Vector3 = f["center"]

	var gap := _flat_distance(ec, fc)
	var dy := fc.y - ec.y

	var jtype := "JUMP"

	if gap <= seam_gap:

		if absf(dy) <= level_tolerance:
			jtype = "SEAM"
		elif absf(dy) <= max_bridge_step:
			jtype = "SLOPE"
		else:
			jtype = "DROP"

	return {
		"e": e,
		"f": f,
		"gap": gap,
		"dy": dy,
		"type": jtype
	}


func _joint_cost(e: Dictionary, f: Dictionary) -> float:

	var ec: Vector3 = e["center"]
	var fc: Vector3 = f["center"]

	var dh := Vector2(fc.x - ec.x, fc.z - ec.z)
	var gap := dh.length()

	if gap > jump_search_distance:
		return INF

	var eo: Vector3 = e["out"]
	var fo: Vector3 = f["out"]

	# لازم النهايتين تواجهان بعض
	if eo.dot(fo) > -0.35:
		return INF

	# الفجوات الكبيرة (نطات): لازم القطعة الثانية قدام فتحة الأولى بالضبط
	if gap > seam_gap:

		var dir := Vector3(dh.x, 0.0, dh.y) / gap

		if dir.dot(eo) < min_ahead_alignment:
			return INF

		if (-dir).dot(fo) < min_ahead_alignment:
			return INF

	var we: float = e["width"]
	var wf: float = f["width"]

	if we < 0.01 or wf < 0.01:
		return INF

	var ratio := we / wf

	if ratio > 1.0 + width_tolerance or ratio < 1.0 / (1.0 + width_tolerance):
		return INF

	return gap + 0.25 * absf(fc.y - ec.y)


# =========================================================
# AUTO LEVELING: يعدل بس الوصلات من نوع SEAM (فرق صغير)، ويحفظ شكل كل قطعة
# =========================================================

func _apply_leveling(units: Array[Node3D], joints: Array) -> int:

	var count := units.size()
	var constraints: Array = []

	for j in joints:

		var joint := j as Dictionary

		if joint["type"] != "SEAM":
			continue

		var e: Dictionary = joint["e"]
		var f: Dictionary = joint["f"]

		var ue: int = (e["piece"] as Piece).unit
		var uf: int = (f["piece"] as Piece).unit

		if ue == uf:
			continue

		var ye: float = (e["center"] as Vector3).y
		var yf: float = (f["center"] as Vector3).y

		# ye + off_e = yf + off_f  ->  off_f = off_e + (ye - yf)
		constraints.append({"a": ue, "b": uf, "d": ye - yf})

	if constraints.is_empty():
		return 0

	var adjacency: Array = []

	for i in range(count):
		adjacency.append([])

	for c in constraints:

		var a: int = c["a"]
		var b: int = c["b"]
		var d: float = c["d"]

		adjacency[a].append({"o": b, "d": d})
		adjacency[b].append({"o": a, "d": -d})

	var offsets: Array[float] = []
	var component: Array[int] = []

	for i in range(count):
		offsets.append(0.0)
		component.append(-1)

	var anchors: Array[int] = []
	var comp_id := 0

	# BFS: أول قطعة في كل مجموعة متصلة = مرساة
	for start in range(count):

		if component[start] != -1 or adjacency[start].is_empty():
			continue

		anchors.append(start)
		component[start] = comp_id

		var queue: Array[int] = [start]

		while not queue.is_empty():

			var cur: int = queue.pop_front()

			for entry in adjacency[cur]:

				var other: int = entry["o"]

				if component[other] != -1:
					continue

				component[other] = comp_id
				offsets[other] = offsets[cur] + float(entry["d"])
				queue.append(other)

		comp_id += 1

	# تنعيم: لو الطريق حلقة مقفولة، الخطأ يتوزع على كل القطع
	for iteration in range(leveling_iterations):

		var largest_change := 0.0

		for i in range(count):

			if component[i] < 0 or anchors.has(i):
				continue

			var total := 0.0
			var n := 0

			for entry in adjacency[i]:
				total += offsets[int(entry["o"])] - float(entry["d"])
				n += 1

			if n == 0:
				continue

			var value := total / float(n)

			largest_change = maxf(largest_change, absf(value - offsets[i]))
			offsets[i] = value

		if largest_change < 0.00001:
			break

	# لو ما نبي نثبت أول قطعة: نخلي متوسط كل مجموعة صفر (أقل حركة ممكنة)
	if not keep_first_segment_fixed:

		for cid in range(comp_id):

			var sum := 0.0
			var members := 0

			for i in range(count):
				if component[i] == cid:
					sum += offsets[i]
					members += 1

			if members > 0:
				var mean := sum / float(members)

				for i in range(count):
					if component[i] == cid:
						offsets[i] -= mean

	var corrected := 0

	for i in range(count):

		var shift := clampf(offsets[i], -max_vertical_correction, max_vertical_correction)

		if absf(shift) < 0.001:
			continue

		var unit := units[i]

		if not unit.has_meta(META_ORIG_Y):
			unit.set_meta(META_ORIG_Y, unit.global_position.y)

		var pos := unit.global_position
		pos.y += shift
		unit.global_position = pos

		corrected += 1

	return corrected


func _restore_heights() -> void:

	if road_root == null or not is_instance_valid(road_root):
		return

	var restored := _restore_recursive(road_root)

	print("SMART TRACK: restored heights for ", restored, " road sections.")


func _restore_recursive(node: Node) -> int:

	var restored := 0

	for child in node.get_children():

		if _is_generated_branch(child):
			continue

		if child is Node3D and child.has_meta(META_ORIG_Y):

			var n3 := child as Node3D
			var pos := n3.global_position
			pos.y = float(n3.get_meta(META_ORIG_Y))
			n3.global_position = pos
			n3.remove_meta(META_ORIG_Y)

			restored += 1

		restored += _restore_recursive(child)

	return restored


# =========================================================
# WALLS / GUARDRAILS
# =========================================================

# يمدد أطراف السلسلة المفتوحة شوي عشان ما يبقى فيها ثقب عند الوصلات
func _extend_chain(chain: Dictionary) -> Dictionary:

	var closed: bool = chain["closed"]
	var pts: PackedVector3Array = chain["pts"]
	var outs: PackedVector3Array = chain["outs"]
	var ups: PackedVector3Array = chain["ups"]

	if closed or pts.size() < 2 or wall_end_extend <= 0.0:
		return chain

	var new_pts := pts.duplicate()

	var t0 := pts[0] - pts[1]
	var t1 := pts[pts.size() - 1] - pts[pts.size() - 2]

	if t0.length_squared() > 0.000001:
		new_pts[0] = pts[0] + t0.normalized() * wall_end_extend

	if t1.length_squared() > 0.000001:
		new_pts[pts.size() - 1] = pts[pts.size() - 1] + t1.normalized() * wall_end_extend

	return {"pts": new_pts, "outs": outs, "ups": ups, "closed": false}


# سد الفجوات: نهايات الجدران القريبة من بعض (جنب الوصلات أو عند اللفات) بيتوصلوا بجدار قصير
func _close_wall_gaps(
	parts: Array,
	wall_faces: PackedVector3Array,
	rail_tris: PackedVector3Array,
	rail_norms: PackedVector3Array
) -> int:

	var ends: Array = []

	for pi in range(parts.size()):

		var part: Dictionary = parts[pi]
		var pts: PackedVector3Array = part["pts"]
		var outs: PackedVector3Array = part["outs"]
		var ups: PackedVector3Array = part["ups"]
		var n := pts.size()

		if n < 2:
			continue

		for end in [0, 1]:

			var i := 0 if end == 0 else n - 1
			var j := 1 if end == 0 else n - 2
			var dir := pts[i] - pts[j]
			dir.y = 0.0

			if dir.length_squared() < 0.000001:
				continue

			ends.append({
				"pos": pts[i],
				"out": outs[i],
				"up": ups[i],
				"dir": dir.normalized(),
				"part": pi,
			})

	var best: Array[int] = []
	var h_tol := maxf(outer_height_tolerance, max_bridge_step)

	for i in range(ends.size()):

		var a: Dictionary = ends[i]
		var ap: Vector3 = a["pos"]
		var best_d := INF
		var best_j := -1

		for j in range(ends.size()):

			if i == j:
				continue

			var b: Dictionary = ends[j]

			if int(a["part"]) == int(b["part"]):
				continue

			var bp: Vector3 = b["pos"]
			var d := _flat_distance(ap, bp)

			if d < 0.05 or d > wall_close_distance or d >= best_d:
				continue

			if absf(ap.y - bp.y) > h_tol:
				continue

			var ao: Vector3 = a["out"]
			var bo: Vector3 = b["out"]

			if ao.dot(bo) < 0.2:
				continue

			var v := Vector3(bp.x - ap.x, 0.0, bp.z - ap.z).normalized()
			var ad: Vector3 = a["dir"]
			var bd: Vector3 = b["dir"]

			if ad.dot(v) < -0.35 or bd.dot(-v) < -0.35:
				continue

			best_d = d
			best_j = j

		best.append(best_j)

	var count := 0

	for i in range(ends.size()):

		var j := best[i]

		if j <= i or best[j] != i:
			continue

		var a2: Dictionary = ends[i]
		var b2: Dictionary = ends[j]

		var chain := {
			"pts": PackedVector3Array([a2["pos"], b2["pos"]]),
			"outs": PackedVector3Array([a2["out"], b2["out"]]),
			"ups": PackedVector3Array([a2["up"], b2["up"]]),
			"closed": false,
		}

		_add_chain_walls(_extend_chain(chain), wall_faces, rail_tris, rail_norms)
		count += 1

	return count


# =========================================================
# CENTERLINE: خط منتصف المسار بترتيب القطع (للبوتات، وللدورات والمراكز بعدين)
# =========================================================

func _other_cap(piece: Piece, cin: Dictionary) -> Dictionary:

	var best := {}
	var best_d := -1.0
	var cc: Vector3 = cin["center"]

	for c in piece.caps:

		var cd := c as Dictionary

		if int(cd["uid"]) == int(cin["uid"]):
			continue

		var d := _flat_distance(cc, cd["center"])

		if d > best_d:
			best_d = d
			best = cd

	return best


func _push_line_point(pts: PackedVector3Array, widths: PackedFloat32Array, p: Vector3, w: float) -> void:

	if pts.size() > 0 and pts[pts.size() - 1].distance_to(p) < 0.3:
		return

	pts.append(p)
	widths.append(w)


func _polyline_length(pts: PackedVector3Array) -> float:

	var l := 0.0

	for i in range(1, pts.size()):
		l += pts[i].distance_to(pts[i - 1])

	return l


func _polyline_at(pts: PackedVector3Array, total: float, t: float) -> Vector3:

	var target := total * clampf(t, 0.0, 1.0)
	var acc := 0.0

	for i in range(1, pts.size()):

		var seg := pts[i].distance_to(pts[i - 1])

		if acc + seg >= target or i == pts.size() - 1:
			var f := 0.0
			if seg > 0.0001:
				f = clampf((target - acc) / seg, 0.0, 1.0)
			return pts[i - 1].lerp(pts[i], f)

		acc += seg

	return pts[pts.size() - 1]


func _orient_from(pts: PackedVector3Array, from_center: Vector3) -> PackedVector3Array:

	var res := pts.duplicate()

	if res[0].distance_to(from_center) > res[res.size() - 1].distance_to(from_center):
		res.reverse()

	return res


# نص الطريق من حافتي القطعة الفعليتين (الجانبين): نقطة في النص بين نقطتين بنفس النسبة على الحافتين.
# بيطلع منحنى حقيقي في الدورات بدل ما نخمّنه من النهايات.
func _piece_midline(piece: Piece, cin: Dictionary, cout: Dictionary) -> Dictionary:

	var chains: Array = []

	for c in piece.sides:

		var d := c as Dictionary
		var cp: PackedVector3Array = d["pts"]

		if cp.size() >= 2:
			chains.append({"pts": cp, "len": _polyline_length(cp)})

	if chains.size() < 2:
		return {}

	chains.sort_custom(func(a, b): return float(a["len"]) > float(b["len"]))

	var a_pts: PackedVector3Array = chains[0]["pts"]
	var b_pts: PackedVector3Array = chains[1]["pts"]
	var la: float = chains[0]["len"]
	var lb: float = chains[1]["len"]

	var c_in: Vector3 = cin["center"]
	var c_out: Vector3 = cout["center"]
	var chord := c_in.distance_to(c_out)

	if la < chord * 0.5 or lb < chord * 0.5:
		return {}

	a_pts = _orient_from(a_pts, c_in)
	b_pts = _orient_from(b_pts, c_in)

	# لازم يكونوا على جنبين مختلفين من الطريق
	if a_pts[0].distance_to(b_pts[0]) < 1.5:
		return {}

	var n := clampi(int(maxf(la, lb) / 2.0), 4, 32)
	var out_pts := PackedVector3Array()
	var out_w := PackedFloat32Array()

	for k in range(n + 1):

		var t := float(k) / float(n)
		var pa := _polyline_at(a_pts, la, t)
		var pb := _polyline_at(b_pts, lb, t)

		out_pts.append((pa + pb) * 0.5)
		out_w.append(Vector2(pa.x - pb.x, pa.z - pb.z).length())

	return {"pts": out_pts, "w": out_w}


# مسار القطعة الواحدة: من حافتيها لو متاحين، وإلا منحنى بين مركزي النهايتين
func _append_piece_line(pts: PackedVector3Array, widths: PackedFloat32Array, piece: Piece, cin: Dictionary, cout: Dictionary) -> void:

	var mid := _piece_midline(piece, cin, cout)

	if not mid.is_empty():

		var mp: PackedVector3Array = mid["pts"]
		var mw: PackedFloat32Array = mid["w"]

		for k in range(mp.size()):
			_push_line_point(pts, widths, mp[k], mw[k])

		return


	var p0: Vector3 = cin["center"]
	var p1: Vector3 = cout["center"]
	var w0: float = cin["width"]
	var w1: float = cout["width"]

	var t0: Vector3 = -(cin["out"] as Vector3)
	var t1: Vector3 = cout["out"]

	_push_line_point(pts, widths, p0, w0)

	var denom := t0.x * t1.z - t0.z * t1.x

	if absf(denom) > 0.05:

		var dx := p1.x - p0.x
		var dz := p1.z - p0.z
		var s_ := (dx * t1.z - dz * t1.x) / denom
		var u_ := (dx * t0.z - dz * t0.x) / denom
		var chord := Vector2(dx, dz).length()

		if s_ > 0.0 and u_ < 0.0 and s_ < chord * 3.0 and absf(u_) < chord * 3.0:

			var ctrl := Vector3(p0.x + t0.x * s_, 0.0, p0.z + t0.z * s_)

			for k in range(1, 8):

				var t := float(k) / 8.0
				var a := Vector2(p0.x, p0.z).lerp(Vector2(ctrl.x, ctrl.z), t)
				var b := Vector2(ctrl.x, ctrl.z).lerp(Vector2(p1.x, p1.z), t)
				var q := a.lerp(b, t)

				_push_line_point(pts, widths, Vector3(q.x, lerpf(p0.y, p1.y, t), q.y), lerpf(w0, w1, t))

	_push_line_point(pts, widths, p1, w1)


# أقرب نهاية قطعة قدام نهاية معينة (لو الوصلة ما اتسجلتش): في اتجاه النهاية، ومواجهة لها
func _find_next_cap(cout: Dictionary, pieces: Array, visited: Dictionary, closing: Piece) -> Dictionary:

	var c0: Vector3 = cout["center"]
	var o0: Vector3 = cout["out"]
	var best := {}
	var best_d := 90.0

	for p in pieces:

		var pc := p as Piece

		if visited.has(pc.get_instance_id()) and pc != closing:
			continue

		for c in pc.caps:

			var cd := c as Dictionary

			if int(cd["uid"]) == int(cout["uid"]):
				continue

			var cc: Vector3 = cd["center"]
			var d := _flat_distance(c0, cc)

			if d < 0.3 or d >= best_d:
				continue

			if absf(cc.y - c0.y) > 40.0:
				continue

			var dir := Vector3(cc.x - c0.x, 0.0, cc.z - c0.z).normalized()

			if dir.dot(o0) < 0.5:
				continue

			var oc: Vector3 = cd["out"]

			if oc.dot(o0) > -0.2:
				continue

			best = cd
			best_d = d

	return best


# يحفظ الجدران الخارجية (كل القطع) + عينات من حدود الطريق داخل عقدة TrackOuterEdges،
# عشان أداة المدرجات تقدر تقرأها (نفس فكرة TrackCenterline)
func _export_edges_meta(parent: Node3D, pieces: Array, parts: Array) -> void:

	var out_parts: Array = []

	for part in parts:
		var d := part as Dictionary
		out_parts.append({
			"pts": d["pts"],
			"outs": d["outs"],
			"closed": bool(d.get("closed", false)),
		})

	var samples := PackedVector3Array()

	for p in pieces:
		for e in (p as Piece).edges:
			var a: Vector3 = e[0]
			var b: Vector3 = e[1]
			var n := maxi(int(a.distance_to(b) / 2.0), 1)

			for i in range(n + 1):
				samples.append(a.lerp(b, float(i) / float(n)))

	var node := Node3D.new()
	node.name = "TrackOuterEdges"
	node.set_meta(META_GENERATED, true)
	node.set_meta("parts", out_parts)
	node.set_meta("road_samples", samples)
	parent.add_child(node)
	node.add_to_group("track_outer_edges")


func _build_centerline(parent: Node3D, pieces: Array, joints: Array) -> int:

	var partner := {}

	for j in joints:
		var e: Dictionary = (j as Dictionary)["e"]
		var f: Dictionary = (j as Dictionary)["f"]
		partner[e["uid"]] = f
		partner[f["uid"]] = e

	# نبدأ من قطع ليها نهاية مفتوحة (بدون شريك)، وبعدين الباقي (الحلقات)
	var starts: Array = []

	for p in pieces:
		var piece := p as Piece
		for c in piece.caps:
			if not partner.has((c as Dictionary)["uid"]):
				starts.append([piece, c])

	for p in pieces:
		var piece := p as Piece
		if piece.caps.size() > 0:
			starts.append([piece, piece.caps[0]])

	var visited := {}
	var best_pts := PackedVector3Array()
	var best_w := PackedFloat32Array()
	var best_closed := false
	var best_count := 0

	for st in starts:

		var sp: Piece = st[0]

		if visited.has(sp.get_instance_id()):
			continue

		var cin: Dictionary = st[1]
		var cur := sp
		var pts := PackedVector3Array()
		var widths := PackedFloat32Array()
		var count := 0
		var closed := false

		while cur != null and not visited.has(cur.get_instance_id()):

			visited[cur.get_instance_id()] = true
			count += 1

			var cout := _other_cap(cur, cin)

			if cout.is_empty():
				break

			_append_piece_line(pts, widths, cur, cin, cout)

			var nxt: Dictionary = {}

			if partner.has(cout["uid"]):
				nxt = partner[cout["uid"]]
			else:
				# مفيش وصلة متسجلة (نطة طويلة أو وصلة ما اتلقتش): ندوّر على أقرب قطعة قدامنا
				nxt = _find_next_cap(cout, pieces, visited, sp if count >= 3 else null)

			if nxt.is_empty():
				break

			var np: Piece = nxt["piece"]

			if visited.has(np.get_instance_id()):
				closed = (np == sp)
				break

			cur = np
			cin = nxt

		if count > best_count:
			best_count = count
			best_pts = pts
			best_w = widths
			best_closed = closed

	if best_pts.size() < 2:
		return 0

	print("Centerline: ", best_count, " pieces of ", pieces.size(), ", closed=", best_closed)

	var line := Node3D.new()
	line.name = "TrackCenterline"
	line.set_meta(META_GENERATED, true)
	line.set_meta("points", best_pts)
	line.set_meta("widths", best_w)
	line.set_meta("closed", best_closed)
	parent.add_child(line)
	line.add_to_group("track_centerline")

	if show_centerline:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var verts := PackedVector3Array()
		for v in best_pts:
			verts.append(v + Vector3.UP * 0.6)
		if best_closed:
			verts.append(best_pts[0] + Vector3.UP * 0.6)
		arrays[Mesh.ARRAY_VERTEX] = verts
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "TrackCenterlineVisual"
		mi.mesh = am
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.1, 0.8)
		mat.no_depth_test = true
		mi.material_override = mat
		mi.set_meta(META_GENERATED, true)
		parent.add_child(mi)

	return best_pts.size()


func _add_chain_walls(
	chain: Dictionary,
	wall_faces: PackedVector3Array,
	rail_tris: PackedVector3Array,
	rail_norms: PackedVector3Array
) -> void:

	if create_side_walls:
		_build_prism(
			chain,
			wall_offset,
			wall_thickness,
			wall_height,
			wall_vertical_offset,
			walls_follow_surface,
			wall_faces,
			PackedVector3Array(),
			false
		)

	if create_guardrails:
		_build_prism(
			chain,
			rail_offset,
			rail_thickness,
			rail_height,
			0.0,
			walls_follow_surface,
			rail_tris,
			rail_norms,
			true
		)


func _build_prism(
	chain: Dictionary,
	offset: float,
	thickness: float,
	height: float,
	vertical_offset: float,
	follow_surface: bool,
	tris: PackedVector3Array,
	norms: PackedVector3Array,
	want_normals: bool
) -> void:

	var pts: PackedVector3Array = chain["pts"]
	var outs: PackedVector3Array = chain["outs"]
	var ups: PackedVector3Array = chain["ups"]
	var closed: bool = chain["closed"]

	var n := pts.size()

	if n < 2:
		return

	# مقطع الجدار عند كل نقطة: داخلي أسفل / داخلي أعلى / خارجي أعلى / خارجي أسفل
	var p_ib := PackedVector3Array()
	var p_it := PackedVector3Array()
	var p_ot := PackedVector3Array()
	var p_ob := PackedVector3Array()

	for i in range(n):

		var up := Vector3.UP
		var out := outs[i]

		if follow_surface:
			up = ups[i]
			out = out - up * out.dot(up)

			if out.length_squared() < 0.000001:
				out = outs[i]

			out = out.normalized()

		var base := pts[i] + up * (vertical_offset - 0.3)
		var top := pts[i] + up * (vertical_offset + height)

		p_ib.append(base + out * offset)
		p_it.append(top + out * offset)
		p_ot.append(top + out * (offset + thickness))
		p_ob.append(base + out * (offset + thickness))

	var segments := n if closed else n - 1

	for i in range(segments):

		var j := (i + 1) % n

		var ref := (
			p_ib[i] + p_it[i] + p_ot[i] + p_ob[i]
			+ p_ib[j] + p_it[j] + p_ot[j] + p_ob[j]
		) * 0.125

		# داخلي، علوي، خارجي
		_push_quad(tris, norms, p_ib[i], p_it[i], p_it[j], p_ib[j], ref, want_normals)
		_push_quad(tris, norms, p_it[i], p_ot[i], p_ot[j], p_it[j], ref, want_normals)
		_push_quad(tris, norms, p_ot[i], p_ob[i], p_ob[j], p_ot[j], ref, want_normals)

	if not closed:

		var ref_start := (p_ib[0] + p_it[0] + p_ot[0] + p_ob[0] + p_ib[1] + p_it[1] + p_ot[1] + p_ob[1]) * 0.125
		_push_quad(tris, norms, p_ib[0], p_it[0], p_ot[0], p_ob[0], ref_start, want_normals)

		var l := n - 1

		var ref_end := (p_ib[l] + p_it[l] + p_ot[l] + p_ob[l] + p_ib[l - 1] + p_it[l - 1] + p_ot[l - 1] + p_ob[l - 1]) * 0.125
		_push_quad(tris, norms, p_ib[l], p_it[l], p_ot[l], p_ob[l], ref_end, want_normals)


func _push_quad(
	tris: PackedVector3Array,
	norms: PackedVector3Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	ref: Vector3,
	want_normals: bool
) -> void:

	_push_tri(tris, norms, a, b, c, ref, want_normals)
	_push_tri(tris, norms, a, c, d, ref, want_normals)


func _push_tri(
	tris: PackedVector3Array,
	norms: PackedVector3Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ref: Vector3,
	want_normals: bool
) -> void:

	var cross := (b - a).cross(c - a)

	if cross.length_squared() < 0.0000001:
		return

	var outward := cross.normalized()
	var center := (a + b + c) / 3.0

	if outward.dot(center - ref) < 0.0:
		outward = -outward

	# Godot: الوجه الأمامي = اتجاه عقارب الساعة، فالـ cross لازم يعاكس الـ normal الخارجي
	if cross.normalized().dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap

	tris.append(a)
	tris.append(b)
	tris.append(c)

	if want_normals:
		norms.append(outward)
		norms.append(outward)
		norms.append(outward)


func _add_dead_end_wall(cap: Dictionary, wall_faces: PackedVector3Array) -> void:

	var a: Vector3 = cap["a"]
	var b: Vector3 = cap["b"]
	var out: Vector3 = cap["out"]

	var chain := {
		"pts": PackedVector3Array([a, b]),
		"outs": PackedVector3Array([out, out]),
		"ups": PackedVector3Array([Vector3.UP, Vector3.UP]),
		"closed": false
	}

	_build_prism(
		chain,
		wall_offset,
		wall_thickness,
		wall_height,
		wall_vertical_offset,
		false,
		wall_faces,
		PackedVector3Array(),
		false
	)


# =========================================================
# PATCHES / RAMPS: وصل نهاية قطعة ببداية القطعة اللي بعدها
# =========================================================

# يحسب ارتفاع سطح قطعة عند نقطة (x, z). NAN لو ما فيه سطح تحتها
func _height_at(piece: Piece, x: float, z: float) -> float:

	var faces := piece.faces
	var best := -INF
	var found := false

	for t in range(int(faces.size() / 3.0)):

		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]

		if x < minf(a.x, minf(b.x, c.x)) - 0.001 or x > maxf(a.x, maxf(b.x, c.x)) + 0.001:
			continue

		if z < minf(a.z, minf(b.z, c.z)) - 0.001 or z > maxf(a.z, maxf(b.z, c.z)) + 0.001:
			continue

		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)

		if absf(d) < 0.000000001:
			continue

		var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var w3 := 1.0 - w1 - w2

		if w1 < -0.001 or w2 < -0.001 or w3 < -0.001:
			continue

		var y := w1 * a.y + w2 * b.y + w3 * c.y

		if y > best:
			best = y
			found = true

	return best if found else NAN


# رقعة/رامب بين نهاية قطعة وبداية الثانية.
# لو فيه فرق ارتفاع: يبدأ الرامب من سطح القطعة الأوطأ (قبل الوصلة بمسافة) ويطلع تدريجيا لحد حافة الأعلى،
# فما تحس بدرجة. ولو فيه فجوة تتسد بنفس الرامب.
func _build_patch(
	e: Dictionary,
	f: Dictionary,
	faces: PackedVector3Array,
	vis: PackedVector3Array,
	norms: PackedVector3Array,
	wall_faces: PackedVector3Array,
	rail_tris: PackedVector3Array,
	rail_norms: PackedVector3Array
) -> void:

	var low := e
	var high := f

	if (f["center"] as Vector3).y < (e["center"] as Vector3).y:
		low = f
		high = e

	var la: Vector3 = low["a"]
	var lb: Vector3 = low["b"]
	var ha: Vector3 = high["a"]
	var hb: Vector3 = high["b"]

	# نطابق اليسار باليسار واليمين باليمين
	var straight := la.distance_to(ha) + lb.distance_to(hb)
	var crossed := la.distance_to(hb) + lb.distance_to(ha)

	if crossed < straight:
		var tmp := ha
		ha = hb
		hb = tmp

	var rise := (high["center"] as Vector3).y - (low["center"] as Vector3).y
	var run_length := 0.0

	if smooth_steps_with_ramps and rise >= 0.004:
		run_length = clampf(rise * ramp_length_per_meter, ramp_min_length, ramp_max_length)

	var sa := la
	var sb := lb

	if run_length > 0.0:

		var inward: Vector3 = -(low["out"] as Vector3)
		var low_piece := low["piece"] as Piece

		# لو القطعة الأعلى داخلة فوق الأوطأ (تداخل)، الرامب لازم يبدأ قبل بداية الأعلى مش بعدها
		var shift := (ha + hb) * 0.5 - (la + lb) * 0.5
		shift.y = 0.0

		var overlap := maxf(shift.dot(inward), 0.0)

		sa = la + inward * (run_length + overlap)
		sb = lb + inward * (run_length + overlap)

		var ya := _height_at(low_piece, sa.x, sa.z)
		var yb := _height_at(low_piece, sb.x, sb.z)

		sa.y = la.y if is_nan(ya) else ya
		sb.y = lb.y if is_nan(yb) else yb

		# الرامب يطلع للأعلى فقط، ما ينزل تحت سطح الأعلى
		sa.y = minf(sa.y, ha.y)
		sb.y = minf(sb.y, hb.y)

	# سطح الرامب (كوليدر)
	faces.append(sa)
	faces.append(sb)
	faces.append(hb)
	faces.append(sa)
	faces.append(hb)
	faces.append(ha)

	if ramp_visible:

		var center := (sa + sb + ha + hb) * 0.25
		var below := center - Vector3.UP

		_push_tri(vis, norms, sa, sb, hb, below, true)
		_push_tri(vis, norms, sa, hb, ha, below, true)

	# جدران جانبي الرقعة (بس لو فيه فجوة فعلية)
	var gap := _flat_distance(low["center"], high["center"])

	if gap <= 0.03:
		return

	var mid_low := (la + lb) * 0.5
	var out_a := la - mid_low
	out_a.y = 0.0

	if out_a.length_squared() < 0.000001:
		return

	out_a = out_a.normalized()

	var ups := PackedVector3Array([Vector3.UP, Vector3.UP])

	var chain_a := {
		"pts": PackedVector3Array([la, ha]),
		"outs": PackedVector3Array([out_a, out_a]),
		"ups": ups,
		"closed": false
	}

	var chain_b := {
		"pts": PackedVector3Array([lb, hb]),
		"outs": PackedVector3Array([-out_a, -out_a]),
		"ups": ups,
		"closed": false
	}

	var wall_ok := [true, true]

	if outer_walls_only:
		wall_ok[0] = not _has_road_beyond(la, out_a) and not _has_road_beyond(ha, out_a)
		wall_ok[1] = not _has_road_beyond(lb, -out_a) and not _has_road_beyond(hb, -out_a)

	var patch_chains := [chain_a, chain_b]

	for i in range(2):
		if wall_ok[i]:
			_add_chain_walls(_extend_chain(patch_chains[i] as Dictionary), wall_faces, rail_tris, rail_norms)


func _flat_copy(src: Material) -> Material:

	if src != null:

		var copy := src.duplicate()

		# الرقعة بدون UV، فنشيل التكستشر ونخلي اللون فقط
		if copy is BaseMaterial3D:
			(copy as BaseMaterial3D).albedo_texture = null

		return copy as Material

	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(0.45, 0.45, 0.5)

	return fallback


# =========================================================
# NODE CREATION
# =========================================================

# =========================================================
# ROAD INDEX: شبكة بحث سريعة لكل مثلثات الطريق (الأسطح المواجهة لفوق بس)
# =========================================================

func _tri_height(tri: PackedVector3Array, x: float, z: float) -> float:

	var a := tri[0]
	var b := tri[1]
	var c := tri[2]

	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)

	if absf(d) < 0.000000001:
		return NAN

	var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
	var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
	var w3 := 1.0 - w1 - w2

	if w1 < -0.001 or w2 < -0.001 or w3 < -0.001:
		return NAN

	return w1 * a.y + w2 * b.y + w3 * c.y


func _build_road_index(pieces: Array) -> void:

	_grid.clear()
	_grid_tris.clear()

	for p in pieces:

		var piece := p as Piece
		var faces := piece.faces

		for t in range(int(faces.size() / 3.0)):

			var a := faces[t * 3]
			var b := faces[t * 3 + 1]
			var c := faces[t * 3 + 2]

			var n := (b - a).cross(c - a)

			if n.length_squared() < 0.000001:
				continue

			var ny := n.normalized().y

			if piece.flip:
				ny = -ny

			# الأسطح المواجهة لفوق بس (بدون الدرجات العمودية وبدون أسفل المجسم)
			if ny < min_up_normal:
				continue

			var index := _grid_tris.size()
			_grid_tris.append(PackedVector3Array([a, b, c]))

			var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / GRID_CELL))
			var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / GRID_CELL))
			var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / GRID_CELL))
			var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / GRID_CELL))

			for cx in range(x0, x1 + 1):
				for cz in range(z0, z1 + 1):

					var key := Vector2i(cx, cz)

					if not _grid.has(key):
						_grid[key] = []

					(_grid[key] as Array).append(index)


# ارتفاع أقرب سطح طريق لارتفاع y_ref عند (x, z) ضمن tol. NAN لو مفيش
func _surface_height_near(x: float, z: float, y_ref: float, tol: float) -> float:

	var key := Vector2i(int(floor(x / GRID_CELL)), int(floor(z / GRID_CELL)))

	if not _grid.has(key):
		return NAN

	var best := NAN
	var best_d := tol + 0.0001

	for index in _grid[key]:

		var y := _tri_height(_grid_tris[index], x, z)

		if is_nan(y):
			continue

		var d := absf(y - y_ref)

		if d < best_d:
			best_d = d
			best = y

	return best


# هل فيه طريق وراء النقطة p في اتجاه out (يعني الحافة دي مش أقصى الطريق)
# - قريب من الحافة (داخل seam_gap): أي طريق لحد max_bridge_step فرق ارتفاع = درجة/وصلة مش حافة خارجية
# - أبعد: لازم نفس الارتفاع تقريبا (outer_height_tolerance)
# - لو الحافة بتواجه فجوة صغيرة محاطة بالطريق (علامات/جزيرة): برضه مش حافة خارجية
func _has_road_beyond(p: Vector3, out: Vector3) -> bool:

	var flat := Vector3(out.x, 0.0, out.z)

	if flat.length_squared() < 0.000001:
		return false

	flat = flat.normalized()

	var near_limit := maxf(seam_gap, outer_probe_step)
	var near_tolerance := outer_height_tolerance

	if smooth_residual_steps:
		near_tolerance = maxf(outer_height_tolerance, max_bridge_step)

	var d := outer_probe_step

	while d <= outer_probe_distance + 0.0001:

		var q := p + flat * d
		var tol := outer_height_tolerance

		if d <= near_limit + 0.0001:
			tol = near_tolerance

		if not is_nan(_surface_height_near(q.x, q.z, p.y, tol)):
			return true

		d += outer_probe_step

	return _faces_small_hole(p, flat)


# الحافة بتواجه فجوة صغيرة محاطة بالطريق؟ نطلق أشعة في النصف الأمامي، ولو أغلبها يلاقي طريق قريب = فجوة مش خارج
func _faces_small_hole(p: Vector3, flat: Vector3) -> bool:

	if outer_hole_max_size <= 0.0:
		return false

	var start := p + flat * maxf(outer_probe_step, 0.2)
	var angles: Array[float] = [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0]
	var allowed_misses := 2
	var misses := 0
	var ray_step := 0.6

	for ang in angles:

		var dir := flat.rotated(Vector3.UP, deg_to_rad(ang))
		var hit := false
		var d := ray_step

		while d <= outer_hole_max_size + 0.0001:

			var q := start + dir * d

			if not is_nan(_surface_height_near(q.x, q.z, p.y, outer_height_tolerance)):
				hit = true
				break

			d += ray_step

		if not hit:
			misses += 1

			if misses > allowed_misses:
				return false

	return true


# =========================================================
# RESIDUAL STEPS: رامب على أي درجة باقية، مستقل عن اكتشاف الوصلات
# =========================================================

func _build_residual_ramps(
	pieces: Array,
	patched_caps: Array,
	faces: PackedVector3Array,
	vis: PackedVector3Array,
	norms: PackedVector3Array
) -> Dictionary:

	var count := 0
	var max_step := 0.0

	for p in pieces:

		var piece := p as Piece

		for edge in piece.edges:

			var a: Vector3 = edge[0]
			var b: Vector3 = edge[1]
			var out: Vector3 = edge[2]

			var res := _ramp_along_edge(a, b, out, patched_caps, faces, vis, norms)

			count += int(res["count"])
			max_step = maxf(max_step, float(res["max_step"]))

	return {"count": count, "max_step": max_step}


func _near_patched_cap(a: Vector3, b: Vector3, caps: Array) -> bool:

	var mid := (a + b) * 0.5

	for c in caps:

		var seg: Array = c
		var s0: Vector3 = seg[0]
		var s1: Vector3 = seg[1]
		var closest := Geometry3D.get_closest_point_to_segment(mid, s0, s1)

		if closest.distance_to(mid) < 0.05:
			return true

	return false


# لكل نقطة على الحافة: يدوّر على طريق أوطى قدامها (داخل seam_gap) ويحدد نقطة نهاية الرامب فوق سطحه
func _ramp_foot(top: Vector3, out: Vector3) -> Dictionary:

	var none := {"ok": false}

	var flat := Vector3(out.x, 0.0, out.z)

	if flat.length_squared() < 0.000001:
		return none

	flat = flat.normalized()

	var hit_d := -1.0
	var hit_y := 0.0
	var limit := maxf(seam_gap, 0.2)
	var d := 0.05

	while d <= limit + 0.0001:

		var q := top + flat * d
		var y := _surface_height_near(q.x, q.z, top.y, max_bridge_step)

		if not is_nan(y):
			hit_d = d
			hit_y = y
			break

		d += 0.1

	if hit_d < 0.0:
		return none

	var step := top.y - hit_y

	# الجار أعلى منا (هو اللي يعمل الرامب) أو مفيش درجة أو الدرجة كبيرة (نطة/سقوط مقصود)
	if step < residual_step_min or step > max_bridge_step:
		return none

	var run := clampf(step * ramp_length_per_meter, ramp_min_length, ramp_max_length)

	for factor in [1.0, 0.5, 0.25]:

		var total: float = hit_d + run * float(factor)
		var f := top + flat * total
		var fy := _surface_height_near(f.x, f.z, hit_y, 0.75)

		if not is_nan(fy):
			f.y = minf(fy, top.y)
			return {"ok": true, "foot": f, "step": step}

	# ما لقينا سطح بعيد: الرامب يوصل لأول سطح لقيناه
	var g := top + flat * hit_d
	g.y = minf(hit_y, top.y)

	return {"ok": true, "foot": g, "step": step}


func _ramp_along_edge(
	a: Vector3,
	b: Vector3,
	out: Vector3,
	patched_caps: Array,
	faces: PackedVector3Array,
	vis: PackedVector3Array,
	norms: PackedVector3Array
) -> Dictionary:

	var result := {"count": 0, "max_step": 0.0}

	var flat_len := _flat_distance(a, b)

	if flat_len < 0.05:
		return result

	var segs := clampi(ceili(flat_len / EDGE_RAMP_SAMPLE), 1, 64)

	var tops: Array[Vector3] = []
	var feet: Array[Dictionary] = []

	for i in range(segs + 1):
		var top := a.lerp(b, float(i) / float(segs))
		tops.append(top)
		feet.append(_ramp_foot(top, out))

	var vis_state := -1

	for i in range(segs):

		var fa: Dictionary = feet[i]
		var fb: Dictionary = feet[i + 1]

		if not bool(fa["ok"]) or not bool(fb["ok"]):
			continue

		var t0: Vector3 = tops[i]
		var t1: Vector3 = tops[i + 1]
		var f0: Vector3 = fa["foot"]
		var f1: Vector3 = fb["foot"]

		faces.append(t0)
		faces.append(f0)
		faces.append(f1)
		faces.append(t0)
		faces.append(f1)
		faces.append(t1)

		result["count"] = int(result["count"]) + 1
		result["max_step"] = maxf(float(result["max_step"]), maxf(float(fa["step"]), float(fb["step"])))

		if not ramp_visible:
			continue

		# عند الوصلات اللي لها رقعة جاهزة: كوليدر بس، بدون شكل مكرر
		if vis_state == -1:
			vis_state = 0 if _near_patched_cap(a, b, patched_caps) else 1

		if vis_state == 1:
			var below := (t0 + t1 + f0 + f1) * 0.25 - Vector3.UP
			_push_tri(vis, norms, t0, f0, f1, below, true)
			_push_tri(vis, norms, t0, f1, t1, below, true)

	return result


# =========================================================
# OUTER WALLS: يحتفظ بالحواف الخارجية بس، ويشيل المكرر
# =========================================================

func _register_segment(a: Vector3, b: Vector3) -> void:

	var index := _wall_segs.size()
	_wall_segs.append([a, b])

	var m := duplicate_distance

	var x0 := int(floor((minf(a.x, b.x) - m) / GRID_CELL))
	var x1 := int(floor((maxf(a.x, b.x) + m) / GRID_CELL))
	var z0 := int(floor((minf(a.z, b.z) - m) / GRID_CELL))
	var z1 := int(floor((maxf(a.z, b.z) + m) / GRID_CELL))

	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):

			var key := Vector2i(cx, cz)

			if not _wall_grid.has(key):
				_wall_grid[key] = []

			(_wall_grid[key] as Array).append(index)


func _register_wall_part(part: Dictionary) -> void:

	var pts: PackedVector3Array = part["pts"]

	for i in range(pts.size() - 1):
		_register_segment(pts[i], pts[i + 1])

	if part["closed"] and pts.size() > 2:
		_register_segment(pts[pts.size() - 1], pts[0])


func _near_registered_wall(p: Vector3) -> bool:

	var key := Vector2i(int(floor(p.x / GRID_CELL)), int(floor(p.z / GRID_CELL)))

	if not _wall_grid.has(key):
		return false

	var p2 := Vector2(p.x, p.z)

	for index in _wall_grid[key]:

		var seg: Array = _wall_segs[index]
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]

		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)

		var closest := Geometry2D.get_closest_point_to_segment(p2, a2, b2)

		if closest.distance_to(p2) > duplicate_distance:
			continue

		var seg_len := a2.distance_to(b2)
		var t := 0.0

		if seg_len > 0.0001:
			t = a2.distance_to(closest) / seg_len

		if absf(lerpf(a.y, b.y, t) - p.y) <= outer_height_tolerance:
			return true

	return false


func _is_duplicate_edge(a: Vector3, b: Vector3) -> bool:

	for t in [0.25, 0.5, 0.75]:
		if not _near_registered_wall(a.lerp(b, t)):
			return false

	return true


func _make_part(chain: Dictionary, run: Array[int]) -> Dictionary:

	var pts: PackedVector3Array = chain["pts"]
	var outs: PackedVector3Array = chain["outs"]
	var ups: PackedVector3Array = chain["ups"]
	var n := pts.size()

	var np := PackedVector3Array()
	var no := PackedVector3Array()
	var nu := PackedVector3Array()

	for i in range(run.size()):

		var idx: int = run[i]

		if i == 0:
			np.append(pts[idx])
			no.append(outs[idx])
			nu.append(ups[idx])

		var nxt := (idx + 1) % n

		np.append(pts[nxt])
		no.append(outs[nxt])
		nu.append(ups[nxt])

	var total := 0.0

	for i in range(np.size() - 1):
		total += np[i].distance_to(np[i + 1])

	if np.size() < 2 or total < min_chain_length:
		return {}

	return {"pts": np, "outs": no, "ups": nu, "closed": false}


# يقسم السلسلة لأجزاء، ويرجّع بس الأجزاء اللي على أقصى الطريق
func _outer_parts(chain: Dictionary) -> Array:

	if not outer_walls_only and not skip_duplicate_walls:
		return [chain]

	var pts: PackedVector3Array = chain["pts"]
	var outs: PackedVector3Array = chain["outs"]
	var closed: bool = chain["closed"]
	var n := pts.size()

	if n < 2:
		return []

	var edge_count := n if closed else n - 1
	var flags: Array[bool] = []

	for i in range(edge_count):

		var j := (i + 1) % n
		var a := pts[i]
		var b := pts[j]

		var dir := b - a
		dir.y = 0.0

		if dir.length_squared() < 0.00000001:
			flags.append(true)
			continue

		dir = dir.normalized()

		var out := Vector3(-dir.z, 0.0, dir.x)

		if out.dot(outs[i] + outs[j]) < 0.0:
			out = -out

		var ok := true

		if outer_walls_only:
			for t in [0.25, 0.5, 0.75]:
				if _has_road_beyond(a.lerp(b, t), out):
					ok = false
					break

		if ok and skip_duplicate_walls and _is_duplicate_edge(a, b):
			ok = false

		flags.append(ok)

	var any_true := false
	var all_true := true

	for f in flags:
		if f:
			any_true = true
		else:
			all_true = false

	if all_true:
		return [chain]

	if not any_true:
		return []

	var order: Array[int] = []

	if closed:
		var start := flags.find(false)

		for k in range(1, edge_count + 1):
			order.append((start + k) % edge_count)
	else:
		for i in range(edge_count):
			order.append(i)

	var parts: Array = []
	var run: Array[int] = []

	for e in order:

		if flags[e]:
			run.append(e)
			continue

		if not run.is_empty():
			var part := _make_part(chain, run)

			if not part.is_empty():
				parts.append(part)

			run = []

	if not run.is_empty():
		var last_part := _make_part(chain, run)

		if not last_part.is_empty():
			parts.append(last_part)

	return parts


# =========================================================
# SOFTEN RISERS: الدرجات العمودية في الكوليدر تتحول لطلعة/نزلة ناعمة فوق السطح الأوطى
# =========================================================

func _soften_risers(piece: Piece) -> PackedVector3Array:

	var src := piece.faces
	var result := PackedVector3Array()

	for t in range(int(src.size() / 3.0)):

		var a := src[t * 3]
		var b := src[t * 3 + 1]
		var c := src[t * 3 + 2]

		var cross := (b - a).cross(c - a)

		if cross.length_squared() < 0.000000001:
			continue

		var normal := cross.normalized()

		var miny := minf(a.y, minf(b.y, c.y))
		var maxy := maxf(a.y, maxf(b.y, c.y))
		var h := maxy - miny

		var side := Vector3(normal.x, 0.0, normal.z)

		# مش درجة عمودية، أو صغيرة/كبيرة جدا: نتركها كما هي
		if absf(normal.y) >= 0.5 or h < 0.01 or h > max_bridge_step or side.length_squared() < 0.000001:
			result.append(a)
			result.append(b)
			result.append(c)
			continue

		side = side.normalized()

		# أي جهة من الدرجة فيها السطح الأوطى؟
		var center := (a + b + c) / 3.0
		var pos := center + side * 0.2
		var neg := center - side * 0.2

		var hp := _surface_height_near(pos.x, pos.z, miny, h)
		var hn := _surface_height_near(neg.x, neg.z, miny, h)

		var dp := INF if is_nan(hp) else absf(hp - miny)
		var dn := INF if is_nan(hn) else absf(hn - miny)

		if minf(dp, dn) > h * 0.5 + 0.02:
			result.append(a)
			result.append(b)
			result.append(c)
			continue

		var dir := side if dp <= dn else -side

		var run := clampf(h * ramp_length_per_meter, ramp_min_length, ramp_max_length)
		var mid_y := (miny + maxy) * 0.5
		var verts: Array[Vector3] = [a, b, c]

		for i in range(3):

			var v := verts[i]

			if v.y >= mid_y:
				continue

			# نزحزح النقطة السفلية بعيد عن الدرجة فوق السطح الأوطى، فتتحول الدرجة لنزلة
			for factor in [1.0, 0.5, 0.25]:

				var q: Vector3 = v + dir * run * float(factor)
				var yh := _surface_height_near(q.x, q.z, miny, h + 0.1)

				if not is_nan(yh):
					q.y = minf(yh, maxy)
					verts[i] = q
					break

		result.append(verts[0])
		result.append(verts[1])
		result.append(verts[2])

	return result


func _add_body(
	parent: Node3D,
	body_name: String,
	faces: PackedVector3Array,
	layer: int,
	mask: int
) -> StaticBody3D:

	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = mask

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)

	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = shape

	body.add_child(collision)
	parent.add_child(body)

	return body


func _add_mesh(
	parent: Node3D,
	mesh_name: String,
	tris: PackedVector3Array,
	norms: PackedVector3Array,
	material: Material
) -> void:

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	arrays[Mesh.ARRAY_NORMAL] = norms

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh

	if material != null:
		instance.material_override = material

	parent.add_child(instance)


func _add_jump_marker(parent: Node3D, index: int, e: Dictionary, f: Dictionary, joint: Dictionary) -> void:

	var marker := Marker3D.new()
	marker.name = "JumpLip_%d" % index

	parent.add_child(marker)

	marker.global_position = e["center"]

	var landing: Vector3 = f["center"]

	marker.set_meta("gap", joint["gap"])
	marker.set_meta("height_difference", joint["dy"])
	marker.set_meta("landing_position", landing)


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


# =========================================================
# CLEAR
# =========================================================

func _is_generated_node(node: Node) -> bool:

	if node.has_meta(META_GENERATED):
		return true

	var node_name := str(node.name)

	return node_name.begins_with("_SMART_TRACK_GENERATED") \
		or node_name.begins_with("_AUTO_TRACK_GENERATED")


func _collect_generated(node: Node, result: Array[Node]) -> void:

	for child in node.get_children():

		if _is_generated_node(child):
			result.append(child)
		else:
			_collect_generated(child, result)


func _clear_generated() -> void:

	# 1) نحذف أي عقدة مولّدة (حتى لو اتغير اسمها أو اتكررت أو كانت جوه عقدة ثانية)
	var to_remove: Array[Node] = []
	_collect_generated(self, to_remove)

	for old in to_remove:

		if not is_instance_valid(old):
			continue

		var old_parent := old.get_parent()

		if old_parent != null:
			old_parent.remove_child(old)

		old.free()

	# 2) نرجّع ارتفاعات القطع اللي اتحركت بالتسوية، عشان التوليد الجديد يبدأ من الوضع الأصلي
	var restored := 0

	if road_root != null and is_instance_valid(road_root):
		restored = _restore_recursive(road_root)

	if show_report:
		print("SMART TRACK: cleared ", to_remove.size(), " generated group(s), restored ", restored, " road sections to original height.")


# =========================================================
# REPORT
# =========================================================

func _print_report(pieces: Array, joints: Array, moved: int, stats: Dictionary) -> void:

	var counts := {"SEAM": 0, "SLOPE": 0, "DROP": 0, "JUMP": 0}

	for j in joints:
		counts[(j as Dictionary)["type"]] += 1

	print("")
	print("================================")
	print("SMART TRACK GENERATOR")
	print("================================")
	print("Road pieces: ", pieces.size())
	print("Road colliders: ", stats["road_colliders"])
	print("Side chains (walls/rails): ", stats["wall_chains"])
	print("Joints: SEAM=", counts["SEAM"], "  SLOPE=", counts["SLOPE"], "  DROP=", counts["DROP"], "  JUMP=", counts["JUMP"])
	print("Gap patches: ", stats["patches"])
	print("Wall gap closures: ", stats["wall_closures"], "   Centerline points: ", stats["centerline_points"])
	print("Residual step ramps: ", stats["edge_ramps"], "   largest step smoothed: %.3f m" % float(stats["max_step"]))
	print("Leveled sections: ", moved)

	for j in joints:

		var joint := j as Dictionary
		var e: Dictionary = joint["e"]
		var f: Dictionary = joint["f"]

		var note := ""

		if (e["piece"] as Piece).unit == (f["piece"] as Piece).unit:
			note = "   (نفس العقدة: ما تتحرك، يتغطى بالرامب)"

		print("  [%s] %s -> %s   gap=%.2f m   height=%.2f m%s" % [
			joint["type"],
			str((e["piece"] as Piece).mesh.name),
			str((f["piece"] as Piece).mesh.name),
			float(joint["gap"]),
			float(joint["dy"]),
			note
		])

	var free_ends := 0
	var joined := {}

	for j in joints:
		joined[((j as Dictionary)["e"] as Dictionary)["uid"]] = true
		joined[((j as Dictionary)["f"] as Dictionary)["uid"]] = true

	for p in pieces:
		for c in (p as Piece).caps:
			if not joined.has((c as Dictionary)["uid"]):
				free_ends += 1

	print("Free road ends (nothing continues them): ", free_ends)
	print("Generation finished.")
	print("================================")
