extends Control

var speed: float = 0.0
var car_position: Vector2 = Vector2.ZERO
var player_position: Vector2 = Vector2.ZERO
var camera_mode: String = "FIRST PERSON"
var fly_mode: bool = false
var map_open: bool = false
var map_roads: Array = []
var map_raw_roads: Array = []
var map_raw_buildings: Array = []
var map_scale: float = 1.0
var map_offset: Vector2 = Vector2.ZERO
var map_ready: bool = false
var map_min: Vector2 = Vector2.ZERO
var map_max: Vector2 = Vector2.ZERO
var landmarks: Array = []
var objective_text: String = ""
var objective_distance: float = 0.0
var tour_complete: bool = false
var message: String = ""
var message_timer: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup_map(roads: Array, buildings: Array = []) -> void:
	map_roads = []
	map_raw_roads = []
	map_raw_buildings = []
	map_ready = false
	if roads.is_empty():
		return
	var min_point := Vector2(1e20, 1e20)
	var max_point := Vector2(-1e20, -1e20)
	for road in roads:
		for point in road["points"]:
			min_point.x = minf(min_point.x, point.x)
			min_point.y = minf(min_point.y, point.y)
			max_point.x = maxf(max_point.x, point.x)
			max_point.y = maxf(max_point.y, point.y)
	map_min = min_point
	map_max = max_point
	var width: float = maxf(max_point.x - min_point.x, 1.0)
	var height: float = maxf(max_point.y - min_point.y, 1.0)
	map_scale = minf(200.0 / width, 200.0 / height)
	map_offset = Vector2(10.0 - min_point.x * map_scale, 10.0 - min_point.y * map_scale)
	for road in roads:
		var raw := PackedVector2Array()
		var transformed := PackedVector2Array()
		for point in road["points"]:
			raw.append(point)
			transformed.append(Vector2(point.x * map_scale + map_offset.x, point.y * map_scale + map_offset.y))
		map_raw_roads.append(raw)
		map_roads.append(transformed)
	for building in buildings:
		var outline: PackedVector2Array = building.get("outline", PackedVector2Array())
		if outline.size() < 3 and building.has("points"):
			for point in building["points"]:
				outline.append(point)
			if outline.size() > 1 and outline[0] == outline[outline.size() - 1]:
				outline.remove_at(outline.size() - 1)
		if outline.size() >= 3:
			map_raw_buildings.append(outline)
	map_ready = true

func _draw() -> void:
	if map_open:
		_draw_full_map()
		return
	_draw_hud()
	_draw_minimap()
	_draw_text_center("W/S DRIVE  |  A/D STEER  |  SPACE HANDBRAKE", size.y - 44.0, 16, Color(1.0, 1.0, 1.0, 0.85))
	_draw_text_center("F FLY  |  M MAP  |  C CAMERA  |  R RESET", size.y - 24.0, 16, Color(1.0, 1.0, 1.0, 0.85))
	_draw_text_at("Map data © OpenStreetMap contributors", Vector2(size.x - 330.0, size.y - 8.0), 12, Color(1.0, 1.0, 1.0, 0.65))

func _draw_hud() -> void:
	draw_rect(Rect2(20.0, 20.0, 260.0, 104.0), Color(0.0, 0.0, 0.0, 0.55))
	_draw_text_at("TEANO CE", Vector2(36.0, 54.0), 26, Color.WHITE)
	_draw_text_at("%d KM/H" % int(speed), Vector2(36.0, 88.0), 22, Color.WHITE)
	_draw_text_at(camera_mode, Vector2(36.0, 114.0), 14, Color("73d2de"))
	if tour_complete:
		draw_rect(Rect2(20.0, 140.0, 360.0, 60.0), Color(0.0, 0.0, 0.0, 0.55))
		_draw_text_at("TOUR COMPLETE!", Vector2(36.0, 178.0), 22, Color("70e000"))
	else:
		draw_rect(Rect2(20.0, 140.0, 360.0, 70.0), Color(0.0, 0.0, 0.0, 0.55))
		_draw_text_at("TOUR: " + objective_text, Vector2(36.0, 168.0), 18, Color.WHITE)
		_draw_text_at("%d m" % int(objective_distance), Vector2(36.0, 196.0), 16, Color("ffd166"))
	if message_timer > 0.0:
		_draw_text_center(message, size.y * 0.18, 28, Color("ffd166"))

func _draw_minimap() -> void:
	var rect := Rect2(size.x - 250.0, 20.0, 220.0, 220.0)
	draw_rect(rect, Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.5), false, 2.0)
	if not map_ready:
		return
	for points in map_roads:
		var transformed := PackedVector2Array()
		for point in points:
			transformed.append(point + rect.position)
		draw_polyline(transformed, Color(0.8, 0.8, 0.8, 0.8), 1.0, true)
	var car_point := Vector2(car_position.x * map_scale + map_offset.x, car_position.y * map_scale + map_offset.y) + rect.position
	draw_circle(car_point, 5.0, Color("ff4d4d"))
	if fly_mode:
		var player_point := Vector2(player_position.x * map_scale + map_offset.x, player_position.y * map_scale + map_offset.y) + rect.position
		draw_circle(player_point, 4.0, Color("63e6ff"))
	for landmark in landmarks:
		if not bool(landmark["visited"]):
			var landmark_position: Vector3 = landmark["position"]
			var landmark_point := Vector2(landmark_position.x * map_scale + map_offset.x, landmark_position.z * map_scale + map_offset.y) + rect.position
			draw_circle(landmark_point, 3.0, Color("ffd166"))

func _draw_full_map() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.88))
	_draw_text_center("TEANO MAP - M TO CLOSE", 42.0, 28, Color.WHITE)
	var rect := Rect2(size.x * 0.08, size.y * 0.10, size.x * 0.84, size.y * 0.78)
	draw_rect(rect, Color("182430"))
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.5), false, 2.0)
	if not map_ready:
		return
	var world_width: float = maxf(map_max.x - map_min.x, 1.0)
	var world_height: float = maxf(map_max.y - map_min.y, 1.0)
	var scale: float = minf(rect.size.x / world_width, rect.size.y / world_height) * 0.92
	var offset: Vector2 = rect.position + (rect.size - Vector2(world_width * scale, world_height * scale)) * 0.5 - Vector2(map_min.x * scale, map_min.y * scale)
	for outline in map_raw_buildings:
		var transformed := PackedVector2Array()
		for point in outline:
			transformed.append(Vector2(point.x * scale + offset.x, point.y * scale + offset.y))
		draw_colored_polygon(transformed, Color("3a3a3a"))
	for points in map_raw_roads:
		var transformed := PackedVector2Array()
		for point in points:
			transformed.append(Vector2(point.x * scale + offset.x, point.y * scale + offset.y))
		draw_polyline(transformed, Color("c0c0c0"), 2.0, true)
	var car_point := Vector2(car_position.x * scale + offset.x, car_position.y * scale + offset.y)
	draw_circle(car_point, 8.0, Color("ff4d4d"))
	if fly_mode:
		var player_point := Vector2(player_position.x * scale + offset.x, player_position.y * scale + offset.y)
		draw_circle(player_point, 8.0, Color("63e6ff"))
	for landmark in landmarks:
		if not bool(landmark["visited"]):
			var landmark_position: Vector3 = landmark["position"]
			var landmark_point := Vector2(landmark_position.x * scale + offset.x, landmark_position.z * scale + offset.y)
			draw_circle(landmark_point, 6.0, Color("ffd166"))
	_draw_text_at("Red: car   Blue: you   Yellow: tour", rect.position + Vector2(12.0, 24.0), 16, Color.WHITE)

func _draw_text_at(text: String, pos: Vector2, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)

func _draw_text_center(text: String, y: float, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
