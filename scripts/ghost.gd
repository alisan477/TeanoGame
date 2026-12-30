extends RefCounted

var samples: PackedFloat32Array = PackedFloat32Array()
var duration: float = 0.0
var time: float = 0.0
var active: bool = false

func setup(data: PackedFloat32Array, race_duration: float) -> void:
	samples = data
	duration = maxf(race_duration, 0.001)
	time = 0.0
	active = samples.size() >= 6

func update(delta: float) -> void:
	if active:
		time = minf(time + delta, duration)

func sample() -> Dictionary:
	if not active:
		return {}
	var frame_count: int = int(samples.size() / 3)
	if frame_count < 2:
		return {}
	var index: float = clampf(time / duration, 0.0, 1.0) * float(frame_count - 1)
	var first: int = int(floor(index))
	var second: int = mini(first + 1, frame_count - 1)
	var blend: float = index - first
	var a := Vector2(samples[first * 3], samples[first * 3 + 1])
	var b := Vector2(samples[second * 3], samples[second * 3 + 1])
	var angle_a: float = samples[first * 3 + 2]
	var angle_b: float = samples[second * 3 + 2]
	return {"pos": a.lerp(b, blend), "angle": lerp_angle(angle_a, angle_b, blend)}
