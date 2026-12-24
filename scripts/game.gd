extends Node3D
##
## Cutaway City - Stage 1: 3D open-world map + walkable avatar + touch controls.
## Boot screen shows visible milestones before map creation to diagnose Android devices.
##

var map: CityMap
var player: PlayerAvatar
var cam: Camera3D
var hud: TouchHud
var touch_dir := Vector2.ZERO
var cam_offset := Vector3(0.0, 24.0, 19.0)
var stats_timer := 0.0
var boot_rect: ColorRect
var boot_label: Label


func _ready() -> void:
	_build_boot_screen("STEP 1/6: GODOT CORE OK")
	await get_tree().process_frame
	await get_tree().process_frame

	_boot_msg("STEP 2/6: LIGHTS + ENV")
	_setup_environment()
	_setup_sun()
	await get_tree().process_frame

	_boot_msg("STEP 3/6: GENERATING CITY MAP")
	map = CityMap.new()
	add_child(map)
	await get_tree().process_frame

	_boot_msg("STEP 4/6: PLAYER + CAMERA")
	player = PlayerAvatar.new()
	player.map = map
	add_child(player)
	player.global_position = Vector3.ZERO
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.2
	cam.far = 400.0
	add_child(cam)
	var focus := player.global_position + Vector3(0.0, 1.0, 0.0)
	cam.global_position = focus + cam_offset
	cam.look_at(focus)
	await get_tree().process_frame

	_boot_msg("STEP 5/6: TOUCH HUD")
	hud = TouchHud.new()
	add_child(hud)
	hud.move_vector.connect(_on_move_vector)

	var driver := RenderingServer.get_current_rendering_driver_name()
	_boot_msg("STEP 6/6: READY (" + driver + ")")
	print("[BOOT] READY driver=", driver, " chunks=", map.loaded.size())
	await get_tree().create_timer(2.0).timeout
	if boot_rect != null:
		boot_rect.visible = false
	if boot_label != null:
		boot_label.visible = false


func _build_boot_screen(msg: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	boot_rect = ColorRect.new()
	boot_rect.color = Color(0.05, 0.58, 0.44, 1.0)
	layer.add_child(boot_rect)
	boot_rect.set_anchors_preset(Control.PRESET_FULL_RECT)

	boot_label = Label.new()
	layer.add_child(boot_label)
	boot_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	boot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boot_label.add_theme_font_size_override("font_size", 40)
	boot_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	boot_label.text = "CUTAWAY CITY 3D\n" + msg


func _boot_msg(msg: String) -> void:
	if boot_label != null:
		boot_label.text = "CUTAWAY CITY 3D\n" + msg
	print("[BOOT] ", msg)


func _setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.106, 0.169)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.46, 0.64)
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.15, 0.24)
	env.fog_density = 0.0055
	env_node.environment = env
	add_child(env_node)


func _setup_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.70)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.03
	add_child(sun)


func _on_move_vector(v: Vector2) -> void:
	touch_dir = v


func _process(delta: float) -> void:
	if map == null or player == null or hud == null:
		return

	var kbd := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kbd.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kbd.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kbd.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kbd.x += 1.0

	player.set_input((kbd + touch_dir).limit_length(1.0))
	map.player_pos = player.global_position
	map.update_streaming(player.global_position)

	var focus := player.global_position + Vector3(0.0, 1.0, 0.0)
	cam.global_position = cam.global_position.lerp(focus + cam_offset, clampf(delta * 5.0, 0.0, 1.0))
	cam.look_at(focus)

	stats_timer += delta
	if stats_timer >= 0.2:
		stats_timer = 0.0
		var cc: Vector2i = map.current_chunk
		hud.set_stats("%s | FPS %d | Chunk %d,%d | Pos %.1f,%.1f | Chunks %d" % [
			RenderingServer.get_current_rendering_driver_name(),
			Engine.get_frames_per_second(),
			cc.x, cc.y,
			player.global_position.x, player.global_position.z,
			map.loaded.size(),
		])
