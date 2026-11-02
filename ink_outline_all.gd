extends Node

# حط السكربت ده على أي Node في المشهد الرئيسي (مثلا Node اسمه InkOutline).
# بيحط خط الحبر الأسود على كل MeshInstance3D في اللعبة، حتى اللي بيتضاف بعدين.
# لو في شيء ما عايزله خط (الأرض مثلا): ضيفه في Group اسمه no_outline.
# الدخان ليه خط لوحده داخل drift_smoke.gd.

@export var shader: Shader                       # اسحب ink_outline.gdshader هنا (أو خليه في res:// وهيتلقط لوحده)
@export var line_color := Color(0.05, 0.05, 0.08)
@export var thickness := 0.03
@export var wobble := 0.15
@export var boil_fps := 8.0
@export var distance_scale := 0.5
@export var smooth_amount := 0.5
@export var exclude_group := "no_outline"
@export var apply_to_new_nodes := true

var _mat: ShaderMaterial


func _ready() -> void:
	if shader == null and ResourceLoader.exists("res://ink_outline.gdshader"):
		shader = load("res://ink_outline.gdshader")
	if shader == null:
		push_warning("ink_outline_all: حط ink_outline.gdshader في res:// أو اسحبه في خانة shader")
		return

	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("line_color", line_color)
	_mat.set_shader_parameter("thickness", thickness)
	_mat.set_shader_parameter("wobble", wobble)
	_mat.set_shader_parameter("boil_fps", boil_fps)
	_mat.set_shader_parameter("distance_scale", distance_scale)
	_mat.set_shader_parameter("smooth_amount", smooth_amount)

	_apply(get_tree().root)
	if apply_to_new_nodes:
		get_tree().node_added.connect(_on_node_added)


func _apply(n: Node) -> void:
	_try(n)
	for c in n.get_children():
		_apply(c)


func _try(n: Node) -> void:
	if n is MeshInstance3D and not n.is_in_group(exclude_group):
		var mi := n as MeshInstance3D
		if mi.material_overlay == null:
			mi.material_overlay = _mat


func _on_node_added(n: Node) -> void:
	_try(n)
