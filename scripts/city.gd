extends Node3D

const BUILDING_SHADER = preload("res://shaders/building_windows.gdshader")

var roads: Array = []
var buildings: Array = []
var building_outlines: Array = []
var collision_body: StaticBody3D
var terrain: Dictionary = {}
var terrain_heights: Array = []
var terrain_width: int = 0
var terrain_height: int = 0
var terrain_min_x: float = 0.0
var terrain_max_x: float = 0.0
var terrain_min_z: float = 0.0
var terrain_max_z: float = 0.0
var terrain_min_elevation: float = 0.0
var terrain_max_elevation: float = 1.0

func build(data: Dictionary, terrain_data: Dictionary) -> void:
	roads.clear()
	buildings.clear()
	building_outlines.clear()
	_parse_terrain(terrain_data)
	_parse_data(data)
	_build_terrain()
	_build_roads()
	_build_buildings()

func _parse_terrain(data: Dictionary) -> void:
	terrain = data
	terrain_width = int(data.get("width", 0))
	terrain_height = int(data.get("height", 0))
	terrain_min_x = float(data.get("min_x", 0.0))
	terrain_max_x = float(data.get("max_x", 0.0))
	terrain_min_z = float(data.get("min_z", 0.0))
	terrain_max_z = float(data.get("max_z", 0.0))
	terrain_min_elevation = float(data.get("min_elevation", 0.0))
	terrain_max_elevation = float(data.get("max_elevation", 1.0))
	terrain_heights = data.get("heights", [])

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
			var outline := PackedVector2Array()
			for point in points:
				outline.append(point)
			if outline.size() > 1 and outline[0] == outline[outline.size() - 1]:
				outline.remove_at(outline.size() - 1)
			if outline.size() >= 3:
				buildings.append({"kind": str(building.get("kind", "yes")), "levels": int(building.get("levels", 2)), "points": points, "outline": outline})
				building_outlines.append(outline)

func _build_terrain() -> void:
	if terrain_heights.is_empty() or terrain_width < 2 or terrain_height < 2:
		_build_ground()
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(terrain_height - 1):
		for col in range(terrain_width - 1):
			var x0: float = _terrain_x(col)
			var x1: float = _terrain_x(col + 1)
			var z0: float = _terrain_z(row)
			var z1: float = _terrain_z(row + 1)
			var h00: float = _height_at_grid(row, col)
			var h10: float = _height_at_grid(row, col + 1)
			var h01: float = _height_at_grid(row + 1, col)
			var h11: float = _height_at_grid(row + 1, col + 1)
			var normal := _terrain_normal(h00, h10, h01, x1 - x0, z1 - z0)
			var p00 := Vector3(x0, h00, z0)
			var p10 := Vector3(x1, h10, z0)
			var p01 := Vector3(x0, h01, z1)
			var p11 := Vector3(x1, h11, z1)
			_triangle_colors(st, p00, p10, p01, normal, _terrain_color(h00), _terrain_color(h10), _terrain_color(h01))
			_triangle_colors(st, p10, p11, p01, normal, _terrain_color(h10), _terrain_color(h11), _terrain_color(h01))
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = _mesh_material()
	add_child(instance)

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

func _terrain_x(col: int) -> float:
	return lerpf(terrain_min_x, terrain_max_x, float(col) / float(terrain_width - 1))

func _terrain_z(row: int) -> float:
	return lerpf(terrain_min_z, terrain_max_z, float(row) / float(terrain_height - 1))

func _height_at_grid(row: int, col: int) -> float:
	return float(terrain_heights[row][col])

func _terrain_normal(h00: float, h10: float, h01: float, dx: float, dz: float) -> Vector3:
	var dhdx: float = (h10 - h00) / maxf(dx, 0.001)
	var dhdz: float = (h01 - h00) / maxf(dz, 0.001)
	return Vector3(-dhdx, 1.0, -dhdz).normalized()

func _terrain_color(elevation: float) -> Color:
	var t: float = clampf((elevation - terrain_min_elevation) / maxf(terrain_max_elevation - terrain_min_elevation, 0.001), 0.0, 1.0)
	var low := Color("5f7a45")
	var mid := Color("8a7a5a")
	var high := Color("a8a8a0")
	if t < 0.5:
		return low.lerp(mid, t * 2.0)
	return mid.lerp(high, (t - 0.5) * 2.0)

func sample_height(x: float, z: float) -> float:
	if terrain_heights.is_empty() or terrain_width < 2 or terrain_height < 2:
		return 0.0
	var fx: float = clampf((x - terrain_min_x) / maxf(terrain_max_x - terrain_min_x, 0.001), 0.0, 1.0) * float(terrain_width - 1)
	var fz: float = clampf((z - terrain_min_z) / maxf(terrain_max_z - terrain_min_z, 0.001), 0.0, 1.0) * float(terrain_height - 1)
	var x0: int = int(floor(fx))
	var z0: int = int(floor(fz))
	var x1: int = mini(x0 + 1, terrain_width - 1)
	var z1: int = mini(z0 + 1, terrain_height - 1)
	var tx: float = fx - x0
	var tz: float = fz - z0
	var h00: float = _height_at_grid(z0, x0)
	var h10: float = _height_at_grid(z0, x1)
	var h01: float = _height_at_grid(z1, x0)
	var h11: float = _height_at_grid(z1, x1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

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

func _add_road_segment(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y_offset: float, color: Color) -> void:
	var direction: Vector2 = b - a
	if direction.length_squared() < 0.001:
		return
	direction = direction.normalized()
	var perpendicular := Vector2(-direction.y, direction.x) * width * 0.5
	var a0 := a + perpendicular
	var a1 := a - perpendicular
	var b0 := b + perpendicular
	var b1 := b - perpendicular
	var ya: float = sample_height(a.x, a.y) + y_offset
	var yb: float = sample_height(b.x, b.y) + y_offset
	_triangle(st, Vector3(a0.x, ya, a0.y), Vector3(a1.x, ya, a1.y), Vector3(b0.x, yb, b0.y), Vector3.UP, color)
	_triangle(st, Vector3(a1.x, ya, a1.y), Vector3(b1.x, yb, b1.y), Vector3(b0.x, yb, b0.y), Vector3.UP, color)

func _build_buildings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	collision_body = StaticBody3D.new()
	add_child(collision_body)
	for i in range(buildings.size()):
		var building: Dictionary = buildings[i]
		var outline: PackedVector2Array = building["outline"]
		if outline.size() < 3:
			continue
		var kind: String = str(building["kind"])
		var height: float = float(building["levels"]) * 3.0
		if kind in ["church", "chapel", "cathedral"]:
			height += 6.0
		if kind == "ruins":
			height = 3.0
		var base_height: float = 1e20
		var max_terrain: float = -1e20
		for point in outline:
			var elevation: float = sample_height(point.x, point.y)
			base_height = minf(base_height, elevation)
			max_terrain = maxf(max_terrain, elevation)
		base_height -= 0.5
		var total_height: float = height + maxf(0.0, max_terrain - (base_height + 0.5))
		_build_building_mesh(st, outline, base_height, total_height, _wall_color(kind, i), _roof_color(kind))
		_add_collision(outline, base_height, total_height)
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = _building_material()
	add_child(instance)

func _building_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BUILDING_SHADER
	return material

func _build_building_mesh(st: SurfaceTool, outline: PackedVector2Array, base_height: float, height: float, wall_color: Color, roof_color: Color) -> void:
	var top_height: float = base_height + height
	var centroid := Vector2.ZERO
	for point in outline:
		centroid += point
	centroid /= float(outline.size())
	for i in range(outline.size()):
		var p0: Vector2 = outline[i]
		var p1: Vector2 = outline[(i + 1) % outline.size()]
		var a := Vector3(p0.x, base_height, p0.y)
		var b := Vector3(p1.x, base_height, p1.y)
		var c := Vector3(p1.x, top_height, p1.y)
		var d := Vector3(p0.x, top_height, p0.y)
		var edge := b - a
		var normal := Vector3(edge.z, 0.0, -edge.x).normalized()
		var face_center := (a + b + c + d) * 0.25
		if normal.dot(face_center - Vector3(centroid.x, base_height, centroid.y)) < 0.0:
			normal = -normal
		_triangle(st, a, b, c, normal, wall_color)
		_triangle(st, a, c, d, normal, wall_color)
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.size() == 0:
		for i in range(1, outline.size() - 1):
			_triangle(st, Vector3(outline[0].x, top_height, outline[0].y), Vector3(outline[i].x, top_height, outline[i].y), Vector3(outline[i + 1].x, top_height, outline[i + 1].y), Vector3.UP, roof_color)
	else:
		for i in range(0, indices.size(), 3):
			var i0: int = indices[i]
			var i1: int = indices[i + 1]
			var i2: int = indices[i + 2]
			_triangle(st, Vector3(outline[i0].x, top_height, outline[i0].y), Vector3(outline[i1].x, top_height, outline[i1].y), Vector3(outline[i2].x, top_height, outline[i2].y), Vector3.UP, roof_color)

func _add_collision(outline: PackedVector2Array, base_height: float, height: float) -> void:
	var points := PackedVector3Array()
	for point in outline:
		points.append(Vector3(point.x, base_height, point.y))
		points.append(Vector3(point.x, base_height + height, point.y))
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

func _triangle_colors(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color_a: Color, color_b: Color, color_c: Color) -> void:
	st.set_normal(normal)
	st.set_color(color_a)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color_b)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(color_c)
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
	var candidates: Array = []
	for road in roads:
		var points: Array = road["points"]
		for i in range(points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			if a.distance_to(b) < 20.0:
				continue
			var midpoint: Vector2 = (a + b) * 0.5
			candidates.append({"distance": midpoint.length_squared(), "position": midpoint, "direction": (b - a).normalized()})
	candidates.sort_custom(_sort_candidates)
	for candidate in candidates:
		var midpoint: Vector2 = candidate["position"]
		var direction: Vector2 = candidate["direction"]
		if not _spawn_clear(midpoint, direction):
			if _spawn_clear(midpoint, -direction):
				direction = -direction
			else:
				continue
		return {"position": Vector3(midpoint.x, sample_height(midpoint.x, midpoint.y), midpoint.y), "heading": atan2(-direction.x, -direction.y)}
	return {"position": Vector3.ZERO, "heading": 0.0}

func _sort_candidates(a: Dictionary, b: Dictionary) -> bool:
	return float(a["distance"]) < float(b["distance"])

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
	for outline in building_outlines:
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
