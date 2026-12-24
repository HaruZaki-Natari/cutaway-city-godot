class_name CityMap
extends Node3D
##
## Procedural 3D open-world city map (Stage 1: map only).
## Chunk-streamed around the player, deterministic by coordinate,
## mobile-friendly: shared unit meshes, MultiMesh windows/glows, manual AABB collision.
##

const CELL := 30.0
const CHUNK_CELLS := 2
const CHUNK_SIZE := CELL * float(CHUNK_CELLS) # 60 m per chunk
const LOAD_RADIUS := 2                        # 5x5 chunks active (150 x 150 m)
const UNLOAD_RADIUS := 3
const MAX_BUILDS_PER_FRAME := 2

var world_seed := 20261224
var loaded: Dictionary = {}       # Vector2i -> chunk data Dictionary
var pending: Array[Vector2i] = []
var solid_boxes: Array[Rect2] = []

var mats: Dictionary = {}
var unit_box: BoxMesh
var unit_cyl: CylinderMesh
var unit_sphere: SphereMesh
var glow_tex: ImageTexture

var current_chunk := Vector2i.ZERO
var player_pos := Vector3.ZERO


func _ready() -> void:
	_build_resources()
	update_streaming(Vector3.ZERO, true)


func _build_resources() -> void:
	unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	unit_cyl = CylinderMesh.new()
	unit_cyl.top_radius = 0.5
	unit_cyl.bottom_radius = 0.5
	unit_cyl.height = 1.0
	unit_cyl.radial_segments = 8

	unit_sphere = SphereMesh.new()
	unit_sphere.radius = 0.5
	unit_sphere.height = 1.0
	unit_sphere.radial_segments = 8
	unit_sphere.rings = 5

	_make_mat("asphalt", Color(0.125, 0.153, 0.212), 0.96)
	_make_mat("sidewalk", Color(0.325, 0.365, 0.435), 0.92)
	_make_mat("grass", Color(0.145, 0.325, 0.275), 0.95)
	_make_mat("path", Color(0.415, 0.385, 0.335), 0.95)
	_make_mat("line", Color(0.82, 0.75, 0.51), 0.9, Color(0.35, 0.30, 0.15), 0.25)
	_make_mat("crosswalk", Color(0.86, 0.89, 0.94), 0.9)
	_make_mat("trim", Color(0.155, 0.185, 0.255), 0.85)
	_make_mat("floor_wood", Color(0.36, 0.265, 0.205), 0.9)
	_make_mat("floor_tile", Color(0.29, 0.34, 0.37), 0.85)
	_make_mat("door", Color(0.21, 0.25, 0.33), 0.8)
	_make_mat("awning", Color(0.78, 0.35, 0.32), 0.8)
	_make_mat("pole", Color(0.16, 0.19, 0.25), 0.8)
	_make_mat("trunk", Color(0.34, 0.26, 0.20), 0.95)
	_make_mat("leaf_a", Color(0.18, 0.42, 0.34), 0.95)
	_make_mat("leaf_b", Color(0.24, 0.50, 0.38), 0.95)
	_make_mat("crate", Color(0.55, 0.40, 0.27), 0.9)
	_make_mat("car_glass", Color(0.13, 0.20, 0.28), 0.35)
	_make_mat("wheel", Color(0.08, 0.09, 0.12), 0.95)
	_make_mat("lamp_bulb", Color(1.0, 0.84, 0.56), 0.4, Color(1.0, 0.72, 0.35), 2.2)
	_make_mat("win_dark", Color(0.10, 0.16, 0.24), 0.35)
	_make_mat("win_lit", Color(1.0, 0.82, 0.52), 0.4, Color(1.0, 0.72, 0.38), 1.6)
	_make_mat("win_cyan", Color(0.45, 0.92, 0.86), 0.4, Color(0.30, 0.90, 0.85), 1.2)

	var wall_colors := [
		Color(0.63, 0.37, 0.31), # terracotta
		Color(0.30, 0.37, 0.46), # slate blue
		Color(0.71, 0.60, 0.47), # sand
		Color(0.25, 0.44, 0.44), # teal
		Color(0.44, 0.32, 0.44), # plum
		Color(0.49, 0.52, 0.58), # concrete
	]
	for i in range(wall_colors.size()):
		_make_mat("wall_%d" % i, wall_colors[i], 0.88)

	var roof_colors := [
		Color(0.17, 0.21, 0.29),
		Color(0.20, 0.24, 0.30),
		Color(0.23, 0.22, 0.25),
	]
	for i in range(roof_colors.size()):
		_make_mat("roof_%d" % i, roof_colors[i], 0.92)

	var car_colors := [
		Color(0.78, 0.32, 0.32),
		Color(0.26, 0.55, 0.68),
		Color(0.84, 0.67, 0.34),
		Color(0.55, 0.58, 0.64),
		Color(0.36, 0.62, 0.50),
	]
	for i in range(car_colors.size()):
		_make_mat("car_%d" % i, car_colors[i], 0.45)

	# Radial glow texture for cheap streetlamp light pools (no extra realtime lights).
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var d := Vector2(float(x) - half, float(y) - half).length() / half
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.38
			img.set_pixel(x, y, Color(1.0, 0.78, 0.46, a))
	glow_tex = ImageTexture.create_from_image(img)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1, 1, 1, 1)
	glow_mat.albedo_texture = glow_tex
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mats["glow"] = glow_mat


func _make_mat(key: String, col: Color, rough: float, emission: Color = Color.BLACK, energy: float = 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	mats[key] = m


func _fade_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 1.0)
	m.roughness = 0.9
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = unit_box
	n.material_override = mat
	n.position = pos
	n.scale = size
	if rot_y != 0.0:
		n.rotation.y = rot_y
	parent.add_child(n)
	return n


func add_cyl(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = unit_cyl
	n.material_override = mat
	n.position = pos
	n.scale = size
	parent.add_child(n)
	return n


func add_sphere(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = unit_sphere
	n.material_override = mat
	n.position = pos
	n.scale = size
	parent.add_child(n)
	return n


func _new_rng(gx: int, gz: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int((gx * 73856093) ^ (gz * 19349663) ^ (world_seed * 83492791))
	return rng


func update_streaming(pos: Vector3, instant: bool = false) -> void:
	player_pos = pos
	var cc := Vector2i(int(floor(pos.x / CHUNK_SIZE)), int(floor(pos.z / CHUNK_SIZE)))
	if cc == current_chunk and not instant and not pending.is_empty():
		return
	current_chunk = cc

	# Unload distant chunks (hysteresis prevents thrashing at borders).
	var to_remove: Array[Vector2i] = []
	for key in loaded.keys():
		var d: Vector2i = key - cc
		if absi(d.x) > UNLOAD_RADIUS or absi(d.y) > UNLOAD_RADIUS:
			to_remove.append(key)
	for key in to_remove:
		_unload_chunk(key)

	# Queue missing chunks, closest first.
	pending.clear()
	for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var key := Vector2i(cc.x + dx, cc.y + dz)
			if not loaded.has(key):
				pending.append(key)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - cc).length_squared() < (b - cc).length_squared()
	)

	if instant:
		# Build the immediate 3x3 chunks synchronously; rest streams in over the next frames.
		var immediate: Array[Vector2i] = []
		for key in pending:
			var d: Vector2i = key - cc
			if absi(d.x) <= 1 and absi(d.y) <= 1:
				immediate.append(key)
		for key in immediate:
			pending.erase(key)
			_build_chunk(key)


func _unload_chunk(key: Vector2i) -> void:
	var data: Dictionary = loaded.get(key)
	if data == null:
		return
	var root: Node3D = data["root"]
	root.queue_free()
	loaded.erase(key)
	_rebuild_solids()


func _rebuild_solids() -> void:
	solid_boxes.clear()
	for key in loaded.keys():
		var data: Dictionary = loaded[key]
		for b in data["boxes"]:
			solid_boxes.append(b)


func _process(delta: float) -> void:
	if not pending.is_empty():
		var n: int = mini(MAX_BUILDS_PER_FRAME, pending.size())
		for _i in range(n):
			_build_chunk(pending.pop_front())
	_update_cutaways(delta)


func _update_cutaways(delta: float) -> void:
	var p2 := Vector2(player_pos.x, player_pos.z)
	var t: float = clampf(delta * 7.0, 0.0, 1.0)
	for key in loaded.keys():
		var data: Dictionary = loaded[key]
		for f in data["fades"]:
			var inside: bool = f["rect"].has_point(p2)
			var target: float = 0.05 if inside else 1.0
			var alpha: float = float(f["alpha"])
			alpha = lerpf(alpha, target, t)
			f["alpha"] = alpha
			for m in f["mats"]:
				m.albedo_color.a = alpha


func _build_chunk(cc: Vector2i) -> void:
	if loaded.has(cc):
		return
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	root.position = Vector3(float(cc.x) * CHUNK_SIZE, 0.0, float(cc.y) * CHUNK_SIZE)
	add_child(root)

	var data: Dictionary = {
		"root": root,
		"boxes": [],
		"fades": [],
		"windows_dark": [],
		"windows_lit": [],
		"glows": [],
		"mark_line": [],
		"mark_cross": [],
	}

	# Base asphalt slab for the chunk.
	add_box(root, Vector3(CHUNK_SIZE * 0.5, -0.15, CHUNK_SIZE * 0.5),
		Vector3(CHUNK_SIZE + 0.02, 0.3, CHUNK_SIZE + 0.02), mats["asphalt"])

	for lx in range(CHUNK_CELLS):
		for lz in range(CHUNK_CELLS):
			var gx: int = cc.x * CHUNK_CELLS + lx
			var gz: int = cc.y * CHUNK_CELLS + lz
			var origin := Vector3(float(lx) * CELL, 0.0, float(lz) * CELL)
			_build_cell(root, data, gx, gz, origin)

	_finalize_chunk(data)
	loaded[cc] = data
	_rebuild_solids()


func _build_cell(root: Node3D, data: Dictionary, gx: int, gz: int, o: Vector3) -> void:
	var rng := _new_rng(gx, gz)

	# Sidewalk platform + road markings.
	add_box(root, o + Vector3(15.0, 0.08, 15.0), Vector3(18.4, 0.16, 18.4), mats["sidewalk"])
	_road_markings(data, o, gx, gz)

	var is_park: bool = (gx == 1 and gz == 1) or (rng.randf() < 0.20)
	if is_park:
		_build_park(root, data, o, rng)
	else:
		_build_block(root, data, o, rng)

	# Street furniture on corners.
	var lamp_corner := Vector2(rng.randf_range(7.0, 9.0), rng.randf_range(7.0, 9.0))
	if rng.randf() < 0.5:
		lamp_corner.x = 30.0 - lamp_corner.x
	_build_lamp(root, data, o + Vector3(lamp_corner.x, 0.0, lamp_corner.y))
	if rng.randf() < 0.7:
		var lc2 := Vector2(30.0 - lamp_corner.x, 30.0 - lamp_corner.y)
		_build_lamp(root, data, o + Vector3(lc2.x, 0.0, lc2.y))

	# Parked car along the road edge (leaves most of the 12 m road free).
	if rng.randf() < 0.55:
		var along_x: bool = rng.randf() < 0.5
		var car_pos: Vector3
		if along_x:
			car_pos = o + Vector3(rng.randf_range(9.0, 21.0), 0.0, rng.randf_range(1.2, 2.2) if rng.randf() < 0.5 else 27.8)
		else:
			car_pos = o + Vector3(rng.randf_range(1.2, 2.2) if rng.randf() < 0.5 else 27.8, 0.0, rng.randf_range(9.0, 21.0))
		_build_car(root, data, car_pos, along_x, rng)


func _road_markings(data: Dictionary, o: Vector3, gx: int, gz: int) -> void:
	for i in range(5):
		var t := 2.0 + float(i) * 6.0
		data["mark_line"].append(Transform3D(Basis().scaled(Vector3(2.6, 0.02, 0.16)), o + Vector3(t, 0.015, 3.0)))
		data["mark_line"].append(Transform3D(Basis().scaled(Vector3(0.16, 0.02, 2.6)), o + Vector3(3.0, 0.015, t)))
	if (gx & 1) == 0 and (gz & 1) == 0:
		for i in range(4):
			var s := -2.4 + float(i) * 1.6
			data["mark_cross"].append(Transform3D(Basis().scaled(Vector3(4.2, 0.02, 0.55)), o + Vector3(3.0, 0.02, s)))
			data["mark_cross"].append(Transform3D(Basis().scaled(Vector3(0.55, 0.02, 4.2)), o + Vector3(s, 0.02, 3.0)))


func _build_park(root: Node3D, data: Dictionary, o: Vector3, rng: RandomNumberGenerator) -> void:
	add_box(root, o + Vector3(15.0, 0.18, 15.0), Vector3(16.4, 0.08, 16.4), mats["grass"])
	add_box(root, o + Vector3(15.0, 0.23, 15.0), Vector3(16.4, 0.03, 2.2), mats["path"])
	add_box(root, o + Vector3(15.0, 0.23, 15.0), Vector3(2.2, 0.03, 16.4), mats["path"])
	var count := rng.randi_range(4, 7)
	for _i in range(count):
		var tx := rng.randf_range(8.5, 21.5)
		var tz := rng.randf_range(8.5, 21.5)
		if absf(tx - 15.0) < 2.0 or absf(tz - 15.0) < 2.0:
			continue
		_build_tree(root, data, o + Vector3(tx, 0.0, tz), rng)
	# Bench
	add_box(root, o + Vector3(12.0, 0.55, 12.0), Vector3(2.4, 0.15, 0.7), mats["crate"])


func _build_tree(root: Node3D, data: Dictionary, pos: Vector3, rng: RandomNumberGenerator) -> void:
	add_cyl(root, pos + Vector3(0, 1.1, 0), Vector3(0.35, 2.2, 0.35), mats["trunk"])
	var leaf: Material = mats["leaf_a"] if rng.randf() < 0.5 else mats["leaf_b"]
	var s := rng.randf_range(2.0, 3.0)
	add_sphere(root, pos + Vector3(0, 2.9, 0), Vector3(s, s * 0.85, s), leaf)
	data["boxes"].append(Rect2(pos.x - 0.35, pos.z - 0.35, 0.7, 0.7))


func _build_lamp(root: Node3D, data: Dictionary, pos: Vector3) -> void:
	add_cyl(root, pos + Vector3(0, 2.4, 0), Vector3(0.16, 4.8, 0.16), mats["pole"])
	add_box(root, pos + Vector3(0, 4.8, 0), Vector3(0.9, 0.12, 0.16), mats["pole"])
	add_box(root, pos + Vector3(0.35, 4.7, 0), Vector3(0.35, 0.16, 0.35), mats["lamp_bulb"])
	data["glows"].append(Transform3D(Basis().scaled(Vector3(7.0, 0.02, 7.0)), pos + Vector3(0.35, 0.20, 0)))


func _build_car(root: Node3D, data: Dictionary, pos: Vector3, along_x: bool, rng: RandomNumberGenerator) -> void:
	var idx := rng.randi_range(0, 4)
	var body: Material = mats["car_%d" % idx]
	var size := Vector3(4.2, 1.0, 1.9) if along_x else Vector3(1.9, 1.0, 4.2)
	var rot := 0.0 if along_x else PI * 0.5
	add_box(root, pos + Vector3(0, 0.65, 0), size, body, rot)
	var cabin := Vector3(2.1, 0.65, 1.65) if along_x else Vector3(1.65, 0.65, 2.1)
	add_box(root, pos + Vector3(0, 1.38, 0), cabin, mats["car_glass"], rot)
	var wx := 1.3 if along_x else 0.0
	var wz := 0.0 if along_x else 1.3
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_cyl(root, pos + Vector3(wx * sx, 0.35, wz * sz), Vector3(0.65, 0.25, 0.65), mats["wheel"])
	data["boxes"].append(Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z))


func _build_block(root: Node3D, data: Dictionary, o: Vector3, rng: RandomNumberGenerator) -> void:
	# Patio/base under buildings.
	add_box(root, o + Vector3(15.0, 0.18, 15.0), Vector3(16.4, 0.08, 16.4), mats["sidewalk"])

	var two_buildings: bool = rng.randf() < 0.38
	if two_buildings:
		var gap := 2.2
		var bw := (14.0 - gap) * 0.5
		_build_building(root, data, o + Vector3(8.0, 0.0, 8.0), bw, rng.randf_range(10.0, 13.5), rng)
		_build_building(root, data, o + Vector3(8.0 + bw + gap, 0.0, 8.0), bw, rng.randf_range(10.0, 13.5), rng)
		# Small planter in alley entrance.
		add_box(root, o + Vector3(15.0, 0.45, 22.0), Vector3(1.2, 0.5, 1.2), mats["crate"])
	else:
		var bw := rng.randf_range(10.0, 13.6)
		var bd := rng.randf_range(10.0, 13.6)
		_build_building(root, data, o + Vector3(15.0 - bw * 0.5, 0.0, 15.0 - bd * 0.5), bw, bd, rng)

	if rng.randf() < 0.6:
		_build_tree(root, data, o + Vector3(7.0, 0.0, 22.5), rng)


func _build_building(root: Node3D, data: Dictionary, o: Vector3, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var floors := rng.randi_range(2, 4)
	var h: float = float(floors) * 3.2 + 0.4
	var base_y := 0.22
	var t := 0.36
	var wall_idx := rng.randi_range(0, 5)
	var roof_idx := rng.randi_range(0, 2)
	var wall_mat: Material = mats["wall_%d" % wall_idx]
	var roof_col: Color = (mats["roof_%d" % roof_idx] as StandardMaterial3D).albedo_color
	var floor_mat: Material = mats["floor_wood"] if rng.randf() < 0.5 else mats["floor_tile"]

	# Interior floor slab.
	add_box(root, o + Vector3(w * 0.5, base_y, d * 0.5), Vector3(w, 0.12, d), floor_mat)

	# Back, left, right solid walls + collision rects.
	add_box(root, o + Vector3(w * 0.5, base_y + h * 0.5, t * 0.5), Vector3(w, h, t), wall_mat)
	add_box(root, o + Vector3(t * 0.5, base_y + h * 0.5, d * 0.5), Vector3(t, h, d), wall_mat)
	add_box(root, o + Vector3(w - t * 0.5, base_y + h * 0.5, d * 0.5), Vector3(t, h, d), wall_mat)
	data["boxes"].append(Rect2(o.x, o.z, w, t))
	data["boxes"].append(Rect2(o.x, o.z, t, d))
	data["boxes"].append(Rect2(o.x + w - t, o.z, t, d))

	# Front wall (+Z, facing camera) with a 2.4 m doorway; this wall fades on entry.
	var front_mat := _fade_mat(wall_mat.albedo_color)
	var door_w := 2.4
	var door_x: float = clampf(w * 0.5 + rng.randf_range(-w * 0.22, w * 0.22), 2.0, w - 2.0)
	var left_end := door_x - door_w * 0.5
	var right_start := door_x + door_w * 0.5
	var fz := o.z + d - t * 0.5
	if left_end > 0.1:
		add_box(root, Vector3(o.x + left_end * 0.5, base_y + h * 0.5, fz), Vector3(left_end, h, t), front_mat)
		data["boxes"].append(Rect2(o.x, o.z + d - t, left_end, t))
	if w - right_start > 0.1:
		var rw := w - right_start
		add_box(root, Vector3(o.x + right_start + rw * 0.5, base_y + h * 0.5, fz), Vector3(rw, h, t), front_mat)
		data["boxes"].append(Rect2(o.x + right_start, o.z + d - t, rw, t))
	var door_h := 2.6
	add_box(root, Vector3(o.x + door_x, base_y + door_h + (h - door_h) * 0.5, fz),
		Vector3(door_w, h - door_h, t), front_mat)
	# Door frame + awning.
	add_box(root, Vector3(o.x + door_x, base_y + door_h + 0.08, fz + 0.15), Vector3(door_w + 0.4, 0.18, 0.6), mats["trim"])
	add_box(root, Vector3(o.x + door_x, base_y + door_h + 0.35, fz + 0.9), Vector3(door_w + 0.8, 0.16, 1.6), mats["awning"])

	# Fadeable roof slab + AC vent (cutaway city signature).
	var roof_mat := _fade_mat(roof_col)
	add_box(root, o + Vector3(w * 0.5, base_y + h + 0.18, d * 0.5), Vector3(w + 0.45, 0.36, d + 0.45), roof_mat)
	add_box(root, o + Vector3(w * 0.72, base_y + h + 0.62, d * 0.30), Vector3(1.4, 0.55, 1.1), roof_mat)

	data["fades"].append({
		"rect": Rect2(o.x, o.z, w, d),
		"mats": [front_mat, roof_mat],
		"alpha": 1.0,
	})

	# Windows collected into per-chunk MultiMesh batches.
	for fl in range(floors):
		var wy: float = base_y + 1.8 + float(fl) * 3.2
		if wy > base_y + h - 0.6:
			continue
		var cols: int = maxi(2, int(floor((w - 1.4) / 2.3)))
		for c in range(cols):
			var wx: float = o.x + 1.2 + (float(c) + 0.5) * ((w - 2.4) / float(cols))
			_push_window(data, Vector3(wx, wy, o.z + d + 0.02), Vector3(1.15, 1.45, 0.08), rng)
			_push_window(data, Vector3(wx, wy, o.z - 0.02), Vector3(1.15, 1.45, 0.08), rng)
		var rows: int = maxi(2, int(floor((d - 1.4) / 2.3)))
		for r in range(rows):
			var wz: float = o.z + 1.2 + (float(r) + 0.5) * ((d - 2.4) / float(rows))
			_push_window(data, Vector3(o.x - 0.02, wy, wz), Vector3(0.08, 1.45, 1.15), rng)
			_push_window(data, Vector3(o.x + w + 0.02, wy, wz), Vector3(0.08, 1.45, 1.15), rng)

	# Interior crate/counter for depth when roof is cut away.
	var cx := o.x + w * rng.randf_range(0.25, 0.75)
	var cz := o.z + d * rng.randf_range(0.25, 0.65)
	add_box(root, Vector3(cx, base_y + 0.55, cz), Vector3(1.2, 0.9, 0.9), mats["crate"])
	data["boxes"].append(Rect2(cx - 0.6, cz - 0.45, 1.2, 0.9))


func _push_window(data: Dictionary, pos: Vector3, size: Vector3, rng: RandomNumberGenerator) -> void:
	var tr := Transform3D(Basis().scaled(size), pos)
	if rng.randf() < 0.32:
		data["windows_lit"].append({"tr": tr, "mat": "win_lit" if rng.randf() < 0.85 else "win_cyan"})
	else:
		data["windows_dark"].append(tr)


func _finalize_chunk(data: Dictionary) -> void:
	var root: Node3D = data["root"]

	var dark := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.mesh = unit_box
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var dark_list: Array = data["windows_dark"]
	mm.instance_count = dark_list.size()
	for i in range(dark_list.size()):
		mm.set_instance_transform(i, dark_list[i])
	dark.multimesh = mm
	dark.material_override = mats["win_dark"]
	root.add_child(dark)

	var lit_list: Array = data["windows_lit"]
	if not lit_list.is_empty():
		# Two batches: warm lit and cyan lit (MultiMesh uses one material per instance node).
		var warm: Array[Transform3D] = []
		var cyan: Array[Transform3D] = []
		for item in lit_list:
			if item["mat"] == "win_lit":
				warm.append(item["tr"])
			else:
				cyan.append(item["tr"])
		if not warm.is_empty():
			root.add_child(_make_multimesh(warm, mats["win_lit"]))
		if not cyan.is_empty():
			root.add_child(_make_multimesh(cyan, mats["win_cyan"]))

	var glows: Array = data["glows"]
	if not glows.is_empty():
		root.add_child(_make_multimesh(glows, mats["glow"]))

	var lines: Array = data["mark_line"]
	if not lines.is_empty():
		root.add_child(_make_multimesh(lines, mats["line"]))
	var crosses: Array = data["mark_cross"]
	if not crosses.is_empty():
		root.add_child(_make_multimesh(crosses, mats["crosswalk"]))


func _make_multimesh(transforms: Array, mat: Material) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.mesh = unit_box
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	node.multimesh = mm
	node.material_override = mat
	return node


func _blocked(pt: Vector2, r: float) -> bool:
	var q := Rect2(pt.x - r, pt.y - r, r * 2.0, r * 2.0)
	for b in solid_boxes:
		if b.intersects(q):
			return true
	return false


func resolve_move(pos: Vector3, vel: Vector3, delta: float, radius: float = 0.45) -> Vector3:
	var p := pos
	var nx: float = p.x + vel.x * delta
	if not _blocked(Vector2(nx, p.z), radius):
		p.x = nx
	var nz: float = p.z + vel.z * delta
	if not _blocked(Vector2(p.x, nz), radius):
		p.z = nz
	return p


func is_blocked_point(pt: Vector2, radius: float = 0.45) -> bool:
	return _blocked(pt, radius)
