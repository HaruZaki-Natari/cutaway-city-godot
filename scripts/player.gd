class_name PlayerAvatar
extends Node3D
##
## Lightweight low-poly avatar for walking around the 3D open-world map.
## Manual AABB collision via CityMap (no rigid bodies -> no jitter on mobile).
##

var map: CityMap
var radius := 0.45
var speed := 7.5
var velocity := Vector3.ZERO
var move_input := Vector2.ZERO
var walk_time := 0.0
var facing := Vector2(0.0, 1.0)

var rig: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D

var box_mesh := BoxMesh.new()
var cyl_mesh := CylinderMesh.new()
var sphere_mesh := SphereMesh.new()


func _ready() -> void:
	box_mesh.size = Vector3.ONE
	cyl_mesh.top_radius = 0.5
	cyl_mesh.bottom_radius = 0.5
	cyl_mesh.height = 1.0
	cyl_mesh.radial_segments = 8
	sphere_mesh.radius = 0.5
	sphere_mesh.height = 1.0
	sphere_mesh.radial_segments = 8
	sphere_mesh.rings = 5
	_build_avatar()


func _mat(col: Color, rough: float = 0.85, unshaded: bool = false, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = pos
	n.scale = size
	parent.add_child(n)
	return n


func _build_avatar() -> void:
	rig = Node3D.new()
	add_child(rig)

	# Soft contact shadow on the ground.
	_add(self, cyl_mesh, Vector3(0, 0.19, 0), Vector3(1.15, 0.02, 1.15),
		_mat(Color(0.03, 0.04, 0.07), 1.0, true, 0.35))

	var skin := _mat(Color(0.91, 0.71, 0.55))
	var jacket := _mat(Color(0.91, 0.35, 0.31))
	var pants := _mat(Color(0.18, 0.24, 0.34))
	var pack := _mat(Color(0.20, 0.44, 0.44))
	var hair := _mat(Color(0.14, 0.16, 0.23))
	var accent := _mat(Color(0.36, 0.94, 0.85), 0.4)

	left_leg = _add(rig, box_mesh, Vector3(-0.17, 0.40, 0), Vector3(0.24, 0.72, 0.26), pants)
	right_leg = _add(rig, box_mesh, Vector3(0.17, 0.40, 0), Vector3(0.24, 0.72, 0.26), pants)
	_add(rig, box_mesh, Vector3(0, 1.15, 0), Vector3(0.68, 0.86, 0.42), jacket)
	_add(rig, box_mesh, Vector3(0, 1.18, -0.32), Vector3(0.52, 0.62, 0.24), pack)
	left_arm = _add(rig, box_mesh, Vector3(-0.46, 1.12, 0), Vector3(0.20, 0.66, 0.22), jacket)
	right_arm = _add(rig, box_mesh, Vector3(0.46, 1.12, 0), Vector3(0.20, 0.66, 0.22), jacket)
	_add(rig, sphere_mesh, Vector3(0, 1.90, 0), Vector3(0.56, 0.56, 0.56), skin)
	_add(rig, box_mesh, Vector3(0, 2.13, -0.02), Vector3(0.60, 0.20, 0.60), hair)
	_add(rig, box_mesh, Vector3(0, 2.02, 0.27), Vector3(0.42, 0.12, 0.12), accent)


func set_input(dir: Vector2) -> void:
	move_input = dir.limit_length(1.0)


func _physics_process(delta: float) -> void:
	if map == null:
		return
	var target := Vector3(move_input.x, 0.0, move_input.y) * speed
	velocity = velocity.lerp(target, clampf(delta * 12.0, 0.0, 1.0))
	global_position = map.resolve_move(global_position, velocity, delta, radius)

	var moving: bool = move_input.length_squared() > 0.01
	if moving:
		walk_time += delta * 10.0
		facing = Vector2(velocity.x, velocity.z).normalized()
		var angle := atan2(facing.x, facing.y)
		rig.rotation.y = lerp_angle(rig.rotation.y, angle, clampf(delta * 14.0, 0.0, 1.0))
		var swing: float = sin(walk_time) * 0.22
		left_leg.position.z = swing
		right_leg.position.z = -swing
		left_arm.position.z = -swing * 0.75
		right_arm.position.z = swing * 0.75
		rig.position.y = absf(sin(walk_time)) * 0.05
	else:
		var s: float = clampf(delta * 12.0, 0.0, 1.0)
		left_leg.position.z = lerpf(left_leg.position.z, 0.0, s)
		right_leg.position.z = lerpf(right_leg.position.z, 0.0, s)
		left_arm.position.z = lerpf(left_arm.position.z, 0.0, s)
		right_arm.position.z = lerpf(right_arm.position.z, 0.0, s)
		rig.position.y = lerpf(rig.position.y, 0.0, s)
