extends CharacterBody3D

var speed: float = 0.0
var heading: float = 0.0
var first_person: bool = true
var first_camera: Camera3D
var chase_camera: Camera3D

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_collision()
	_build_model()
	_build_cameras()

func _build_collision() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 1.2, 4.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.6, 0.0)
	add_child(collision)

func _build_model() -> void:
	_add_box(Vector3(1.8, 0.6, 4.0), Vector3(0.0, 0.65, 0.0), Color("c0392b"))
	_add_box(Vector3(1.7, 0.25, 1.0), Vector3(0.0, 0.9, -1.4), Color("a93226"))
	_add_box(Vector3(1.5, 0.65, 1.8), Vector3(0.0, 1.15, 0.2), Color("20242c"))
	_add_box(Vector3(1.55, 0.12, 1.9), Vector3(0.0, 1.52, 0.2), Color("c0392b"))
	_add_box(Vector3(1.4, 0.18, 0.35), Vector3(0.0, 1.05, -0.75), Color("17202a"))
	for x in [-0.95, 0.95]:
		for z in [-1.3, 1.3]:
			_add_cylinder(0.35, 0.25, Vector3(x, 0.35, z), Color("151515"), Vector3(0.0, 0.0, PI * 0.5))
			_add_cylinder(0.18, 0.27, Vector3(x, 0.35, z), Color("a0a0a0"), Vector3(0.0, 0.0, PI * 0.5))
	for x in [-0.6, 0.6]:
		_add_sphere(Vector3(x, 0.75, -2.02), 0.1, Color("fff3b0"), true)
		_add_sphere(Vector3(x, 0.75, 2.02), 0.08, Color("ff4d4d"), true)

func _build_cameras() -> void:
	first_camera = Camera3D.new()
	first_camera.position = Vector3(0.0, 1.55, 0.2)
	first_camera.fov = 75.0
	first_camera.near = 0.05
	first_camera.far = 5000.0
	first_camera.current = true
	add_child(first_camera)
	chase_camera = Camera3D.new()
	chase_camera.position = Vector3(0.0, 4.0, 8.0)
	chase_camera.rotation = Vector3(-0.25, 0.0, 0.0)
	chase_camera.fov = 60.0
	chase_camera.near = 0.1
	chase_camera.far = 5000.0
	chase_camera.current = false
	add_child(chase_camera)

func drive(delta: float, throttle: float, brake: float, steer: float, handbrake: bool) -> void:
	if handbrake:
		speed = move_toward(speed, 0.0, 25.0 * delta)
	else:
		if throttle > 0.0:
			speed += 12.0 * delta
		if brake > 0.0:
			speed -= 18.0 * delta
		if throttle == 0.0 and brake == 0.0:
			speed = move_toward(speed, 0.0, 4.0 * delta)
	speed = clampf(speed, -8.0, 30.0)
	if absf(speed) > 0.1 and absf(steer) > 0.01:
		var direction: float = 1.0 if speed >= 0.0 else -1.0
		var turn_rate: float = 2.0 if handbrake else 1.2
		heading -= steer * delta * turn_rate * clampf(absf(speed) / 10.0, 0.0, 1.0) * direction
	rotation.y = heading
	var speed_ratio: float = clampf(absf(speed) / 30.0, 0.0, 1.0)
	first_camera.fov = lerpf(75.0, 85.0, speed_ratio)
	chase_camera.fov = lerpf(60.0, 70.0, speed_ratio)
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	velocity = forward * speed
	move_and_slide()
	if get_slide_collision_count() > 0:
		speed = move_toward(speed, 0.0, 25.0 * delta)

func toggle_camera() -> void:
	first_person = not first_person
	first_camera.current = first_person
	chase_camera.current = not first_person

func reset_to(spawn_position: Vector3, spawn_heading: float) -> void:
	position = spawn_position
	heading = spawn_heading
	rotation.y = heading
	speed = 0.0
	velocity = Vector3.ZERO
	first_camera.fov = 75.0
	chase_camera.fov = 60.0

func get_speed_kmh() -> float:
	return absf(speed) * 3.6

func _add_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(mesh, pos, Vector3.ZERO, color)

func _add_cylinder(radius: float, height: float, pos: Vector3, color: Color, rotation: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	_add_mesh(mesh, pos, rotation, color)

func _add_sphere(pos: Vector3, radius: float, color: Color, emissive: bool = false) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_add_mesh(mesh, pos, Vector3.ZERO, color, emissive)

func _add_mesh(mesh: Mesh, pos: Vector3, rotation: Vector3, color: Color, emissive: bool = false) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.rotation = rotation
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	material.metallic = 0.15
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.0
	instance.material_override = material
	add_child(instance)
