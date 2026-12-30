extends Control

var speed: float = 0.0
var car_position: Vector2 = Vector2.ZERO
var camera_mode: String = "FIRST PERSON"
var map_roads: Array = []
var map_scale: float = 1.0
var map_offset: Vector2 = Vector2.ZERO
var map_ready: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup_map(roads: Array) -> void:
	map_roads = []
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
	var width: float = maxf(max_point.x - min_point.x, 1.0)
	var height: float = maxf(max_point.y - min_point.y, 1.0)
	map_scale = minf(200.0 / width, 200.0 / height)
	map_offset = Vector2(10.0 - min_point.x * map_scale, 10.0 - min_point.y * map_scale)
	for road in roads:
		var transformed := PackedVector2Array()
		for point in road["points"]:
			transformed.append(Vector2(point.x * map_scale + map_offset.x, point.y * map_scale + map_offset.y))
		map_roads.append(transformed)
	map_ready = true

func _draw() -> void:
	_draw_hud()
	_draw_minimap()
	_draw_text_center("W/S DRIVE  |  A/D STEER  |  SPACE HANDBRAKE  |  C CAMERA  |  R RESET", size.y - 24.0, 16, Color(1.0, 1.0, 1.0, 0.85))
	_draw_text_at("Map data © OpenStreetMap contributors", Vector2(size.x - 330.0, size.y - 8.0), 12, Color(1.0, 1.0, 1.0, 0.65))

func _draw_hud() -> void:
	draw_rect(Rect2(20.0, 20.0, 260.0, 104.0), Color(0.0, 0.0, 0.0, 0.55))
	_draw_text_at("TEANO CE", Vector2(36.0, 54.0), 26, Color.WHITE)
	_draw_text_at("%d KM/H" % int(speed), Vector2(36.0, 88.0), 22, Color.WHITE)
	_draw_text_at(camera_mode, Vector2(36.0, 114.0), 14, Color("73d2de"))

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

func _draw_text_at(text: String, pos: Vector2, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)

func _draw_text_center(text: String, y: float, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
