extends Node

# حط السكربت على Node في المشهد الرئيسي (مثلا InkEdges).
# بيعمل طبقة بوست-بروسيس على الكاميرا: خطوط حبر مرسومة باليد على كل حواف العالم
# + تدريج ألوان يخفف الإضاءة الزايدة + طباعة Spider-Verse (انزياح ألوان وحبيبات).
# ما يحتاج تغيير في أي مجسم. لازم ink_edges.gdshader يكون في res://

@export var camera: Camera3D                    # فاضي = الكاميرا الحالية
@export var shader: Shader                      # فاضي = يتلقط من res://ink_edges.gdshader
@export var enabled := true

@export_group("Ink")
@export var ink_color := Color(0.06, 0.04, 0.11)
@export_range(0.0, 1.0) var ink_opacity := 0.95
@export_range(0.5, 4.0) var line_px := 1.3             # سُمك الخط
@export_range(0.002, 0.3) var edge_threshold := 0.06   # أقل = خطوط أكثر
@export_range(0.0, 5.0) var wobble_px := 1.6
@export_range(0.0, 1.0) var gaps := 0.25
@export_range(0.0, 1.0) var sketch_amount := 0.35
@export var boil_fps := 8.0

@export_group("Shore foam")
@export var shore_foam := true                  # رغوة بيضاء بخط حبر حيث الماء يلامس الجدران (يحتاج water_zone.gd)
@export_range(0.0, 1.5) var shore_height := 0.35
@export var foam_color := Color(0.97, 0.97, 1.0)

@export_group("Color grading")
@export_range(0.3, 1.5) var exposure := 0.85          # أقل = أغمق
@export_range(0.5, 1.8) var saturation := 1.15
@export_range(0.7, 1.6) var gamma_contrast := 1.12
@export var shadow_tint := Color(0.55, 0.45, 0.95)
@export_range(0.0, 1.0) var shadow_tint_amount := 0.45
@export_range(0.05, 1.0) var shadow_range := 0.35

@export_group("Print")
@export_range(0.0, 4.0) var misregister_px := 1.0
@export_range(0.0, 0.2) var grain := 0.03
@export_range(0.0, 1.0) var vignette := 0.25

@export_group("Misc")
@export var live_update := false                # شغّله وانت بتظبط القيم بس

var _mat: ShaderMaterial
var _quad: MeshInstance3D
var _water_t := 0.0


func _ready() -> void:
	if shader == null and ResourceLoader.exists("res://ink_edges.gdshader"):
		shader = load("res://ink_edges.gdshader")
	if shader == null:
		push_warning("ink_edges: حط ink_edges.gdshader في res:// أو اسحبه في خانة shader")
		return
	if camera == null:
		await get_tree().process_frame   # ننتظر فريم لين تتحدد الكاميرا الحالية
		camera = get_viewport().get_camera_3d()
	if camera == null:
		push_warning("ink_edges: ما لقيت Camera3D. اسحبها في خانة camera")
		return

	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.render_priority = 127   # آخر شيء يترسم (بعد الدخان وغيره)
	_push()

	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	_quad = MeshInstance3D.new()
	_quad.name = "InkEdgesQuad"
	_quad.mesh = q
	_quad.material_override = _mat
	_quad.extra_cull_margin = 16384.0
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visible = enabled
	# لازم قبل add_child عشان ink_outline_all و toon_world ما يلمسوه
	_quad.add_to_group("no_outline")
	_quad.add_to_group("no_toon")
	camera.add_child(_quad)


func _process(_delta: float) -> void:
	if _quad == null:
		return
	_quad.visible = enabled
	_water_t -= _delta
	if _water_t <= 0.0:
		_water_t = 0.5
		_sync_water()
	if live_update:
		_push()


func _sync_water() -> void:
	var level := -100000.0
	if shore_foam:
		var wz := get_tree().get_first_node_in_group("water_zone")
		if wz != null and wz.get("water_level") != null:
			level = float(wz.get("water_level"))
	_mat.set_shader_parameter("water_level", level)
	_mat.set_shader_parameter("shore_height", shore_height)
	_mat.set_shader_parameter("foam_color", foam_color)


func _push() -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_mat.set_shader_parameter("compat_depth", compat)
	_mat.set_shader_parameter("ink_color", ink_color)
	_mat.set_shader_parameter("ink_opacity", ink_opacity)
	_mat.set_shader_parameter("line_px", line_px)
	_mat.set_shader_parameter("edge_threshold", edge_threshold)
	_mat.set_shader_parameter("wobble_px", wobble_px)
	_mat.set_shader_parameter("gaps", gaps)
	_mat.set_shader_parameter("sketch_amount", sketch_amount)
	_mat.set_shader_parameter("boil_fps", boil_fps)
	_mat.set_shader_parameter("exposure", exposure)
	_mat.set_shader_parameter("saturation", saturation)
	_mat.set_shader_parameter("gamma_contrast", gamma_contrast)
	_mat.set_shader_parameter("shadow_tint", shadow_tint)
	_mat.set_shader_parameter("shadow_tint_amount", shadow_tint_amount)
	_mat.set_shader_parameter("shadow_range", shadow_range)
	_mat.set_shader_parameter("misregister_px", misregister_px)
	_mat.set_shader_parameter("grain", grain)
	_mat.set_shader_parameter("vignette", vignette)
