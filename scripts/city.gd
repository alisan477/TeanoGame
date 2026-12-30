extends Node3D

var roads: Array = []
var buildings: Array = []
var collision_body: StaticBody3D

func build(data: Dictionary) -> void:
	roads.clear()
	buildings.clear()
	_parse_data(data)
	_build_ground()
	_build_roads()
	_build_buildings()

func _parse_data(data: Dictionary) -> void:
	for road in data.get("roads", []):
		var points: Array = []
		for point in road.get("points", []):
			points.append(Vector2(float(point[0]), float(point[1])))
		if points.size() >= 2:
			roads.append({"type": str(road.get("type", "residential")), "points": points})
	for building in data.get("buildings", []):
		var points: Array = []
		for point in building.get("points", []):
			points.append(Vector2(float(point[0]), float(point[1])))
		if points.size() >= 4:
			buildings.append({"kind": str(building.get("kind", "yes")), "levels": int(building.get("levels", 2)), "points": points})

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000.0, 6000.0)
	var instance := MeshInstance3D.new()
	instance.mesh = plane
	instance.position = Vector3(0.0, -0.1, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("6b7f4a")
	material.roughness = 1.0
	instance.material_override = material
	add_child(instance)

func _build_roads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for road in roads:
		var points: Array = road["points"]
		var road_type: String = str(road["type"])
		var width: float = _road_width(road_type)
		var color: Color = _road_color(road_type)
		for i in range(points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			_add_road_segment(st, a, b, width + 2.0, 0.02, Color("8d8d8d"))
			_add_road_segment(st, a, b, width, 0.05, color)
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = _mesh_material()
	add_child(instance)

func _add_road_segment(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y: float, color: Color) -> void:
	var direction: Vector2 = b - a
	if direction.length_squared() < 0.001:
		return
	direction = direction.normalized()
	var perpendicular := Vector2(-direction.y, direction.x) * width * 0.5
	var a0 := a + perpendicular
	var a1 := a - perpendicular
	var b0 := b + perpendicular
	var b1 := b - perpendicular
	_triangle(st, Vector3(a0.x, y, a0.y), Vector3(a1.x, y, a1.y), Vector3(b0.x, y, b0.y), Vector3.UP, color)
	_triangle(st, Vector3(a1.x, y, a1.y), Vector3(b1.x, y, b1.y), Vector3(b0.x, y, b0.y), Vector3.UP, color)

func _build_buildings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	collision_body = StaticBody3D.new()
	add_child(collision_body)
	for i in range(buildings.size()):
		var building: Dictionary = buildings[i]
		var points: Array = building["points"]
		var outline := PackedVector2Array()
		for point in points:
			outline.append(point)
		if outline.size() > 1 and outline[0] == outline[outline.size() - 1]:
			outline.remove_at(outline.size() - 1)
		if outline.size() < 3:
			continue
		var kind: String = str(building["kind"])
		var height: float = float(building["levels"]) * 3.0
		if kind in ["church", "chapel", "cathedral"]:
			height += 6.0
		if kind == "ruins":
			height = 3.0
		_build_building_mesh(st, outline, height, _wall_color(kind, i), _roof_color(kind))
		_add_collision(outline, height)
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = _mesh_material()
	add_child(instance)

func _build_building_mesh(st: SurfaceTool, outline: PackedVector2Array, height: float, wall_color: Color, roof_color: Color) -> void:
	var centroid := Vector2.ZERO
	for point in outline:
		centroid += point
	centroid /= float(outline.size())
	for i in range(outline.size()):
		var p0: Vector2 = outline[i]
		var p1: Vector2 = outline[(i + 1) % outline.size()]
		var a := Vector3(p0.x, 0.0, p0.y)
		var b := Vector3(p1.x, 0.0, p1.y)
		var c := Vector3(p1.x, height, p1.y)
		var d := Vector3(p0.x, height, p0.y)
		var edge := b - a
		var normal := Vector3(edge.z, 0.0, -edge.x).normalized()
		var face_center := (a + b + c + d) * 0.25
		if normal.dot(face_center - Vector3(centroid.x, 0.0, centroid.y)) < 0.0:
			normal = -normal
		_triangle(st, a, b, c, normal, wall_color)
		_triangle(st, a, c, d, normal, wall_color)
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.size() == 0:
		for i in range(1, outline.size() - 1):
			_triangle(st, Vector3(outline[0].x, height, outline[0].y), Vector3(outline[i].x, height, outline[i].y), Vector3(outline[i + 1].x, height, outline[i + 1].y), Vector3.UP, roof_color)
	else:
		for i in range(0, indices.size(), 3):
			var i0: int = indices[i]
			var i1: int = indices[i + 1]
			var i2: int = indices[i + 2]
			_triangle(st, Vector3(outline[i0].x, height, outline[i0].y), Vector3(outline[i1].x, height, outline[i1].y), Vector3(outline[i2].x, height, outline[i2].y), Vector3.UP, roof_color)

func _add_collision(outline: PackedVector2Array, height: float) -> void:
	var points := PackedVector3Array()
	for point in outline:
		points.append(Vector3(point.x, 0.0, point.y))
		points.append(Vector3(point.x, height, point.y))
	if points.size() < 4:
		return
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision_body.add_child(collision)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(c)

func _mesh_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _road_width(road_type: String) -> float:
	match road_type:
		"motorway", "trunk", "primary":
			return 9.0
		"secondary":
			return 8.0
		"tertiary", "tertiary_link":
			return 7.0
		"residential", "unclassified", "living_street":
			return 6.0
		"service":
			return 4.0
	return 5.0

func _road_color(road_type: String) -> Color:
	match road_type:
		"motorway", "trunk", "primary":
			return Color("3b3b3b")
		"secondary", "tertiary", "tertiary_link":
			return Color("484848")
	return Color("565656")

func _wall_color(kind: String, index: int) -> Color:
	match kind:
		"church", "chapel", "cathedral":
			return Color("d8c7a1")
		"industrial", "commercial", "train_station":
			return Color("9aa5b1")
		"ruins":
			return Color("7f8c8d")
	var palette = [Color("d9c7a3"), Color("c9b18a"), Color("e0d2b4"), Color("bfa58a")]
	return palette[index % palette.size()]

func _roof_color(kind: String) -> Color:
	match kind:
		"church", "chapel", "cathedral":
			return Color("7f3f3f")
		"industrial", "commercial", "train_station":
			return Color("5d6d7e")
		"ruins":
			return Color("626262")
	return Color("8c4a32")

func get_spawn() -> Dictionary:
	var best_distance: float = 1e20
	var best_position := Vector3.ZERO
	var best_heading: float = 0.0
	for road in roads:
		var points: Array = road["points"]
		for i in range(points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			if a.distance_to(b) < 20.0:
				continue
			var midpoint: Vector2 = (a + b) * 0.5
			var direction: Vector2 = (b - a).normalized()
			if not _spawn_clear(midpoint, direction):
				if _spawn_clear(midpoint, -direction):
					direction = -direction
				else:
					continue
			var distance: float = midpoint.length_squared()
			if distance < best_distance:
				best_distance = distance
				best_position = Vector3(midpoint.x, 0.0, midpoint.y)
				best_heading = atan2(-direction.x, -direction.y)
	return {"position": best_position, "heading": best_heading}

func _spawn_clear(center: Vector2, direction: Vector2) -> bool:
	var right := Vector2(-direction.y, direction.x)
	for distance in [0.0, 4.0, 8.0, 12.0, 16.0, 24.0, 32.0]:
		var path_center: Vector2 = center + direction * distance
		var checks = [path_center, path_center + direction * 2.0 + right * 0.9, path_center + direction * 2.0 - right * 0.9, path_center - direction * 2.0 + right * 0.9, path_center - direction * 2.0 - right * 0.9]
		for point in checks:
			if _point_in_any_building(point):
				return false
	return true

func _point_in_any_building(point: Vector2) -> bool:
	for building in buildings:
		var outline := PackedVector2Array()
		for raw_point in building["points"]:
			outline.append(raw_point)
		if outline.size() > 1 and outline[0] == outline[outline.size() - 1]:
			outline.remove_at(outline.size() - 1)
		if _point_in_polygon(point, outline):
			return true
	return false

func _point_in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	if polygon.size() < 3:
		return false
	var inside: bool = false
	var j: int = polygon.size() - 1
	for i in range(polygon.size()):
		var pi: Vector2 = polygon[i]
		var pj: Vector2 = polygon[j]
		if (pi.y > point.y) != (pj.y > point.y) and point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x:
			inside = not inside
		j = i
	return inside
