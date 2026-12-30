extends Node3D

var body_color: Color = Color("ffb347")
var ghost: bool = false

func setup(color: Color, is_ghost: bool) -> void:
	body_color = color
	ghost = is_ghost
	_build()

func _build() -> void:
	_add_box(Vector3(2.8, 0.7, 1.4), Vector3(0.0, 0.25, 0.0), body_color)
	_add_box(Vector3(1.25, 0.7, 1.1), Vector3(-0.25, 0.85, 0.0), body_color.darkened(0.12))
	_add_box(Vector3(1.05, 0.45, 1.12), Vector3(-0.25, 0.92, 0.0), Color("20242c"))
	_add_box(Vector3(0.9, 0.35, 1.2), Vector3(0.95, 0.55, 0.0), body_color.lightened(0.08))
	_add_box(Vector3(0.12, 0.35, 1.0), Vector3(1.43, 0.25, 0.0), Color("20242c"))
	_add_box(Vector3(0.18, 0.18, 1.8), Vector3(-1.0, -0.05, 0.0), Color("4a4a4a"))
	_add_box(Vector3(0.18, 0.18, 1.8), Vector3(1.0, -0.05, 0.0), Color("4a4a4a"))
	_add_box(Vector3(0.5, 0.12, 1.2), Vector3(-0.25, 1.28, 0.0), Color("20242c"))
	_add_sphere(Vector3(-0.25, 1.02, 0.0), 0.18, Color("d9a066"))
	for z in [-0.85, 0.85]:
		_add_wheel(Vector3(-1.0, -0.33, z))
		_add_wheel(Vector3(1.0, -0.33, z))
	for z in [-0.45, 0.45]:
		_add_sphere(Vector3(1.45, 0.45, z), 0.1, Color("fff3b0"), true)
		_add_sphere(Vector3(-1.43, 0.35, z), 0.08, Color("ff4d4d"), true)
	_add_cylinder(0.09, 0.7, Vector3(-1.25, 0.55, 0.45), Color("4a4a4a"), Vector3(0.0, 0.0, PI * 0.5))
	_add_cylinder(0.09, 0.7, Vector3(-1.25, 0.55, -0.45), Color("4a4a4a"), Vector3(0.0, 0.0, PI * 0.5))

func _add_wheel(pos: Vector3) -> void:
	_add_cylinder(0.55, 0.35, pos, Color("151515"), Vector3(PI * 0.5, 0.0, 0.0), 16)
	_add_cylinder(0.28, 0.37, pos, Color("a0a0a0"), Vector3(PI * 0.5, 0.0, 0.0), 12)

func _add_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(mesh, pos, Vector3.ZERO, color)

func _add_cylinder(radius: float, height: float, pos: Vector3, color: Color, rotation: Vector3, segments: int = 12) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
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
	material.roughness = 0.75
	material.metallic = 0.15
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.0
	if ghost:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(color.r, color.g, color.b, 0.35)
	instance.material_override = material
	add_child(instance)
