extends Node3D

# مصفوفة عامة تظهر في المفتش (Inspector) لتضع فيها المجسمات بنفسك
@export var track_meshes: Array[MeshInstance3D] = []

func _ready() -> void:
	if track_meshes.is_empty():
		print("⚠️ تنبيه: لم تقم بإضافة أي مجسمات في قائمة track_meshes داخل الـ Inspector!")
		return
		
	# المرور على كل مجسم قمت أنت بتحديده وتوليد الكوليدر له
	for mesh in track_meshes:
		if mesh != null:
			# توليد كوليدر دقيق ومطابق للمجسم 100%
			mesh.create_trimesh_collision()
			
	print("✅ تم توليد الكوليدر بنجاح للمجسمات المحددة يدوياً!")
