extends Node3D

const City = preload("res://scripts/city.gd")
const Car = preload("res://scripts/car.gd")
const UI = preload("res://scripts/ui.gd")

var city
var car
var ui
var fly_camera: Camera3D
var spawn_position := Vector3.ZERO
var spawn_heading: float = 0.0
var ui_update_timer: float = 0.0
var fly_mode: bool = false
var fly_yaw: float = 0.0
var fly_pitch: float = 0.0
var fly_speed: float = 30.0

func _ready() -> void:
	_setup_environment()
	city = City.new()
	add_child(city)
	var data: Dictionary = _load_json("res://data/teano_city.json")
	var terrain_data: Dictionary = _load_json("res://data/teano_terrain.json")
	if data.is_empty() or terrain_data.is_empty():
		push_error("Unable to load Teano city or terrain data")
		return
	city.build(data, terrain_data)
	var spawn: Dictionary = city.get_spawn()
	spawn_position = spawn["position"]
	spawn_heading = float(spawn["heading"])
	car = Car.new()
	add_child(car)
	car.reset_to(spawn_position, spawn_heading)
	_setup_fly_camera()
	_setup_ui()
	ui.setup_map(city.roads, city.buildings)

func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}

func _setup_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("3a7bd5")
	sky_material.sky_horizon_color = Color("bcd7ea")
	sky_material.ground_bottom_color = Color("4a5d3a")
	sky_material.ground_horizon_color = Color("bcd7ea")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.82, 1.0)
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = true
	add_child(light)

func _setup_fly_camera() -> void:
	fly_camera = Camera3D.new()
	fly_camera.fov = 75.0
	fly_camera.near = 0.05
	fly_camera.far = 5000.0
	fly_camera.current = false
	add_child(fly_camera)

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = UI.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if car == null or ui == null or ui.map_open:
		return
	if fly_mode:
		_update_fly(delta)
	else:
		var throttle: float = 1.0 if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.0
		var brake: float = 1.0 if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) else 0.0
		var steer: float = 0.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			steer -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			steer += 1.0
		var handbrake: bool = Input.is_key_pressed(KEY_SPACE)
		car.position.y = city.sample_height(car.position.x, car.position.z)
		car.drive(delta, throttle, brake, steer, handbrake)
		car.position.y = city.sample_height(car.position.x, car.position.z)
	ui_update_timer += delta
	if ui_update_timer >= 0.1:
		ui_update_timer = 0.0
		ui.speed = 0.0 if fly_mode else car.get_speed_kmh()
		ui.car_position = Vector2(car.position.x, car.position.z)
		ui.player_position = Vector2(fly_camera.position.x, fly_camera.position.z) if fly_mode else Vector2(car.position.x, car.position.z)
		ui.fly_mode = fly_mode
		ui.camera_mode = "FLY MODE" if fly_mode else ("FIRST PERSON" if car.first_person else "CHASE CAMERA")
		ui.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M and ui != null:
			_toggle_map()
		elif event.keycode == KEY_F and car != null and ui != null and not ui.map_open:
			if fly_mode:
				_exit_fly_mode()
			else:
				_enter_fly_mode()
		elif event.keycode == KEY_ESCAPE:
			if ui != null and ui.map_open:
				_toggle_map()
			elif fly_mode:
				_exit_fly_mode()
		elif event.keycode == KEY_C and car != null and not fly_mode and ui != null and not ui.map_open:
			car.toggle_camera()
		elif event.keycode == KEY_R and car != null and not fly_mode and ui != null and not ui.map_open:
			car.reset_to(spawn_position, spawn_heading)
	elif event is InputEventMouseMotion and fly_mode and ui != null and not ui.map_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative)

func _toggle_map() -> void:
	ui.map_open = not ui.map_open
	if ui.map_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif fly_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui.queue_redraw()

func _enter_fly_mode() -> void:
	fly_mode = true
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	fly_camera.position = car.position + Vector3(0.0, 1.6, 0.0)
	fly_yaw = car.heading
	fly_pitch = 0.0
	fly_camera.current = true
	car.first_camera.current = false
	car.chase_camera.current = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_fly_camera_rotation()
	ui.fly_mode = true
	ui.player_position = Vector2(fly_camera.position.x, fly_camera.position.z)
	ui.camera_mode = "FLY MODE"
	ui.queue_redraw()

func _exit_fly_mode() -> void:
	fly_mode = false
	fly_camera.current = false
	if car.first_person:
		car.first_camera.current = true
	else:
		car.chase_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.fly_mode = false
	ui.player_position = Vector2(car.position.x, car.position.z)
	ui.camera_mode = "FIRST PERSON" if car.first_person else "CHASE CAMERA"
	ui.queue_redraw()

func _update_fly(delta: float) -> void:
	var forward := Vector3(-sin(fly_yaw), 0.0, -cos(fly_yaw))
	var right := forward.cross(Vector3.UP).normalized()
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move += forward
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move -= forward
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move += right
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move -= right
	if Input.is_key_pressed(KEY_SPACE):
		move.y += 1.0
	if Input.is_key_pressed(KEY_SHIFT):
		move.y -= 1.0
	if move.length_squared() > 0.0:
		fly_camera.position += move.normalized() * fly_speed * delta
	if not city.terrain_heights.is_empty():
		fly_camera.position.x = clampf(fly_camera.position.x, city.terrain_min_x, city.terrain_max_x)
		fly_camera.position.z = clampf(fly_camera.position.z, city.terrain_min_z, city.terrain_max_z)
		fly_camera.position.y = clampf(fly_camera.position.y, city.sample_height(fly_camera.position.x, fly_camera.position.z) + 0.5, 1000.0)
	_update_fly_camera_rotation()

func _apply_look(relative: Vector2) -> void:
	fly_yaw -= relative.x * 0.002
	fly_pitch = clampf(fly_pitch - relative.y * 0.002, -1.45, 1.45)
	_update_fly_camera_rotation()

func _update_fly_camera_rotation() -> void:
	var direction := Vector3(-sin(fly_yaw) * cos(fly_pitch), sin(fly_pitch), -cos(fly_yaw) * cos(fly_pitch))
	fly_camera.look_at(fly_camera.position + direction, Vector3.UP)
