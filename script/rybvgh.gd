
@tool
extends Node3D

# =========================================================
# SMART TRACK GENERATOR
# Godot 4.7
# Road Collision + Side Barriers (safe defaults for the rybvgh main map)
# Auto leveling is OFF by default to preserve intentional ramps and banked turns.
# =========================================================

const GENERATED_NAME := "_SMART_TRACK_GENERATED"


# =========================================================
# 01 - ROAD SOURCE
# =========================================================

@export_group("01 - ROAD SOURCE")

@export var road_root: Node3D


# =========================================================
# 02 - GENERATION
# =========================================================

@export_group("02 - GENERATION")

@export var generate_now: bool = false:
	set(value):
		if value:
			call_deferred("_generate_track")
		generate_now = false


@export var clear_generated: bool = false:
	set(value):
		if value:
			call_deferred("_clear_generated")
		clear_generated = false


# =========================================================
# 03 - AUTO ROAD LEVELING
# =========================================================

@export_group("03 - AUTO ROAD LEVELING")

@export var enable_auto_leveling: bool = false

@export var max_join_distance: float = 4.0

@export_range(5, 150, 5)
var leveling_iterations: int = 80

@export var max_vertical_correction: float = 5.0

@export var keep_first_segment_fixed: bool = true

@export_range(0.05, 0.4, 0.01)
var endpoint_detection_ratio: float = 0.12


# =========================================================
# 04 - ROAD COLLISION
# =========================================================

@export_group("04 - ROAD COLLISION")

@export var create_road_collision: bool = true

@export_range(1, 32, 1)
var road_collision_layer: int = 1


# =========================================================
# 05 - INVISIBLE SIDE WALLS
# =========================================================

@export_group("05 - INVISIBLE SIDE WALLS")

@export var create_side_walls: bool = true

@export var wall_height: float = 1.5

@export var wall_thickness: float = 0.5

@export var wall_offset: float = 0.15

@export var wall_vertical_offset: float = 0.0

@export_range(1, 32, 1)
var wall_collision_layer: int = 1

@export_range(1, 32, 1)
var wall_collision_mask: int = 1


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

@export_range(0.1, 0.95, 0.05)
var longitudinal_threshold: float = 0.65

@export_range(0.1, 0.95, 0.05)
var surface_normal_threshold: float = 0.55

@export var segment_overlap: float = 0.2

@export var minimum_segment_length: float = 0.04

@export var vertex_precision: float = 0.0001


# =========================================================
# 08 - DEBUG
# =========================================================

@export_group("08 - DEBUG")

@export var show_report: bool = true


# =========================================================
# MAIN GENERATOR
# =========================================================

func _generate_track() -> void:

	if road_root == null:
		push_error("SMART TRACK: Assign Road Root!")
		return

	if not is_instance_valid(road_root):
		return

	# 1. Delete previous generated geometry.
	_clear_generated()

	# 2. Fix connected road heights.
	if enable_auto_leveling:
		_level_road_segments()

	# 3. Collect all road meshes.
	var roads: Array[MeshInstance3D] = []

	_collect_roads(road_root, roads)

	if roads.is_empty():
		push_error("SMART TRACK: No road meshes found!")
		return

	# 4. Create output container.
	var generated := Node3D.new()
	generated.name = GENERATED_NAME

	add_child(generated)

	var scene_root: Node = null

	if Engine.is_editor_hint():
		scene_root = get_tree().edited_scene_root

	if scene_root != null:
		generated.owner = scene_root

	var road_count := 0
	var boundary_count := 0
	var collision_count := 0

	# 5. Process every road mesh.
	for road in roads:

		if not is_instance_valid(road):
			continue

		if road.mesh == null:
			continue

		# Road surface collision.
		if create_road_collision:

			var faces := _get_mesh_faces(road.mesh)

			if faces.size() >= 3:

				_create_road_surface_collision(
					generated,
					scene_root,
					road,
					faces
				)

				collision_count += 1

		# Detect the outer edges.
		var edges := _find_outer_edges(road)

		for edge in edges:

			_create_boundary(
				generated,
				scene_root,
				edge["a"],
				edge["b"],
				edge["normal"],
				edge["center"]
			)

			boundary_count += 1

		road_count += 1

	if show_report:

		print("")
		print("================================")
		print("SMART TRACK GENERATOR")
		print("================================")
		print("Road meshes: ", roads.size())
		print("Processed roads: ", road_count)
		print("Road colliders: ", collision_count)
		print("Side boundaries: ", boundary_count)
		print("Generation finished.")
		print("================================")


# =========================================================
# COLLECT ROAD MESHES
# =========================================================

func _collect_roads(
	node: Node,
	result: Array[MeshInstance3D]
) -> void:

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


# =========================================================
# COLLECT ROAD SEGMENTS
# =========================================================

func _collect_segments() -> Array[Node3D]:

	var result: Array[Node3D] = []

	for child in road_root.get_children():

		if _is_generated_branch(child):
			continue

		if child is Node3D and _contains_mesh(child):
			result.append(child)

	return result


func _contains_mesh(node: Node) -> bool:

	if node is MeshInstance3D:
		return true

	for child in node.get_children():

		if _contains_mesh(child):
			return true

	return false


# =========================================================
# AUTO LEVELING MAIN
# =========================================================

func _level_road_segments() -> void:

	var segments := _collect_segments()

	if segments.size() < 2:
		return

	var endpoint_data: Array = []

	for segment in segments:

		var points: Array[Vector3] = []

		_collect_segment_points(segment, points)

		endpoint_data.append(
			_calculate_segment_ends(points)
		)

	# Find all endpoints.
	var endpoints: Array[Dictionary] = []

	for i in range(segments.size()):

		if endpoint_data[i].size() != 2:
			continue

		for e in range(2):

			endpoints.append({
				"segment": i,
				"end": e,
				"position": endpoint_data[i][e]
			})

	if endpoints.size() < 2:
		return

	# Find nearest endpoint for each endpoint.
	var nearest: Array[int] = []
	var distances: Array[float] = []

	for i in range(endpoints.size()):

		nearest.append(-1)
		distances.append(max_join_distance)

		for j in range(endpoints.size()):

			if i == j:
				continue

			if endpoints[i]["segment"] == endpoints[j]["segment"]:
				continue

			var a: Vector3 = endpoints[i]["position"]
			var b: Vector3 = endpoints[j]["position"]

			var distance := Vector2(
				a.x - b.x,
				a.z - b.z
			).length()

			if distance < distances[i]:

				distances[i] = distance
				nearest[i] = j

	# Keep only mutual nearest connections.
	var connections: Array[Dictionary] = []

	for i in range(endpoints.size()):

		var j := nearest[i]

		if j < 0 or j <= i:
			continue

		if nearest[j] != i:
			continue

		var a: Vector3 = endpoints[i]["position"]
		var b: Vector3 = endpoints[j]["position"]

		connections.append({
			"a": endpoints[i]["segment"],
			"b": endpoints[j]["segment"],
			"ya": a.y,
			"yb": b.y
		})

	if connections.is_empty():

		if show_report:
			print("AUTO LEVEL: No connected road endpoints found.")

		return

	# Build a graph.
	var adjacency: Array = []

	for i in range(segments.size()):
		adjacency.append([])

	for connection in connections:

		var a: int = connection["a"]
		var b: int = connection["b"]

		var delta: float = (
			connection["ya"] - connection["yb"]
		)

		adjacency[a].append({
			"other": b,
			"delta": delta
		})

		adjacency[b].append({
			"other": a,
			"delta": -delta
		})

	# Identify connected components.
	var component_ids: Array[int] = []

	for i in range(segments.size()):
		component_ids.append(-1)

	var anchors: Array[int] = []
	var component_count := 0

	for start in range(segments.size()):

		if component_ids[start] != -1:
			continue

		if adjacency[start].is_empty():
			component_ids[start] = -2
			continue

		anchors.append(start)

		var queue: Array[int] = [start]
		component_ids[start] = component_count

		while not queue.is_empty():

			var current: int = queue.pop_front()

			for connection in adjacency[current]:

				var other: int = connection["other"]

				if component_ids[other] != -1:
					continue

				component_ids[other] = component_count
				queue.append(other)

		component_count += 1

	# Calculate vertical corrections.
	var offsets: Array[float] = []

	for i in range(segments.size()):
		offsets.append(0.0)

	# Iterative leveling.
	for iteration in range(leveling_iterations):

		var next_offsets := offsets.duplicate()

		for i in range(segments.size()):

			if component_ids[i] < 0:
				continue

			if i in anchors:
				continue

			var total := 0.0
			var count := 0

			for connection in adjacency[i]:

				var other: int = connection["other"]
				var delta: float = connection["delta"]

				var expected := offsets[other] - delta

				total += expected
				count += 1

			if count > 0:

				next_offsets[i] = clampf(
					total / float(count),
					-max_vertical_correction,
					max_vertical_correction
				)

		offsets = next_offsets

	# Apply the corrections.
	var corrected := 0

	for i in range(segments.size()):

		if absf(offsets[i]) < 0.001:
			continue

		var position := segments[i].global_position

		position.y += offsets[i]

		segments[i].global_position = position

		corrected += 1

	if show_report:

		print("--------------------------------")
		print("AUTO ROAD LEVELING")
		print("Road sections: ", segments.size())
		print("Connections: ", connections.size())
		print("Connected groups: ", component_count)
		print("Corrected sections: ", corrected)
		print("--------------------------------")


# =========================================================
# COLLECT WORLD VERTICES FROM A ROAD SECTION
# =========================================================

func _collect_segment_points(
	node: Node,
	points: Array[Vector3]
) -> void:

	if node.name == GENERATED_NAME:
		return

	if node is MeshInstance3D:

		var instance := node as MeshInstance3D

		if instance.mesh != null:

			for surface in range(instance.mesh.get_surface_count()):

				var arrays := instance.mesh.surface_get_arrays(surface)

				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

				for vertex in vertices:

					points.append(
						instance.global_transform * vertex
					)

	for child in node.get_children():
		_collect_segment_points(child, points)


# =========================================================
# CALCULATE ROAD ENDPOINTS
# =========================================================

func _calculate_segment_ends(
	points: Array[Vector3]
) -> Array[Vector3]:

	var result: Array[Vector3] = []

	if points.size() < 3:
		return result

	var center := Vector2.ZERO

	var minimum_x := INF
	var maximum_x := -INF
	var minimum_z := INF
	var maximum_z := -INF

	for point in points:

		center += Vector2(point.x, point.z)

		minimum_x = minf(minimum_x, point.x)
		maximum_x = maxf(maximum_x, point.x)

		minimum_z = minf(minimum_z, point.z)
		maximum_z = maxf(maximum_z, point.z)

	center /= float(points.size())

	# Start PCA from the longest horizontal bounding axis.
	var axis := Vector2.RIGHT

	if (maximum_z - minimum_z) > (maximum_x - minimum_x):
		axis = Vector2.DOWN

	for iteration in range(20):

		var next_axis := Vector2.ZERO

		for point in points:

			var d := Vector2(point.x, point.z) - center

			next_axis += d * d.dot(axis)

		if next_axis.length_squared() < 0.000001:
			return result

		axis = next_axis.normalized()

	var min_projection := INF
	var max_projection := -INF

	for point in points:

		var projection := (
			Vector2(point.x, point.z) - center
		).dot(axis)

		min_projection = minf(min_projection, projection)
		max_projection = maxf(max_projection, projection)

	var span := max_projection - min_projection

	if span < 0.01:
		return result

	var band := maxf(
		span * endpoint_detection_ratio,
		0.15
	)

	for end_index in range(2):

		var selected: Array[Vector3] = []

		for point in points:

			var projection := (
				Vector2(point.x, point.z) - center
			).dot(axis)

			if end_index == 0:

				if projection <= min_projection + band:
					selected.append(point)

			else:

				if projection >= max_projection - band:
					selected.append(point)

		if selected.is_empty():
			return []

		# Prefer the upper road surface.
		var highest := -INF

		for point in selected:
			highest = maxf(highest, point.y)

		var sum := Vector3.ZERO
		var count := 0

		for point in selected:

			if point.y >= highest - 0.12:

				sum += point
				count += 1

		if count == 0:
			return []

		result.append(sum / float(count))

	return result


# =========================================================
# GET ROAD TRIANGLES
# =========================================================

func _get_mesh_faces(mesh: Mesh) -> PackedVector3Array:

	var faces := PackedVector3Array()

	for surface in range(mesh.get_surface_count()):

		if mesh.surface_get_name(surface).to_lower() != "road":
			continue

		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var arrays := mesh.surface_get_arrays(surface)

		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

		if indices.is_empty():

			for i in range(0, vertices.size() - 2, 3):

				faces.append(vertices[i])
				faces.append(vertices[i + 1])
				faces.append(vertices[i + 2])

		else:

			for i in range(0, indices.size() - 2, 3):

				faces.append(vertices[indices[i]])
				faces.append(vertices[indices[i + 1]])
				faces.append(vertices[indices[i + 2]])

	return faces


# =========================================================
# CREATE ROAD SURFACE COLLISION
# =========================================================

func _create_road_surface_collision(
	parent: Node3D,
	scene_root: Node,
	road: MeshInstance3D,
	faces: PackedVector3Array
) -> void:

	var body := StaticBody3D.new()
	body.name = "RoadSurfaceCollision"

	body.collision_layer = road_collision_layer
	body.collision_mask = 1

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)

	var collision := CollisionShape3D.new()
	collision.name = "RoadShape"
	collision.shape = shape

	body.add_child(collision)
	parent.add_child(body)

	body.global_transform = road.global_transform

	_set_owner(body, scene_root)


# =========================================================
# DETECT OUTER LONGITUDINAL EDGES
# =========================================================

func _find_outer_edges(road: MeshInstance3D) -> Array:

	var output: Array = []

	var mesh := road.mesh

	for surface in range(mesh.get_surface_count()):

		if mesh.surface_get_name(surface).to_lower() != "road":
			continue

		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var arrays := mesh.surface_get_arrays(surface)

		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

		if vertices.size() < 3:
			continue

		var triangles := PackedInt32Array()

		if indices.is_empty():

			for i in range(vertices.size()):
				triangles.append(i)

		else:
			triangles = indices

		# Find the top surface normal.
		var normal_sum := Vector3.ZERO

		for i in range(0, triangles.size() - 2, 3):

			var a: Vector3 = vertices[triangles[i]]
			var b: Vector3 = vertices[triangles[i + 1]]
			var c: Vector3 = vertices[triangles[i + 2]]

			var n := (b - a).cross(c - a)

			if n.length_squared() < 0.000001:
				continue

			n = n.normalized()

			if n.y < 0.0:
				n = -n

			normal_sum += n

		if normal_sum.length_squared() < 0.000001:
			continue

		var surface_normal := normal_sum.normalized()

		# Reject vertical surfaces.
		if surface_normal.y < surface_normal_threshold:
			continue

		var points: Array[Vector3] = []
		var lookup := {}

		var edge_counts := {}
		var edge_pairs := {}

		# Build boundary topology from top-facing triangles.
		for i in range(0, triangles.size() - 2, 3):

			var va: Vector3 = vertices[triangles[i]]
			var vb: Vector3 = vertices[triangles[i + 1]]
			var vc: Vector3 = vertices[triangles[i + 2]]

			var face_normal := (vb - va).cross(vc - va)

			if face_normal.length_squared() < 0.000001:
				continue

			face_normal = face_normal.normalized()

			if face_normal.dot(surface_normal) < surface_normal_threshold:
				continue

			var ia := _vertex_id(va, points, lookup)
			var ib := _vertex_id(vb, points, lookup)
			var ic := _vertex_id(vc, points, lookup)

			_count_edge(ia, ib, edge_counts, edge_pairs)
			_count_edge(ib, ic, edge_counts, edge_pairs)
			_count_edge(ic, ia, edge_counts, edge_pairs)

		if points.size() < 3:
			continue

		var center := Vector3.ZERO

		for point in points:
			center += point

		center /= float(points.size())

		var forward := _principal_axis(points, center)

		if forward.length_squared() < 0.5:
			continue

		var min_projection := INF
		var max_projection := -INF

		for point in points:

			var projection := (point - center).dot(forward)

			min_projection = minf(min_projection, projection)
			max_projection = maxf(max_projection, projection)

		var span := max_projection - min_projection

		if span < 0.01:
			continue

		var end_margin := span * 0.12

		# Extract long external edges only.
		for key in edge_counts:

			if edge_counts[key] != 1:
				continue

			var pair: Vector2i = edge_pairs[key]

			var local_a: Vector3 = points[pair.x]
			var local_b: Vector3 = points[pair.y]

			var local_direction := (local_b - local_a).normalized()

			if absf(local_direction.dot(forward)) < longitudinal_threshold:
				continue

			var middle := (local_a + local_b) * 0.5

			var projection := (middle - center).dot(forward)

			var at_start := projection < min_projection + end_margin
			var at_end := projection > max_projection - end_margin

			if (at_start or at_end) and absf(local_direction.dot(forward)) < 0.8:
				continue

			var global_a := road.to_global(local_a)
			var global_b := road.to_global(local_b)

			var global_normal := (
				road.global_transform.basis.inverse().transposed()
				* surface_normal
			).normalized()

			var global_center := road.to_global(center)

			output.append({
				"a": global_a,
				"b": global_b,
				"normal": global_normal,
				"center": global_center
			})

	return output


# =========================================================
# PRINCIPAL AXIS
# =========================================================

func _principal_axis(
	points: Array[Vector3],
	center: Vector3
) -> Vector3:

	var bounds := AABB(points[0], Vector3.ZERO)

	for point in points:
		bounds = bounds.expand(point)

	var size := bounds.size

	var axis := Vector3.RIGHT

	if size.z > size.x:
		axis = Vector3.BACK

	if size.y > maxf(size.x, size.z):
		axis = Vector3.UP

	for iteration in range(20):

		var next_axis := Vector3.ZERO

		for point in points:

			var d := point - center

			next_axis += d * d.dot(axis)

		if next_axis.length_squared() < 0.000001:
			return axis

		axis = next_axis.normalized()

	return axis


# =========================================================
# MERGE VERTICES
# =========================================================

func _vertex_id(
	point: Vector3,
	points: Array[Vector3],
	lookup: Dictionary
) -> int:

	var precision := maxf(vertex_precision, 0.000001)

	var key := "%d:%d:%d" % [
		roundi(point.x / precision),
		roundi(point.y / precision),
		roundi(point.z / precision)
	]

	if lookup.has(key):
		return lookup[key]

	var id := points.size()

	points.append(point)
	lookup[key] = id

	return id


# =========================================================
# COUNT EDGES
# =========================================================

func _count_edge(
	a: int,
	b: int,
	counts: Dictionary,
	pairs: Dictionary
) -> void:

	if a == b:
		return

	var low := mini(a, b)
	var high := maxi(a, b)

	var key := "%d:%d" % [low, high]

	if not counts.has(key):

		counts[key] = 0
		pairs[key] = Vector2i(low, high)

	counts[key] += 1


# =========================================================
# CREATE SIDE WALLS AND GUARDRAILS
# =========================================================

func _create_boundary(
	parent: Node3D,
	scene_root: Node,
	a: Vector3,
	b: Vector3,
	normal: Vector3,
	road_center: Vector3
) -> void:

	var direction := (b - a).normalized()

	if direction.length_squared() < 0.5:
		return

	var side := normal.cross(direction).normalized()

	var middle := (a + b) * 0.5

	var outward := middle - road_center

	outward -= normal * outward.dot(normal)
	outward -= direction * outward.dot(direction)

	if side.dot(outward) < 0.0:

		side = -side
		direction = -direction

	var basis := Basis(
		side,
		normal,
		direction
	).orthonormalized()

	var length := a.distance_to(b) + segment_overlap

	if length <= minimum_segment_length:
		return

	# Create segment container.
	var container: Node3D

	if create_side_walls:
		container = StaticBody3D.new()
	else:
		container = Node3D.new()

	container.name = "TrackSideSegment"

	parent.add_child(container)

	container.global_transform = Transform3D(
		basis,
		middle
	)

	# Invisible collision wall.
	if create_side_walls:

		var body := container as StaticBody3D

		body.collision_layer = wall_collision_layer
		body.collision_mask = wall_collision_mask

		var box := BoxShape3D.new()

		box.size = Vector3(
			wall_thickness,
			wall_height,
			length
		)

		var collision := CollisionShape3D.new()

		collision.name = "SideWallBox"
		collision.shape = box

		body.add_child(collision)

		collision.position = (
			side * (wall_offset + wall_thickness * 0.5)
			+ normal * (
				wall_height * 0.5
				+ wall_vertical_offset
			)
		)

	# Visible guardrail.
	if create_guardrails:

		var rail := MeshInstance3D.new()
		rail.name = "VisibleGuardrail"

		var box_mesh := BoxMesh.new()

		box_mesh.size = Vector3(
			rail_thickness,
			rail_height,
			length
		)

		rail.mesh = box_mesh

		var material := StandardMaterial3D.new()

		material.albedo_color = rail_color
		material.metallic = 0.45
		material.roughness = 0.4

		rail.material_override = material

		container.add_child(rail)

		rail.position = (
			side * (rail_offset + rail_thickness * 0.5)
			+ normal * (rail_height * 0.5)
		)

	_set_owner(container, scene_root)


# =========================================================
# EDITOR OWNERSHIP
# =========================================================

func _set_owner(node: Node, scene_root: Node) -> void:

	if scene_root == null:
		return

	node.owner = scene_root

	for child in node.get_children():
		_set_owner(child, scene_root)


# =========================================================
# DELETE PREVIOUS GENERATED OBJECTS
# =========================================================

func _clear_generated() -> void:

	var generated_names := [GENERATED_NAME, "_AUTO_TRACK_GENERATED", "_SMART_TRACK_GENERATED"]

	for generated_name in generated_names:
		var old := get_node_or_null(NodePath(generated_name))
		if old != null:
			remove_child(old)
			old.free()

	if show_report:
		print("SMART TRACK: Old generated barriers/colliders cleared.")
