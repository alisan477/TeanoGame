extends Control

var state: String = "menu"
var buttons: Array = []
var track_title: String = ""
var elapsed: float = 0.0
var speed: float = 0.0
var nitro: float = 0.0
var flips: int = 0
var next_checkpoint: int = 0
var crashes: int = 0
var message: String = ""
var message_timer: float = 0.0
var result_medal: int = 0
var best_time: float = 0.0
var ghost_active: bool = false
var accent: Color = Color("ffb347")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func drive_buttons() -> Array:
	return [
		{"action": "brake", "label": "BRAKE", "rect": Rect2(40.0, size.y - 120.0, 150.0, 80.0)},
		{"action": "pitch_down", "label": "TILT DOWN", "rect": Rect2(205.0, size.y - 120.0, 160.0, 80.0)},
		{"action": "pitch_up", "label": "TILT UP", "rect": Rect2(size.x - 365.0, size.y - 120.0, 150.0, 80.0)},
		{"action": "gas", "label": "GAS", "rect": Rect2(size.x - 200.0, size.y - 120.0, 160.0, 80.0)},
		{"action": "nitro", "label": "NITRO", "rect": Rect2(size.x - 170.0, 100.0, 140.0, 64.0)}
	]

func _draw() -> void:
	if state == "playing" or state == "paused":
		_draw_hud()
	if state == "playing":
		_draw_drive_buttons()
	match state:
		"menu":
			_draw_menu()
		"levels":
			_draw_levels()
		"paused":
			_draw_pause()
		"results":
			_draw_results()
	_draw_buttons()

func _draw_hud() -> void:
	draw_rect(Rect2(20.0, 20.0, 370.0, 158.0), Color(0.0, 0.0, 0.0, 0.55))
	_draw_text_at("TIME  " + _format_time(elapsed), Vector2(36.0, 54.0), 24, Color.WHITE)
	_draw_text_at("%d KM/H" % int(speed * 0.22), Vector2(36.0, 86.0), 20, Color.WHITE)
	draw_rect(Rect2(36.0, 106.0, 260.0, 22.0), Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(Rect2(36.0, 106.0, 260.0 * nitro / 100.0, 22.0), Color("39c6ff"))
	_draw_text_at("NITRO %d%%" % int(nitro), Vector2(36.0, 154.0), 18, Color.WHITE)
	_draw_text_at("FLIPS %d   CP %d/2   CRASHES %d" % [flips, next_checkpoint, crashes], Vector2(36.0, 174.0), 16, Color.WHITE)
	_draw_text_at(track_title, Vector2(size.x - 310.0, 52.0), 24, Color.WHITE)
	if ghost_active:
		_draw_text_at("GHOST ON", Vector2(size.x - 310.0, 82.0), 18, Color("73d2de"))
	if message_timer > 0.0:
		_draw_text_center(message, size.y * 0.24, 32, accent)

func _draw_drive_buttons() -> void:
	for button in drive_buttons():
		var rect: Rect2 = button["rect"]
		draw_rect(rect, Color(0.08, 0.08, 0.10, 0.62))
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.65), false, 2.0)
		_draw_text_in_rect(str(button["label"]), rect, 18, Color.WHITE)

func _draw_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.35))
	_draw_text_center("NITRO RALLY", 150.0, 64, Color("ffb347"))
	_draw_text_center("GODOT 4.8 3D CLEAN-ROOM REMASTER", 205.0, 22, Color.WHITE)
	_draw_text_center("Throttle. Pitch. Flip. Boost.", 250.0, 24, Color.WHITE)
	_draw_text_center("ARROWS / WASD  |  SPACE NITRO  |  ESC PAUSE", size.y - 36.0, 18, Color(1.0, 1.0, 1.0, 0.85))

func _draw_levels() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.55))
	_draw_text_center("SELECT TRACK", 140.0, 48, Color.WHITE)
	_draw_text_center("Complete a track to unlock the next. Beat your best to update the ghost.", 190.0, 22, Color.WHITE)

func _draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.62))
	_draw_text_center("PAUSED", 220.0, 52, accent)

func _draw_results() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.65))
	draw_rect(Rect2(300.0, 100.0, 680.0, 560.0), Color("182430"))
	_draw_text_center("TRACK COMPLETE", 170.0, 44, accent)
	_draw_text_center(track_title, 220.0, 26, Color.WHITE)
	_draw_text_center("TIME  " + _format_time(elapsed), 280.0, 34, Color.WHITE)
	_draw_text_center("MEDAL  " + _medal_name(result_medal), 330.0, 30, _medal_color(result_medal))
	_draw_text_center("FLIPS %d   CRASHES %d" % [flips, crashes], 380.0, 24, Color.WHITE)
	_draw_text_center("BEST  " + _format_time(best_time), 430.0, 24, Color.WHITE)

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
	draw_string(ThemeDB.fallback_font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)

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
