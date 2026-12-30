extends RefCounted

const GRAVITY: float = 1500.0
const ENGINE: float = 540.0
const BRAKE: float = 720.0
const MAX_SPEED: float = 520.0
const NITRO_MAX_SPEED: float = 780.0
const NITRO_ACCEL: float = 920.0
const NITRO_DRAIN: float = 28.0
const GROUND_OFFSET: float = 44.0

var pos: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var angle: float = 0.0
var angular_velocity: float = 0.0
var on_ground: bool = true
var nitro: float = 40.0
var flips: int = 0
var flip_accum: float = 0.0
var airborne_time: float = 0.0
var crashed: bool = false
var crash_timer: float = 0.0
var boosting: bool = false
var just_landed: bool = false
var just_flipped: bool = false
var landing_impact: float = 0.0

func reset(spawn: Vector2, spawn_angle: float) -> void:
	pos = spawn
	velocity = Vector2.ZERO
	angle = spawn_angle
	angular_velocity = 0.0
	on_ground = true
	crashed = false
	crash_timer = 0.0
	flip_accum = 0.0
	airborne_time = 0.0
	boosting = false
	just_landed = false
	just_flipped = false
	landing_impact = 0.0

func update(delta: float, track, controls: Dictionary) -> void:
	boosting = false
	just_landed = false
	just_flipped = false
	if crashed:
		crash_timer = maxf(0.0, crash_timer - delta)
		return
	var throttle: float = clampf(float(controls.get("throttle", 0.0)), 0.0, 1.0)
	var brake: float = clampf(float(controls.get("brake", 0.0)), 0.0, 1.0)
	var pitch: float = clampf(float(controls.get("pitch", 0.0)), -1.0, 1.0)
	var use_nitro: bool = bool(controls.get("nitro", false))
	if on_ground:
		_update_ground(delta, track, throttle, brake, use_nitro)
	else:
		_update_air(delta, track, pitch, use_nitro)

func _update_ground(delta: float, track, throttle: float, brake: float, use_nitro: bool) -> void:
	var slope: float = track.slope_at(pos.x)
	angle = lerp_angle(angle, slope, clampf(delta * 12.0, 0.0, 1.0))
	angular_velocity = 0.0
	if throttle > 0.0:
		velocity.x += ENGINE * throttle * delta
	if brake > 0.0:
		if velocity.x > 10.0:
			velocity.x -= BRAKE * brake * delta
		else:
			velocity.x -= ENGINE * 0.5 * brake * delta
	velocity.x += sin(slope) * GRAVITY * 0.28 * delta
	var drag: float = 18.0 if throttle > 0.0 or brake > 0.0 else 80.0
	velocity.x = move_toward(velocity.x, 0.0, drag * delta)
	var max_speed: float = MAX_SPEED
	if use_nitro and nitro > 0.0 and velocity.x > 0.0:
		boosting = true
		velocity.x += NITRO_ACCEL * delta
		nitro = maxf(0.0, nitro - NITRO_DRAIN * delta)
		max_speed = NITRO_MAX_SPEED
	velocity.x = clampf(velocity.x, -170.0, max_speed)
	velocity.y = slope * velocity.x
	pos += velocity * delta
	var ground: float = track.ground_y(pos.x)
	var new_slope: float = track.slope_at(pos.x)
	if pos.y + GROUND_OFFSET < ground - 8.0 and absf(velocity.x) > 90.0:
		on_ground = false
		airborne_time = 0.0
		flip_accum = 0.0
		angular_velocity = 0.0
	else:
		pos.y = ground - GROUND_OFFSET
		velocity.y = new_slope * velocity.x
		angle = lerp_angle(angle, new_slope, clampf(delta * 14.0, 0.0, 1.0))

func _update_air(delta: float, track, pitch: float, use_nitro: bool) -> void:
	airborne_time += delta
	velocity.y += GRAVITY * delta
	if absf(pitch) > 0.01:
		angular_velocity = move_toward(angular_velocity, pitch * 3.4, 10.0 * delta)
	else:
		angular_velocity = move_toward(angular_velocity, 0.0, 2.0 * delta)
	angle = wrapf(angle + angular_velocity * delta, -PI, PI)
	flip_accum += absf(angular_velocity * delta)
	if flip_accum >= TAU:
		var count: int = int(flip_accum / TAU)
		flips += count
		flip_accum -= count * TAU
		nitro = minf(100.0, nitro + 25.0 * count)
		just_flipped = true
	if use_nitro and nitro > 0.0:
		boosting = true
		velocity.x += NITRO_ACCEL * 0.55 * delta
		nitro = maxf(0.0, nitro - NITRO_DRAIN * delta)
		velocity.x = minf(velocity.x, NITRO_MAX_SPEED)
	pos += velocity * delta
	var ground: float = track.ground_y(pos.x)
	var slope: float = track.slope_at(pos.x)
	if pos.y + GROUND_OFFSET >= ground:
		var impact: float = velocity.y - slope * velocity.x
		landing_impact = impact
		pos.y = ground - GROUND_OFFSET
		var difference: float = wrapf(angle - slope, -PI, PI)
		if absf(difference) > 1.8 or impact > 2400.0:
			crashed = true
			crash_timer = 1.1
			velocity = Vector2.ZERO
			angular_velocity = 0.0
		else:
			on_ground = true
			just_landed = true
			angle = slope
			angular_velocity = 0.0
			velocity.y = slope * velocity.x
	elif pos.y > ground + 500.0 or pos.x < -150.0:
		crashed = true
		crash_timer = 1.1
		velocity = Vector2.ZERO
		angular_velocity = 0.0
