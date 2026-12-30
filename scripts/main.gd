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
var landmarks: Array = []
var landmark_nodes: Array = []
var current_landmark: int = 0
var objective_text: String = ""
var objective_distance: float = 0.0
var message: String = ""
var message_timer: float = 0.0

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
	_setup_landmarks()
	ui.landmarks = landmarks

func _setup_landmarks() -> void:
	var special = ["church", "chapel", "cathedral", "train_station", "hospital", "townhall"]
	for building in city.buildings:
		if landmarks.size() >= 5:
			break
		if special.has(building["kind"]):
			_add_landmark(building)
	for building in city.buildings:
		if landmarks.size() >= 5:
			break
		if not special.has(building["kind"]):
			_add_landmark(building)
	if not landmarks.is_empty():
		objective_text = landmarks[0]["name"]

func _add_landmark(building: Dictionary) -> void:
	var outline: PackedVector2Array = building["outline"]
	var center := Vector2.ZERO
	for point in outline:
		center += point
	center /= float(outline.size())
	var base_height: float = city.sample_height(center.x, center.y)
	var kind: String = str(building["kind"])
	var height: float = float(building["levels"]) * 3.0
	if kind in ["church", "chapel", "cathedral"]:
		height += 6.0
	var beam_height: float = height + 4.0
	var node := Node3D.new()
	node.position = Vector3(center.x, base_height, center.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffd166")
	material.emission_enabled = true
	material.emission = Color("ffd166")
	material.emission_energy_multiplier = 2.0
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.15
	cylinder.bottom_radius = 0.15
	cylinder.height = beam_height
	cylinder.radial_segments = 8
	beam.mesh = cylinder
	beam.position = Vector3(0.0, beam_height * 0.5, 0.0)
	beam.material_override = material
	node.add_child(beam)
	var sphere := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.6
	sphere_mesh.height = 1.2
	sphere_mesh.radial_segments = 12
	sphere_mesh.rings = 6
	sphere.mesh = sphere_mesh
	sphere.position = Vector3(0.0, beam_height, 0.0)
	sphere.material_override = material
	node.add_child(sphere)
	add_child(node)
	landmarks.append({"name": kind.capitalize() + " " + str(landmarks.size() + 1), "position": node.position, "visited": false})
	landmark_nodes.append(node)

func _update_landmarks() -> void:
	if landmarks.is_empty():
		return
	if current_landmark >= landmarks.size():
		objective_text = "TOUR COMPLETE"
		objective_distance = 0.0
		return
	var landmark: Dictionary = landmarks[current_landmark]
	var player_position: Vector3 = fly_camera.position if fly_mode else car.position
	var flat_player := Vector2(player_position.x, player_position.z)
	var landmark_position: Vector3 = landmark["position"]
	var flat_target := Vector2(landmark_position.x, landmark_position.z)
	objective_distance = flat_player.distance_to(flat_target)
	objective_text = str(landmark["name"])
	if objective_distance <= 25.0:
		landmark["visited"] = true
		_set_landmark_visited(current_landmark)
		current_landmark += 1
		if current_landmark >= landmarks.size():
			message = "TOUR COMPLETE!"
			message_timer = 4.0
			objective_text = "TOUR COMPLETE"
			objective_distance = 0.0
		else:
			message = "VISITED: " + str(landmark["name"])
			message_timer = 2.0

func _set_landmark_visited(index: int) -> void:
	var node: Node3D = landmark_nodes[index]
	for child in node.get_children():
		if child is MeshInstance3D:
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("70e000")
			material.emission_enabled = true
			material.emission = Color("70e000")
			material.emission_energy_multiplier = 1.5
			child.material_override = material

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
	if message_timer > 0.0:
		message_timer = maxf(0.0, message_timer - delta)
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
	_update_landmarks()
	ui_update_timer += delta
	if ui_update_timer >= 0.1:
		ui_update_timer = 0.0
		ui.speed = 0.0 if fly_mode else car.get_speed_kmh()
		ui.car_position = Vector2(car.position.x, car.position.z)
		ui.player_position = Vector2(fly_camera.position.x, fly_camera.position.z) if fly_mode else Vector2(car.position.x, car.position.z)
		ui.fly_mode = fly_mode
		ui.camera_mode = "FLY MODE" if fly_mode else ("FIRST PERSON" if car.first_person else "CHASE CAMERA")
		ui.objective_text = objective_text
		ui.objective_distance = objective_distance
		ui.tour_complete = current_landmark >= landmarks.size()
		ui.message = message
		ui.message_timer = message_timer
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
