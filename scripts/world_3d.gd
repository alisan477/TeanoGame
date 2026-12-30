extends Node3D

const PIXELS_PER_UNIT: float = 50.0
const Y_OFFSET: float = 600.0
const TRACK_HALF_WIDTH: float = 4.0

var track
var pickup_nodes: Array = []
var checkpoint_flags: Array = []

static func to_world(p: Vector2) -> Vector3:
	return Vector3(p.x / PIXELS_PER_UNIT, (Y_OFFSET - p.y) / PIXELS_PER_UNIT, 0.0)

func build(track_data) -> void:
	track = track_data
	for child in get_children():
		remove_child(child)
		child.queue_free()
	pickup_nodes.clear()
	checkpoint_flags.clear()
	_build_terrain()
	_build_props()
	_build_checkpoints()
	_build_finish()
	_build_pickups()

func update_pickups(time: float) -> void:
	for entry in pickup_nodes:
		var index: int = int(entry["index"])
		var node: Node3D = entry["node"]
		node.visible = not bool(track.collected[index])
		node.position = Vector3(entry["base"]) + Vector3(0.0, sin(time * 4.0 + index) * 0.15, 0.0)
		node.rotation.y = time * 2.0

func set_checkpoint_progress(count: int) -> void:
	for i in range(checkpoint_flags.size()):
		var flag: MeshInstance3D = checkpoint_flags[i]
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("70e000") if i < count else Color.WHITE
		material.roughness = 0.7
		flag.material_override = material

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: PackedVector2Array = track.points
	for i in range(points.size() - 1):
		var p0: Vector2 = points[i]
		var p1: Vector2 = points[i + 1]
		var a := to_world(p0)
		var b := to_world(p0)
		var c := to_world(p1)
		var d := to_world(p1)
		a.z = -TRACK_HALF_WIDTH
		b.z = TRACK_HALF_WIDTH
		c.z = -TRACK_HALF_WIDTH
		d.z = TRACK_HALF_WIDTH
		_triangle(st, a, b, c, Vector3.UP, track.ground_color)
		_triangle(st, b, d, c, Vector3.UP, track.ground_color)
		var a_bottom := a
		var b_bottom := b
		var c_bottom := c
		var d_bottom := d
		a_bottom.y -= 2.0
		b_bottom.y -= 2.0
		c_bottom.y -= 2.0
		d_bottom.y -= 2.0
		var side_color: Color = track.ground_color.darkened(0.35)
		_triangle(st, b, d, b_bottom, Vector3(0.0, 0.0, 1.0), side_color)
		_triangle(st, d, d_bottom, b_bottom, Vector3(0.0, 0.0, 1.0), side_color)
		_triangle(st, a, a_bottom, c, Vector3(0.0, 0.0, -1.0), side_color)
		_triangle(st, c, a_bottom, c_bottom, Vector3(0.0, 0.0, -1.0), side_color)
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	add_child(instance)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(color)
	st.add_vertex(c)

func _build_props() -> void:
	for prop in track.props:
		var prop_pos: Vector2 = prop["pos"]
		var base := to_world(prop_pos)
		base.z = -3.0
		var kind: int = int(prop["kind"])
		if kind == 0:
			_add_cylinder(0.18, 1.4, base + Vector3(0.0, 0.7, 0.0), Color("4a3225"))
			_add_sphere(0.8, base + Vector3(0.0, 1.8, 0.0), Color("2d6a4f"))
			_add_sphere(0.55, base + Vector3(-0.45, 1.55, 0.0), Color("40916c"))
			_add_sphere(0.55, base + Vector3(0.45, 1.55, 0.0), Color("40916c"))
		elif kind == 1:
			var rock := _add_sphere(0.65, base + Vector3(0.0, 0.35, 0.0), Color("6c757d"))
			rock.scale = Vector3(1.2, 0.7, 1.0)
		else:
			_add_cylinder(0.06, 1.2, base + Vector3(0.0, 0.6, 0.0), Color("adb5bd"))
			_add_box(Vector3(0.8, 0.4, 0.08), base + Vector3(0.0, 1.25, 0.0), track.accent)

func _build_checkpoints() -> void:
	for i in range(track.checkpoints.size()):
		var cp: Vector2 = track.checkpoints[i]
		var base := to_world(cp)
		_add_cylinder(0.06, 3.0, base + Vector3(0.0, 1.5, 0.0), Color.WHITE)
		var flag := _add_box(Vector3(1.2, 0.7, 0.08), base + Vector3(0.6, 2.7, 0.0), Color.WHITE)
		checkpoint_flags.append(flag)
	set_checkpoint_progress(0)

func _build_finish() -> void:
	var finish_pos := Vector2(track.finish_x, track.ground_y(track.finish_x))
	var base := to_world(finish_pos)
	_add_cylinder(0.08, 3.5, base + Vector3(0.0, 1.75, -TRACK_HALF_WIDTH), Color.WHITE)
	_add_cylinder(0.08, 3.5, base + Vector3(0.0, 1.75, TRACK_HALF_WIDTH), Color.WHITE)
	for i in range(8):
		var color: Color = Color.WHITE if i % 2 == 0 else Color("202020")
		_add_box(Vector3(0.15, 0.8, 1.0), base + Vector3(0.0, 3.1, -3.5 + i), color)

func _build_pickups() -> void:
	for i in range(track.pickups.size()):
		var pickup: Vector2 = track.pickups[i]
		var node := Node3D.new()
		node.position = to_world(pickup)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.35
		mesh.bottom_radius = 0.35
		mesh.height = 0.8
		mesh.radial_segments = 12
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("39c6ff")
		material.emission_enabled = true
		material.emission = Color("39c6ff")
		material.emission_energy_multiplier = 1.5
		instance.material_override = material
		node.add_child(instance)
		add_child(node)
		pickup_nodes.append({"node": node, "base": node.position, "index": i})

func _add_box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(mesh, pos, color)

func _add_cylinder(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return _add_mesh(mesh, pos, color)

func _add_sphere(radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _add_mesh(mesh, pos, color)

func _add_mesh(mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	instance.material_override = material
	add_child(instance)
	return instance
