extends RefCounted

var level_index: int = 0
var title: String = ""
var length: float = 6000.0
var finish_x: float = 0.0
var points: PackedVector2Array = PackedVector2Array()
var checkpoints: Array = []
var pickups: Array = []
var collected: Array = []
var props: Array = []
var gold_time: float = 30.0
var silver_time: float = 40.0
var bronze_time: float = 55.0
var sky_top: Color = Color("182848")
var sky_bottom: Color = Color("e88b4a")
var ground_color: Color = Color("5a3826")
var ground_edge: Color = Color("9a6a3f")
var accent: Color = Color("ffb347")

var base_y: float = 500.0
var amplitude: float = 70.0
var phase: float = 0.0
var ramps: Array = []
var hills: Array = []

func setup(index: int) -> void:
	level_index = index
	ramps = []
	hills = []
	match index:
		0:
			title = "DIRT DASH"
			length = 6200.0
			base_y = 500.0
			amplitude = 70.0
			phase = 0.3
			ramps = [[1500.0, 260.0, 120.0], [3600.0, 300.0, 150.0], [5000.0, 240.0, 110.0]]
			hills = [[2500.0, 90.0, 260.0], [4300.0, 110.0, 300.0]]
			gold_time = 24.0
			silver_time = 32.0
			bronze_time = 45.0
			sky_top = Color("182848")
			sky_bottom = Color("e88b4a")
			ground_color = Color("5a3826")
			ground_edge = Color("a87545")
			accent = Color("ffb347")
		1:
			title = "SKY RAMP"
			length = 7600.0
			base_y = 520.0
			amplitude = 90.0
			phase = 1.4
			ramps = [[1200.0, 300.0, 170.0], [2900.0, 340.0, 190.0], [4800.0, 300.0, 160.0], [6500.0, 320.0, 180.0]]
			hills = [[2200.0, 100.0, 300.0], [4000.0, 120.0, 340.0], [5900.0, 100.0, 280.0]]
			gold_time = 30.0
			silver_time = 40.0
			bronze_time = 55.0
			sky_top = Color("102a43")
			sky_bottom = Color("6fc3df")
			ground_color = Color("39424d")
			ground_edge = Color("718096")
			accent = Color("63e6ff")
		2:
			title = "FINAL NITRO"
			length = 9000.0
			base_y = 510.0
			amplitude = 110.0
			phase = 2.2
			ramps = [[1000.0, 260.0, 150.0], [2400.0, 320.0, 200.0], [4100.0, 300.0, 180.0], [5900.0, 340.0, 220.0], [7600.0, 300.0, 190.0]]
			hills = [[1800.0, 100.0, 280.0], [3300.0, 120.0, 340.0], [5000.0, 110.0, 300.0], [6800.0, 130.0, 360.0], [8300.0, 100.0, 300.0]]
			gold_time = 38.0
			silver_time = 50.0
			bronze_time = 68.0
			sky_top = Color("240046")
			sky_bottom = Color("f72585")
			ground_color = Color("2b2d42")
			ground_edge = Color("8d99ae")
			accent = Color("ff4d6d")
	_build_points()
	_build_props()
	finish_x = length - 160.0
	checkpoints = [Vector2(length * 0.33, 0.0), Vector2(length * 0.66, 0.0)]
	for i in range(checkpoints.size()):
		var cp: Vector2 = checkpoints[i]
		cp.y = ground_y(cp.x)
		checkpoints[i] = cp
	pickups = []
	var fractions = [0.10, 0.20, 0.38, 0.52, 0.70, 0.84]
	for fraction in fractions:
		var x: float = length * float(fraction)
		pickups.append(Vector2(x, ground_y(x) - 92.0))
	collected = []
	for i in range(pickups.size()):
		collected.append(false)

func _build_points() -> void:
	points = PackedVector2Array()
	var x: float = 0.0
	while x < length:
		points.append(Vector2(x, _height_at(x)))
		x += 25.0
	points.append(Vector2(length, _height_at(length)))

func _build_props() -> void:
	props = []
	var x: float = 350.0
	var index: int = 0
	while x < length - 200.0:
		var kind: int = index % 3
		props.append({"pos": Vector2(x, ground_y(x)), "kind": kind})
		x += 430.0 + float(index % 4) * 90.0
		index += 1

func _height_at(x: float) -> float:
	var y: float = base_y + sin(x * 0.0011 + phase) * amplitude + sin(x * 0.0027 + phase * 1.7) * amplitude * 0.22
	for ramp in ramps:
		var start: float = float(ramp[0])
		var ramp_length: float = float(ramp[1])
		var height: float = float(ramp[2])
		if x >= start and x <= start + ramp_length:
			y -= height * ((x - start) / ramp_length)
	for hill in hills:
		var center: float = float(hill[0])
		var width: float = float(hill[1])
		var height: float = float(hill[2])
		var d: float = (x - center) / width
		y -= height * exp(-d * d)
	return y

func ground_y(x: float) -> float:
	if points.is_empty():
		return base_y
	if x <= points[0].x:
		return points[0].y
	var last: int = points.size() - 1
	if x >= points[last].x:
		return points[last].y
	var low: int = 0
	var high: int = last
	while low + 1 < high:
		var mid: int = int(floor((low + high) * 0.5))
		if points[mid].x <= x:
			low = mid
		else:
			high = mid
	var a: Vector2 = points[low]
	var b: Vector2 = points[high]
	var t: float = (x - a.x) / maxf(b.x - a.x, 0.001)
	return lerpf(a.y, b.y, t)

func slope_at(x: float) -> float:
	return (ground_y(x + 12.0) - ground_y(x - 12.0)) / 24.0

func spawn_point() -> Vector2:
	var x: float = 120.0
	return Vector2(x, ground_y(x) - 44.0)
