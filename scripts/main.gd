extends Node2D

const Track = preload("res://scripts/track.gd")
const Truck = preload("res://scripts/truck.gd")
const Progress = preload("res://scripts/progress.gd")
const Ghost = preload("res://scripts/ghost.gd")
const TRACK_NAMES = ["DIRT DASH", "SKY RAMP", "FINAL NITRO"]

var track
var truck
var progress
var ghost_player
var state: String = "menu"
var current_level: int = 0
var elapsed: float = 0.0
var crashes: int = 0
var next_checkpoint: int = 0
var result_medal: int = 0
var respawn_point: Vector2 = Vector2.ZERO
var respawn_angle: float = 0.0
var camera_pos: Vector2 = Vector2.ZERO
var particles: Array = []
var buttons: Array = []
var touch_controls: Dictionary = {}
var active_touches: Dictionary = {}
var mouse_drive_action: String = ""
var message: String = ""
var message_timer: float = 0.0
var ghost_samples: PackedFloat32Array = PackedFloat32Array()
var ghost_timer: float = 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	progress = Progress.new()
	progress.load_progress()
	track = Track.new()
	track.setup(0)
	truck = Truck.new()
	truck.reset(track.spawn_point(), track.slope_at(120.0))
	ghost_player = Ghost.new()
	rng.randomize()
	_rebuild_buttons()

func _process(delta: float) -> void:
	_update_particles(delta)
	if state == "playing":
		elapsed += delta
		truck.update(delta, track, _read_controls())
		ghost_player.update(delta)
		_record_ghost(delta)
		_handle_pickups()
		_handle_checkpoints()
		_handle_crash()
		_emit_drive_particles()
		if truck.just_flipped:
			message = "FLIP! NITRO +25"
			message_timer = 1.2
		if truck.just_landed and truck.landing_impact > 250.0:
			_spawn_burst(truck.pos + Vector2(0.0, 30.0), track.ground_edge, 8)
		if truck.pos.x >= track.finish_x:
			_finish_race()
		else:
			var target: Vector2 = Vector2(truck.pos.x - 420.0, truck.pos.y - 360.0)
			camera_pos = camera_pos.lerp(target, clampf(delta * 4.5, 0.0, 1.0))
	if message_timer > 0.0:
		message_timer = maxf(0.0, message_timer - delta)
	queue_redraw()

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
				state = "menu"
				_rebuild_buttons()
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
	for button in _drive_buttons():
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
			state = "menu"
			_rebuild_buttons()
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
			state = "menu"
			_rebuild_buttons()
		_:
			if action.begins_with("level_"):
				var index: int = int(action.substr(6))
				if index < progress.unlocked:
					_start_level(index)

func _start_level(index: int) -> void:
	current_level = clampi(index, 0, 2)
	track = Track.new()
	track.setup(current_level)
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
	result_medal = 0
	particles.clear()
	active_touches.clear()
	touch_controls.clear()
	mouse_drive_action = ""
	message = ""
	message_timer = 0.0
	camera_pos = Vector2(respawn_point.x - 420.0, respawn_point.y - 360.0)
	state = "playing"
	_rebuild_buttons()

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
			_spawn_burst(pickup, Color("63e6ff"), 12)

func _handle_checkpoints() -> void:
	while next_checkpoint < track.checkpoints.size() and truck.pos.x >= Vector2(track.checkpoints[next_checkpoint]).x:
		var cp: Vector2 = track.checkpoints[next_checkpoint]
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
		camera_pos = Vector2(respawn_point.x - 420.0, respawn_point.y - 360.0)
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

func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if state == "playing" or state == "paused" or state == "results":
		_draw_world(vp)
	if state == "playing" or state == "paused":
		_draw_hud(vp)
	if state == "playing":
		_draw_drive_buttons(vp)
	match state:
		"menu":
			_draw_menu(vp)
		"levels":
			_draw_levels(vp)
		"paused":
			_draw_pause(vp)
		"results":
			_draw_results(vp)
	_draw_buttons()

func _draw_world(vp: Vector2) -> void:
	_draw_gradient(vp, track.sky_top, track.sky_bottom)
	_draw_parallax(vp)
	_draw_terrain(vp)
	_draw_props(vp)
	_draw_objects(vp)
	_draw_ghost(vp)
	_draw_particles(vp)
	_draw_truck_shape(truck.pos - camera_pos, truck.angle, track.accent, false)

func _draw_gradient(vp: Vector2, top: Color, bottom: Color) -> void:
	var bands: int = 18
	for i in range(bands):
		var t: float = float(i) / float(bands - 1)
		draw_rect(Rect2(0.0, vp.y * t, vp.x, vp.y / float(bands) + 1.0), top.lerp(bottom, t))

func _draw_parallax(vp: Vector2) -> void:
	draw_circle(Vector2(vp.x * 0.82, 120.0), 70.0, Color(1.0, 0.86, 0.55, 0.75))
	var offset: float = fmod(camera_pos.x * 0.18, 240.0)
	var mountains := PackedVector2Array()
	mountains.append(Vector2(-100.0, vp.y))
	var x: float = -100.0
	while x < vp.x + 200.0:
		var world: float = x + offset
		var y: float = 310.0 + sin(world * 0.004) * 55.0 + sin(world * 0.009) * 25.0
		mountains.append(Vector2(x, y))
		x += 80.0
	mountains.append(Vector2(vp.x + 100.0, vp.y))
	draw_colored_polygon(mountains, Color(0.12, 0.16, 0.25, 0.55))

func _draw_terrain(vp: Vector2) -> void:
	var visible := PackedVector2Array()
	for point in track.points:
		var screen_point: Vector2 = point - camera_pos
		if screen_point.x >= -200.0 and screen_point.x <= vp.x + 200.0:
			visible.append(screen_point)
	if visible.is_empty():
		return
	var polygon := PackedVector2Array()
	polygon.append(Vector2(visible[0].x, vp.y + 100.0))
	for point in visible:
		polygon.append(point)
	polygon.append(Vector2(visible[visible.size() - 1].x, vp.y + 100.0))
	draw_colored_polygon(polygon, track.ground_color)
	draw_polyline(visible, track.ground_edge, 6.0, true)

func _draw_props(vp: Vector2) -> void:
	for prop in track.props:
		var world: Vector2 = prop["pos"]
		var screen_x: float = world.x - camera_pos.x
		if screen_x < -100.0 or screen_x > vp.x + 100.0:
			continue
		var base := Vector2(screen_x, track.ground_y(world.x) - camera_pos.y)
		var kind: int = int(prop["kind"])
		if kind == 0:
			draw_rect(Rect2(base.x - 6.0, base.y - 70.0, 12.0, 70.0), Color("4a3225"))
			draw_circle(base + Vector2(0.0, -82.0), 28.0, Color("2d6a4f"))
			draw_circle(base + Vector2(-18.0, -68.0), 20.0, Color("40916c"))
			draw_circle(base + Vector2(18.0, -68.0), 20.0, Color("40916c"))
		elif kind == 1:
			var rock := PackedVector2Array([base + Vector2(-24.0, 0.0), base + Vector2(-16.0, -24.0), base + Vector2(8.0, -32.0), base + Vector2(26.0, -8.0), base + Vector2(20.0, 0.0)])
			draw_colored_polygon(rock, Color("6c757d"))
		else:
			draw_line(base, base + Vector2(0.0, -54.0), Color("adb5bd"), 4.0)
			draw_rect(Rect2(base.x - 20.0, base.y - 70.0, 40.0, 20.0), track.accent)

func _draw_objects(vp: Vector2) -> void:
	for i in range(track.checkpoints.size()):
		var cp: Vector2 = track.checkpoints[i]
		var screen: Vector2 = cp - camera_pos
		if screen.x < -100.0 or screen.x > vp.x + 100.0:
			continue
		var base := Vector2(screen.x, track.ground_y(cp.x) - camera_pos.y)
		draw_line(base, base + Vector2(0.0, -130.0), Color.WHITE, 4.0)
		var flag := PackedVector2Array([base + Vector2(0.0, -130.0), base + Vector2(70.0, -110.0), base + Vector2(0.0, -90.0)])
		var flag_color: Color = Color("70e000") if i < next_checkpoint else Color.WHITE
		draw_colored_polygon(flag, flag_color)
	var finish_screen_x: float = track.finish_x - camera_pos.x
	if finish_screen_x > -100.0 and finish_screen_x < vp.x + 100.0:
		var ground: float = track.ground_y(track.finish_x) - camera_pos.y
		for i in range(8):
			var color: Color = Color.WHITE if i % 2 == 0 else Color("202020")
			draw_rect(Rect2(finish_screen_x, ground - 160.0 + i * 20.0, 18.0, 20.0), color)
		draw_line(Vector2(finish_screen_x + 18.0, ground - 160.0), Vector2(finish_screen_x + 18.0, ground), Color.WHITE, 3.0)
	for i in range(track.pickups.size()):
		if bool(track.collected[i]):
			continue
		var pickup: Vector2 = track.pickups[i] - camera_pos
		pickup.y += sin(elapsed * 4.0 + i) * 8.0
		if pickup.x < -60.0 or pickup.x > vp.x + 60.0:
			continue
		draw_circle(pickup, 18.0, Color("39c6ff"))
		draw_rect(Rect2(pickup.x - 6.0, pickup.y - 25.0, 12.0, 50.0), Color("d9f7ff"))

func _draw_ghost(vp: Vector2) -> void:
	var sample: Dictionary = ghost_player.sample()
	if sample.is_empty():
		return
	var screen: Vector2 = Vector2(sample["pos"]) - camera_pos
	if screen.x < -100.0 or screen.x > vp.x + 100.0:
		return
	_draw_truck_shape(screen, float(sample["angle"]), Color(0.45, 0.85, 1.0, 0.35), true)

func _draw_truck_shape(screen: Vector2, rotation: float, body_color: Color, ghost: bool) -> void:
	draw_set_transform(screen, rotation, Vector2.ONE)
	var wheel_color := Color(0.08, 0.08, 0.08, body_color.a)
	var rim_color := Color(0.65, 0.65, 0.65, body_color.a)
	for x in [-38.0, 38.0]:
		draw_circle(Vector2(x, 20.0), 22.0, wheel_color)
		draw_circle(Vector2(x, 20.0), 10.0, rim_color)
		draw_line(Vector2(x - 14.0, 20.0), Vector2(x + 14.0, 20.0), Color(0.25, 0.25, 0.25, body_color.a), 3.0)
	var body := PackedVector2Array([Vector2(-58.0, 4.0), Vector2(-48.0, -24.0), Vector2(20.0, -30.0), Vector2(58.0, -4.0), Vector2(52.0, 18.0), Vector2(-52.0, 18.0)])
	draw_colored_polygon(body, body_color)
	draw_rect(Rect2(-18.0, -42.0, 42.0, 18.0), Color(0.12, 0.14, 0.17, body_color.a))
	draw_rect(Rect2(-12.0, -38.0, 30.0, 10.0), Color(0.55, 0.79, 0.91, body_color.a))
	draw_circle(Vector2(48.0, -2.0), 5.0, Color(1.0, 0.95, 0.69, body_color.a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_particles(vp: Vector2) -> void:
	for particle in particles:
		var screen: Vector2 = Vector2(particle["pos"]) - camera_pos
		if screen.x < -50.0 or screen.x > vp.x + 50.0:
			continue
		var color: Color = particle["color"]
		color.a = clampf(float(particle["life"]) / float(particle["max_life"]), 0.0, 1.0)
		draw_circle(screen, float(particle["size"]) * color.a + 1.0, color)

func _draw_hud(vp: Vector2) -> void:
	draw_rect(Rect2(20.0, 20.0, 370.0, 158.0), Color(0.0, 0.0, 0.0, 0.48))
	_draw_text_at("TIME  " + _format_time(elapsed), Vector2(36.0, 54.0), 24, Color.WHITE)
	_draw_text_at("%d KM/H" % int(absf(truck.velocity.x) * 0.22), Vector2(36.0, 86.0), 20, Color.WHITE)
	draw_rect(Rect2(36.0, 106.0, 260.0, 22.0), Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(Rect2(36.0, 106.0, 260.0 * truck.nitro / 100.0, 22.0), Color("39c6ff"))
	_draw_text_at("NITRO %d%%" % int(truck.nitro), Vector2(36.0, 154.0), 18, Color.WHITE)
	_draw_text_at("FLIPS %d   CP %d/2   CRASHES %d" % [truck.flips, next_checkpoint, crashes], Vector2(36.0, 174.0), 16, Color.WHITE)
	_draw_text_at(track.title, Vector2(vp.x - 310.0, 52.0), 24, Color.WHITE)
	if ghost_player.active:
		_draw_text_at("GHOST ON", Vector2(vp.x - 310.0, 82.0), 18, Color("73d2de"))
	if message_timer > 0.0:
		_draw_text_center(message, vp.y * 0.24, 32, track.accent)
	if truck.crashed:
		_draw_text_center("CRASHED - RESETTING", vp.y * 0.40, 36, Color("ff4d6d"))

func _drive_buttons() -> Array:
	var vp: Vector2 = get_viewport_rect().size
	return [
		{"action": "brake", "label": "BRAKE", "rect": Rect2(40.0, vp.y - 120.0, 150.0, 80.0)},
		{"action": "pitch_down", "label": "TILT DOWN", "rect": Rect2(205.0, vp.y - 120.0, 160.0, 80.0)},
		{"action": "pitch_up", "label": "TILT UP", "rect": Rect2(vp.x - 365.0, vp.y - 120.0, 150.0, 80.0)},
		{"action": "gas", "label": "GAS", "rect": Rect2(vp.x - 200.0, vp.y - 120.0, 160.0, 80.0)},
		{"action": "nitro", "label": "NITRO", "rect": Rect2(vp.x - 170.0, 100.0, 140.0, 64.0)}
	]

func _draw_drive_buttons(vp: Vector2) -> void:
	for button in _drive_buttons():
		var action: String = str(button["action"])
		var active: bool = bool(touch_controls.get(action, false)) or mouse_drive_action == action
		var rect: Rect2 = button["rect"]
		draw_rect(rect, Color(0.08, 0.08, 0.10, 0.82 if active else 0.52))
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.65), false, 2.0)
		_draw_text_in_rect(str(button["label"]), rect, 18, Color.WHITE)

func _draw_menu(vp: Vector2) -> void:
	_draw_gradient(vp, Color("101820"), Color("e76f51"))
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.22))
	_draw_text_center("NITRO RALLY", 150.0, 64, Color("ffb347"))
	_draw_text_center("GODOT 4.8 CLEAN-ROOM REMASTER", 205.0, 22, Color.WHITE)
	_draw_text_center("Throttle. Pitch. Flip. Boost.", 250.0, 24, Color.WHITE)
	draw_set_transform(Vector2(vp.x * 0.5, 285.0), -0.08, Vector2(1.1, 1.1))
	draw_circle(Vector2(-38.0, 20.0), 22.0, Color("151515"))
	draw_circle(Vector2(38.0, 20.0), 22.0, Color("151515"))
	var body := PackedVector2Array([Vector2(-58.0, 4.0), Vector2(-48.0, -24.0), Vector2(20.0, -30.0), Vector2(58.0, -4.0), Vector2(52.0, 18.0), Vector2(-52.0, 18.0)])
	draw_colored_polygon(body, Color("ffb347"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_text_center("ARROWS / WASD  |  SPACE NITRO  |  ESC PAUSE", vp.y - 36.0, 18, Color(1.0, 1.0, 1.0, 0.85))

func _draw_levels(vp: Vector2) -> void:
	_draw_gradient(vp, Color("101820"), Color("284b63"))
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.45))
	_draw_text_center("SELECT TRACK", 140.0, 48, Color.WHITE)
	_draw_text_center("Complete a track to unlock the next. Beat your best to update the ghost.", 190.0, 22, Color.WHITE)

func _draw_pause(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.62))
	_draw_text_center("PAUSED", 220.0, 52, track.accent)

func _draw_results(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.65))
	draw_rect(Rect2(300.0, 100.0, 680.0, 560.0), Color("182430"))
	_draw_text_center("TRACK COMPLETE", 170.0, 44, track.accent)
	_draw_text_center(track.title, 220.0, 26, Color.WHITE)
	_draw_text_center("TIME  " + _format_time(elapsed), 280.0, 34, Color.WHITE)
	_draw_text_center("MEDAL  " + _medal_name(result_medal), 330.0, 30, _medal_color(result_medal))
	_draw_text_center("FLIPS %d   CRASHES %d" % [truck.flips, crashes], 380.0, 24, Color.WHITE)
	_draw_text_center("BEST  " + _format_time(progress.best_time(current_level)), 430.0, 24, Color.WHITE)

func _draw_buttons() -> void:
	for button in buttons:
		var enabled: bool = bool(button.get("enabled", true))
		var rect: Rect2 = button["rect"]
		var fill: Color = Color("24506e") if enabled else Color("343a40")
		var border: Color = Color(1.0, 1.0, 1.0, 0.65) if enabled else Color(0.5, 0.5, 0.5)
		var text_color: Color = Color.WHITE if enabled else Color(0.65, 0.65, 0.65)
		draw_rect(rect, fill)
		draw_rect(rect, border, false, 2.0)
		if button.has("sublabel"):
			_draw_text_in_rect(str(button["label"]), Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.55)), 21, text_color)
			_draw_text_in_rect(str(button["sublabel"]), Rect2(rect.position + Vector2(0.0, rect.size.y * 0.55), Vector2(rect.size.x, rect.size.y * 0.45)), 16, text_color)
		else:
			_draw_text_in_rect(str(button["label"]), rect, 24, text_color)

func _draw_text_at(text: String, pos: Vector2, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)

func _draw_text_center(text: String, y: float, font_size: int, color: Color) -> void:
	var vp: Vector2 = get_viewport_rect().size
	draw_string(ThemeDB.fallback_font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, vp.x, font_size, color)

func _draw_text_in_rect(text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var y: float = rect.position.y + rect.size.y * 0.5 + font_size * 0.35
	draw_string(ThemeDB.fallback_font, Vector2(rect.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)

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

func _medal_color(medal: int) -> Color:
	match medal:
		3:
			return Color("ffd166")
		2:
			return Color("c0c0c0")
		1:
			return Color("cd7f32")
	return Color.WHITE

func _emit_drive_particles() -> void:
	if truck.boosting and rng.randf() < 0.65:
		var back: Vector2 = truck.pos - Vector2(cos(truck.angle), sin(truck.angle)) * 55.0
		particles.append({"pos": back, "vel": Vector2(-180.0 + rng.randf_range(-40.0, 40.0), rng.randf_range(-60.0, 60.0)), "life": 0.45, "max_life": 0.45, "size": 8.0, "color": Color("ffb347")})
	if truck.on_ground and absf(truck.velocity.x) > 250.0 and rng.randf() < 0.25:
		particles.append({"pos": truck.pos + Vector2(-30.0, 35.0), "vel": Vector2(-80.0, rng.randf_range(-80.0, -20.0)), "life": 0.35, "max_life": 0.35, "size": 5.0, "color": track.ground_edge})

func _spawn_burst(world_pos: Vector2, color: Color, count: int) -> void:
	for i in range(count):
		var angle: float = rng.randf_range(0.0, TAU)
		var speed: float = rng.randf_range(40.0, 180.0)
		particles.append({"pos": world_pos, "vel": Vector2(cos(angle), sin(angle)) * speed, "life": 0.6, "max_life": 0.6, "size": rng.randf_range(3.0, 7.0), "color": color})

func _update_particles(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var particle: Dictionary = particles[i]
		particle["life"] = float(particle["life"]) - delta
		if float(particle["life"]) <= 0.0:
			particles.remove_at(i)
			continue
		particle["pos"] = Vector2(particle["pos"]) + Vector2(particle["vel"]) * delta
		particle["vel"] = Vector2(particle["vel"]) * 0.97
		particles[i] = particle
