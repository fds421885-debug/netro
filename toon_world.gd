extends Node

# حط السكربت على Node في المشهد الرئيسي (مثلا ToonWorld).
# بيحوّل ماتيريال المجسمات لتظليل كوميكس (ظل بخطوط hatching مثبتة على المجسم).
# - targets: اسحب أي Node تبيه يتأثر (يشمل كل المجسمات اللي جواه)
# - apply_to_all: كل المجسمات في اللعبة
# - exclude_group: أي شيء في هذا الـ Group ما يتأثر
# - verbose: يطبع في Output كل مجسم اتحوّل أو اتخطى وليش (مفيد لو جزء من الجسم ما اتأثر)

@export var targets: Array[Node] = []
@export var apply_to_all := false
@export var shader: Shader                      # فاضي = يتلقط من res://toon_halftone.gdshader
@export var exclude_group := "no_toon"
@export var apply_to_new_nodes := true
@export var verbose := true

@export_group("Light")
@export_range(0.05, 0.95) var lit_threshold := 0.5     # 0.5 = الخطوط بس على الجهة المعاكسة للضوء وفي الظلال المرمية
@export_range(0.0, 1.0) var shadow_level := 0.6
@export_range(-0.5, 0.5) var shade_offset := 0.0

@export_group("Hatching")
@export var ink_tint := Color(0.30, 0.22, 0.55)
@export_range(0.0, 1.0) var ink_strength := 0.7
@export var hatch_spacing := 0.12                     # المسافة بين الخطوط بالمتر
@export_range(0.05, 0.9) var hatch_max_width := 0.45
@export_range(0.0, 1.0) var cross_start := 0.7
@export_range(0.0, 0.3) var wobble := 0.08
@export var boil_fps := 8.0

@export_group("Rim")
@export var rim_color := Color(1.0, 0.85, 0.9)
@export_range(0.0, 1.0) var rim_amount := 0.3
@export_range(0.05, 0.6) var rim_width := 0.22

@export_group("Misc")
@export var live_update := false                # شغّله وانت بتظبط القيم بس

var _cache := {}
var _mats: Array[ShaderMaterial] = []


func _ready() -> void:
	if shader == null and ResourceLoader.exists("res://toon_halftone.gdshader"):
		shader = load("res://toon_halftone.gdshader")
	if shader == null:
		push_warning("toon_world: حط toon_halftone.gdshader في res:// أو اسحبه في خانة shader")
		return

	if apply_to_all:
		_apply(get_tree().root)
	else:
		if targets.is_empty():
			push_warning("toon_world: قائمة targets فاضية. اسحب فيها الأشياء اللي تبيها تتأثر أو شغّل apply_to_all")
		for t in targets:
			if t != null:
				_apply(t)

	if apply_to_new_nodes:
		get_tree().node_added.connect(_on_node_added)


func _process(_delta: float) -> void:
	if live_update:
		for m in _mats:
			_push(m)


func _apply(n: Node) -> void:
	_try(n)
	for c in n.get_children():
		_apply(c)


func _on_node_added(n: Node) -> void:
	_try.call_deferred(n)


func _is_targeted(n: Node) -> bool:
	if apply_to_all:
		return true
	for t in targets:
		if t != null and (t == n or t.is_ancestor_of(n)):
			return true
	return false


func _try(n: Node) -> void:
	if not is_instance_valid(n) or not (n is MeshInstance3D):
		return
	if n.is_in_group(exclude_group) or not _is_targeted(n):
		return
	var mi := n as MeshInstance3D
	if mi.mesh == null:
		_log("%s: بدون mesh" % mi.name)
		return

	# ماتيريال override يغطي كل الأسطح، فلازم نحوّله هو
	if mi.material_override != null:
		var co := _convert(mi.material_override, str(mi.name) + " (override)")
		if co != null:
			mi.material_override = co
		return

	for i in mi.mesh.get_surface_count():
		var orig: Material = mi.get_surface_override_material(i)
		if orig == null:
			orig = mi.mesh.surface_get_material(i)
		var conv := _convert(orig, "%s [سطح %d]" % [mi.name, i])
		if conv != null:
			mi.set_surface_override_material(i, conv)


# يرجع ShaderMaterial جديد، أو null لو لازم نتخطى
func _convert(orig: Material, label: String) -> ShaderMaterial:
	if orig is ShaderMaterial:
		if (orig as ShaderMaterial).shader != shader:
			_log("%s: عنده شيدر خاص، تم التخطي" % label)
		return null
	if orig is BaseMaterial3D:
		var b := orig as BaseMaterial3D
		if b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			_log("%s: unshaded، تم التخطي" % label)
			return null
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			_log("%s: شفاف، تم التخطي" % label)
			return null
	_log("%s: تم التحويل" % label)
	return _toon_for(orig)


func _log(s: String) -> void:
	if verbose:
		print("toon_world: ", s)


func _toon_for(orig: Material) -> ShaderMaterial:
	if _cache.has(orig):
		return _cache[orig]

	var sm := ShaderMaterial.new()
	sm.shader = shader

	if orig is BaseMaterial3D:
		var b := orig as BaseMaterial3D
		sm.set_shader_parameter("albedo", b.albedo_color)
		if b.albedo_texture != null:
			sm.set_shader_parameter("albedo_tex", b.albedo_texture)
			sm.set_shader_parameter("use_texture", true)
		sm.set_shader_parameter("use_vertex_color", b.vertex_color_use_as_albedo)
		sm.set_shader_parameter("uv_scale", b.uv1_scale)
		sm.set_shader_parameter("uv_offset", b.uv1_offset)
		if b.emission_enabled:
			sm.set_shader_parameter("emission", b.emission)
			sm.set_shader_parameter("emission_energy", b.emission_energy_multiplier)
	else:
		sm.set_shader_parameter("albedo", Color(0.8, 0.8, 0.8))

	_push(sm)
	_mats.append(sm)
	_cache[orig] = sm
	return sm


func _push(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("lit_threshold", lit_threshold)
	sm.set_shader_parameter("shadow_level", shadow_level)
	sm.set_shader_parameter("shade_offset", shade_offset)
	sm.set_shader_parameter("ink_tint", ink_tint)
	sm.set_shader_parameter("ink_strength", ink_strength)
	sm.set_shader_parameter("hatch_spacing", hatch_spacing)
	sm.set_shader_parameter("hatch_max_width", hatch_max_width)
	sm.set_shader_parameter("cross_start", cross_start)
	sm.set_shader_parameter("wobble", wobble)
	sm.set_shader_parameter("boil_fps", boil_fps)
	sm.set_shader_parameter("rim_color", rim_color)
	sm.set_shader_parameter("rim_amount", rim_amount)
	sm.set_shader_parameter("rim_width", rim_width)
