extends Node3D

const Track = preload("res://scripts/track.gd")
const Truck = preload("res://scripts/truck.gd")
const Progress = preload("res://scripts/progress.gd")
const Ghost = preload("res://scripts/ghost.gd")
const TrackWorld = preload("res://scripts/world_3d.gd")
const TruckModel = preload("res://scripts/truck_model.gd")
const UI = preload("res://scripts/ui.gd")
const TRACK_NAMES = ["DIRT DASH", "SKY RAMP", "FINAL NITRO"]

var track
var truck
var progress
var ghost_player
var world
var player_model
var ghost_model
var camera: Camera3D
var ui
var sky_material: ProceduralSkyMaterial
var exhaust_particles: CPUParticles3D
var dust_particles: CPUParticles3D
var state: String = "menu"
var current_level: int = 0
var elapsed: float = 0.0
var crashes: int = 0
var next_checkpoint: int = 0
var drawn_checkpoint: int = -1
var result_medal: int = 0
var respawn_point: Vector2 = Vector2.ZERO
var respawn_angle: float = 0.0
var buttons: Array = []
var touch_controls: Dictionary = {}
var active_touches: Dictionary = {}
var mouse_drive_action: String = ""
var message: String = ""
var message_timer: float = 0.0
var ghost_samples: PackedFloat32Array = PackedFloat32Array()
var ghost_timer: float = 0.0
var menu_time: float = 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	progress = Progress.new()
	progress.load_progress()
	_setup_environment()
	_setup_camera()
	world = TrackWorld.new()
	add_child(world)
	_setup_ui()
	rng.randomize()
	_show_menu_scene()

func _setup_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.8, 1.0)
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = true
	add_child(light)

func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.near = 0.1
	camera.far = 1000.0
	camera.current = true
	add_child(camera)

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = UI.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _show_menu_scene() -> void:
	state = "menu"
	track = Track.new()
	track.setup(0)
	world.build(track)
	_update_environment()
	_rebuild_models()
	truck = Truck.new()
	truck.reset(track.spawn_point(), track.slope_at(120.0))
	player_model.position = TrackWorld.to_world(truck.pos)
	player_model.rotation.z = -truck.angle
	ghost_model.visible = false
	var center: Vector3 = TrackWorld.to_world(truck.pos) + Vector3(0.0, 1.0, 0.0)
	camera.position = center + Vector3(-3.0, 3.5, 13.0)
	camera.look_at(center, Vector3.UP)
	_rebuild_buttons()
	_sync_ui()

func _start_level(index: int) -> void:
	current_level = clampi(index, 0, 2)
	track = Track.new()
	track.setup(current_level)
	world.build(track)
	_update_environment()
	_rebuild_models()
	truck = Truck.new()
	respawn_point = track.spawn_point()
	respawn_angle = track.slope_at(120.0)
	truck.reset(respawn_point, respawn_angle)
	ghost_player = Ghost.new()
	var saved_ghost: PackedFloat32Array = progress.ghost(current_level)
	var best: float = progress.best_time(current_level)
	if not saved_ghost.is_empty() and best > 0.0:
		ghost_player.setup(saved_ghost, best)
	ghost_samples = PackedFloat32Array()
	ghost_timer = 0.0
	elapsed = 0.0
	crashes = 0
	next_checkpoint = 0
	drawn_checkpoint = -1
	result_medal = 0
	buttons.clear()
	active_touches.clear()
	touch_controls.clear()
	mouse_drive_action = ""
	message = ""
	message_timer = 0.0
	player_model.position = TrackWorld.to_world(truck.pos)
	player_model.rotation.z = -truck.angle
	ghost_model.visible = ghost_player.active
	var center: Vector3 = TrackWorld.to_world(truck.pos) + Vector3(0.0, 1.0, 0.0)
	camera.position = center + Vector3(-6.0, 4.0, 17.0)
	camera.look_at(center + Vector3(4.0, 0.0, 0.0), Vector3.UP)
	state = "playing"
	_rebuild_buttons()
	_sync_ui()

func _rebuild_models() -> void:
	if is_instance_valid(player_model):
		remove_child(player_model)
		player_model.queue_free()
	if is_instance_valid(ghost_model):
		remove_child(ghost_model)
		ghost_model.queue_free()
	player_model = TruckModel.new()
	add_child(player_model)
	player_model.setup(track.accent, false)
	ghost_model = TruckModel.new()
	add_child(ghost_model)
	ghost_model.setup(Color(0.45, 0.85, 1.0), true)
	ghost_model.visible = false
	_setup_particles()

func _setup_particles() -> void:
	exhaust_particles = CPUParticles3D.new()
	exhaust_particles.amount = 32
	exhaust_particles.lifetime = 0.6
	exhaust_particles.direction = Vector3(-1.0, 0.2, 0.0)
	exhaust_particles.spread = 20.0
	exhaust_particles.gravity = Vector3(0.0, 0.5, 0.0)
	exhaust_particles.initial_velocity_min = 1.0
	exhaust_particles.initial_velocity_max = 3.0
	exhaust_particles.scale_amount_min = 0.08
	exhaust_particles.scale_amount_max = 0.18
	exhaust_particles.color = track.accent
	exhaust_particles.position = Vector3(-1.5, 0.4, 0.0)
	exhaust_particles.emitting = false
	player_model.add_child(exhaust_particles)
	dust_particles = CPUParticles3D.new()
	dust_particles.amount = 24
	dust_particles.lifetime = 0.5
	dust_particles.direction = Vector3(-1.0, 0.5, 0.0)
	dust_particles.spread = 35.0
	dust_particles.gravity = Vector3(0.0, -0.5, 0.0)
	dust_particles.initial_velocity_min = 0.8
	dust_particles.initial_velocity_max = 2.2
	dust_particles.scale_amount_min = 0.06
	dust_particles.scale_amount_max = 0.14
	dust_particles.color = track.ground_edge
	dust_particles.position = Vector3(-1.0, -0.8, 0.0)
	dust_particles.emitting = false
	player_model.add_child(dust_particles)

func _update_environment() -> void:
	sky_material.sky_top_color = track.sky_top
	sky_material.sky_horizon_color = track.sky_bottom
	sky_material.ground_bottom_color = track.ground_color.darkened(0.5)
	sky_material.ground_horizon_color = track.sky_bottom

func _process(delta: float) -> void:
	if state == "playing":
		elapsed += delta
		truck.update(delta, track, _read_controls())
		ghost_player.update(delta)
		_record_ghost(delta)
		_handle_pickups()
		_handle_checkpoints()
		_handle_crash()
		_update_visuals(delta)
		if truck.pos.x >= track.finish_x:
			_finish_race()
		else:
			_follow_camera(delta)
	elif state == "menu":
		menu_time += delta
		var center: Vector3 = TrackWorld.to_world(truck.pos) + Vector3(0.0, 1.0, 0.0)
		camera.position = center + Vector3(-3.0 + sin(menu_time * 0.25) * 2.0, 3.5, 13.0)
		camera.look_at(center, Vector3.UP)
	if message_timer > 0.0:
		message_timer = maxf(0.0, message_timer - delta)
	world.update_pickups(elapsed if state == "playing" else menu_time)
	_sync_ui()

func _update_visuals(delta: float) -> void:
	player_model.position = TrackWorld.to_world(truck.pos)
	player_model.rotation.z = -truck.angle
	player_model.visible = not truck.crashed or int(elapsed * 10.0) % 2 == 0
	exhaust_particles.emitting = truck.boosting
	dust_particles.emitting = truck.on_ground and absf(truck.velocity.x) > 250.0
	ghost_model.visible = ghost_player.active
	if ghost_player.active:
		var sample: Dictionary = ghost_player.sample()
		if not sample.is_empty():
			var sample_pos: Vector2 = sample["pos"]
			ghost_model.position = TrackWorld.to_world(sample_pos)
			ghost_model.rotation.z = -float(sample["angle"])
	if drawn_checkpoint != next_checkpoint:
		drawn_checkpoint = next_checkpoint
		world.set_checkpoint_progress(next_checkpoint)

func _follow_camera(delta: float) -> void:
	var center: Vector3 = TrackWorld.to_world(truck.pos) + Vector3(0.0, 1.0, 0.0)
	var target: Vector3 = center + Vector3(-6.0, 4.0, 17.0)
	camera.position = camera.position.lerp(target, clampf(delta * 4.0, 0.0, 1.0))
	camera.look_at(center + Vector3(4.0, 0.0, 0.0), Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_P:
			if state == "playing":
				state = "paused"
				_rebuild_buttons()
				get_viewport().set_input_as_handled()
			elif state == "paused":
				state = "playing"
				_rebuild_buttons()
				get_viewport().set_input_as_handled()
			elif state == "results" or state == "levels":
				_show_menu_scene()
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R and state == "playing":
			_start_level(current_level)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER and state == "menu":
			_do_action("start")
			get_viewport().set_input_as_handled()
		elif state == "levels":
			if event.keycode == KEY_1:
				_do_action("level_0")
			elif event.keycode == KEY_2:
				_do_action("level_1")
			elif event.keycode == KEY_3:
				_do_action("level_2")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if state == "playing":
			if event.pressed:
				mouse_drive_action = _drive_action_at(event.position)
			else:
				mouse_drive_action = ""
		elif event.pressed:
			_handle_ui_press(event.position)
	elif event is InputEventScreenTouch:
		if state == "playing":
			if event.pressed:
				var action: String = _drive_action_at(event.position)
				if action != "":
					active_touches[event.index] = action
			else:
				active_touches.erase(event.index)
			_refresh_touch_controls()
		elif event.pressed:
			_handle_ui_press(event.position)
	elif event is InputEventScreenDrag and state == "playing":
		if active_touches.has(event.index):
			var action: String = _drive_action_at(event.position)
			if action == "":
				active_touches.erase(event.index)
			else:
				active_touches[event.index] = action
			_refresh_touch_controls()

func _read_controls() -> Dictionary:
	return {
		"throttle": 1.0 if _control_active("gas") else 0.0,
		"brake": 1.0 if _control_active("brake") else 0.0,
		"pitch": (-1.0 if _control_active("pitch_up") else 0.0) + (1.0 if _control_active("pitch_down") else 0.0),
		"nitro": _control_active("nitro")
	}

func _control_active(action: String) -> bool:
	if bool(touch_controls.get(action, false)) or mouse_drive_action == action:
		return true
	match action:
		"gas":
			return Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
		"brake":
			return Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
		"pitch_up":
			return Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
		"pitch_down":
			return Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)
		"nitro":
			return Input.is_key_pressed(KEY_SPACE)
	return false

func _handle_ui_press(pos: Vector2) -> void:
	for button in buttons:
		if not bool(button.get("enabled", true)):
			continue
		var rect: Rect2 = button["rect"]
		if rect.has_point(pos):
			_do_action(str(button["action"]))
			return

func _drive_action_at(pos: Vector2) -> String:
	for button in ui.drive_buttons():
		var rect: Rect2 = button["rect"]
		if rect.has_point(pos):
			return str(button["action"])
	return ""

func _refresh_touch_controls() -> void:
	touch_controls = {"gas": false, "brake": false, "pitch_up": false, "pitch_down": false, "nitro": false}
	for index in active_touches:
		var action: String = str(active_touches[index])
		touch_controls[action] = true

func _do_action(action: String) -> void:
	match action:
		"start":
			_start_level(clampi(progress.unlocked - 1, 0, 2))
		"levels":
			state = "levels"
			_rebuild_buttons()
		"back":
			_show_menu_scene()
		"reset":
			progress.reset_progress()
			_rebuild_buttons()
		"retry":
			_start_level(current_level)
		"next":
			_start_level(mini(current_level + 1, 2))
		"resume":
			state = "playing"
			_rebuild_buttons()
		"menu":
			_show_menu_scene()
		_:
			if action.begins_with("level_"):
				var index: int = int(action.substr(6))
				if index < progress.unlocked:
					_start_level(index)

func _finish_race() -> void:
	ghost_samples.append(truck.pos.x)
	ghost_samples.append(truck.pos.y)
	ghost_samples.append(truck.angle)
	if elapsed <= track.gold_time:
		result_medal = 3
	elif elapsed <= track.silver_time:
		result_medal = 2
	elif elapsed <= track.bronze_time:
		result_medal = 1
	else:
		result_medal = 0
	progress.record_result(current_level, elapsed, result_medal, ghost_samples)
	state = "results"
	_rebuild_buttons()
	_sync_ui()

func _record_ghost(delta: float) -> void:
	ghost_timer += delta
	if ghost_timer >= 0.08:
		ghost_timer = 0.0
		ghost_samples.append(truck.pos.x)
		ghost_samples.append(truck.pos.y)
		ghost_samples.append(truck.angle)

func _handle_pickups() -> void:
	for i in range(track.pickups.size()):
		if bool(track.collected[i]):
			continue
		var pickup: Vector2 = track.pickups[i]
		if truck.pos.distance_to(pickup) < 54.0:
			track.collected[i] = true
			truck.nitro = minf(100.0, truck.nitro + 20.0)
			message = "NITRO +20"
			message_timer = 1.0

func _handle_checkpoints() -> void:
	while next_checkpoint < track.checkpoints.size():
		var cp: Vector2 = track.checkpoints[next_checkpoint]
		if truck.pos.x < cp.x:
			break
		respawn_point = Vector2(cp.x, track.ground_y(cp.x) - 44.0)
		respawn_angle = track.slope_at(cp.x)
		next_checkpoint += 1
		message = "CHECKPOINT"
		message_timer = 1.2

func _handle_crash() -> void:
	if truck.crashed and truck.crash_timer <= 0.0:
		crashes += 1
		truck.reset(respawn_point, respawn_angle)
		truck.nitro = maxf(truck.nitro, 30.0)
		message = "RESET TO CHECKPOINT"
		message_timer = 1.2

func _rebuild_buttons() -> void:
	buttons = []
	match state:
		"menu":
			buttons = [
				{"rect": Rect2(440.0, 330.0, 400.0, 64.0), "label": "START RACE", "action": "start"},
				{"rect": Rect2(440.0, 410.0, 400.0, 64.0), "label": "SELECT TRACK", "action": "levels"},
				{"rect": Rect2(440.0, 490.0, 400.0, 64.0), "label": "RESET PROGRESS", "action": "reset"}
			]
		"levels":
			for i in range(3):
				var enabled: bool = i < progress.unlocked
				var subtitle: String = "LOCKED"
				if enabled:
					var best: float = progress.best_time(i)
					if best > 0.0:
						subtitle = _format_time(best) + "  " + _medal_name(progress.medal(i))
					else:
						subtitle = "READY"
				buttons.append({"rect": Rect2(170.0 + i * 320.0, 250.0, 280.0, 190.0), "label": str(i + 1) + "  " + TRACK_NAMES[i], "sublabel": subtitle, "action": "level_" + str(i), "enabled": enabled})
			buttons.append({"rect": Rect2(440.0, 540.0, 400.0, 64.0), "label": "BACK", "action": "back"})
		"paused":
			buttons = [
				{"rect": Rect2(440.0, 300.0, 400.0, 64.0), "label": "RESUME", "action": "resume"},
				{"rect": Rect2(440.0, 380.0, 400.0, 64.0), "label": "RESTART", "action": "retry"},
				{"rect": Rect2(440.0, 460.0, 400.0, 64.0), "label": "MENU", "action": "menu"}
			]
		"results":
			buttons.append({"rect": Rect2(330.0, 500.0, 280.0, 64.0), "label": "RETRY", "action": "retry"})
			if current_level < 2 and current_level + 1 < progress.unlocked:
				buttons.append({"rect": Rect2(630.0, 500.0, 280.0, 64.0), "label": "NEXT TRACK", "action": "next"})
			buttons.append({"rect": Rect2(480.0, 580.0, 320.0, 64.0), "label": "MENU", "action": "menu"})

func _sync_ui() -> void:
	if ui == null:
		return
	ui.state = state
	ui.buttons = buttons
	ui.track_title = track.title
	ui.elapsed = elapsed
	ui.speed = absf(truck.velocity.x)
	ui.nitro = truck.nitro
	ui.flips = truck.flips
	ui.next_checkpoint = next_checkpoint
	ui.crashes = crashes
	ui.message = message
	ui.message_timer = message_timer
	ui.result_medal = result_medal
	ui.best_time = progress.best_time(current_level)
	ui.ghost_active = ghost_player.active if ghost_player != null else false
	ui.accent = track.accent
	ui.queue_redraw()

func _format_time(time: float) -> String:
	var minutes: int = int(time / 60.0)
	var seconds: float = fmod(time, 60.0)
	return "%02d:%05.2f" % [minutes, seconds]

func _medal_name(medal: int) -> String:
	match medal:
		3:
			return "GOLD"
		2:
			return "SILVER"
		1:
			return "BRONZE"
	return "FINISHED"
