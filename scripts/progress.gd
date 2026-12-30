extends RefCounted

const SAVE_PATH: String = "user://nitro_rally_remaster.cfg"

var unlocked: int = 1
var best_times: Dictionary = {}
var medals: Dictionary = {}
var ghosts: Dictionary = {}

func load_progress() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		unlocked = int(config.get_value("progress", "unlocked", 1))
		best_times = config.get_value("progress", "best_times", {})
		medals = config.get_value("progress", "medals", {})
		ghosts = config.get_value("progress", "ghosts", {})
	unlocked = clampi(unlocked, 1, 3)

func save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked", unlocked)
	config.set_value("progress", "best_times", best_times)
	config.set_value("progress", "medals", medals)
	config.set_value("progress", "ghosts", ghosts)
	config.save(SAVE_PATH)

func record_result(level: int, time: float, medal: int, ghost_data: PackedFloat32Array) -> void:
	var key: String = str(level)
	var is_best: bool = not best_times.has(key) or time < float(best_times[key])
	if is_best:
		best_times[key] = time
		if not ghost_data.is_empty():
			ghosts[key] = ghost_data
	medals[key] = maxi(int(medals.get(key, 0)), medal)
	unlocked = maxi(unlocked, mini(level + 2, 3))
	save_progress()

func best_time(level: int) -> float:
	return float(best_times.get(str(level), 0.0))

func medal(level: int) -> int:
	return int(medals.get(str(level), 0))

func ghost(level: int) -> PackedFloat32Array:
	return ghosts.get(str(level), PackedFloat32Array())

func reset_progress() -> void:
	unlocked = 1
	best_times = {}
	medals = {}
	ghosts = {}
	save_progress()
