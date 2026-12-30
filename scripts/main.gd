extends Node3D

const City = preload("res://scripts/city.gd")
const Car = preload("res://scripts/car.gd")
const UI = preload("res://scripts/ui.gd")

var city
var car
var ui
var spawn_position := Vector3.ZERO
var spawn_heading: float = 0.0
var ui_update_timer: float = 0.0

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
	_setup_ui()
	ui.setup_map(city.roads)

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

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = UI.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if car == null or ui == null:
		return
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
		ui.speed = car.get_speed_kmh()
		ui.car_position = Vector2(car.position.x, car.position.z)
		ui.camera_mode = "FIRST PERSON" if car.first_person else "CHASE CAMERA"
		ui.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and car != null:
		if event.keycode == KEY_C:
			car.toggle_camera()
		elif event.keycode == KEY_R:
			car.reset_to(spawn_position, spawn_heading)
