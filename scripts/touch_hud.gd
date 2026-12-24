class_name TouchHud
extends CanvasLayer
##
## Minimal Stage-1 HUD: virtual joystick + on-screen performance/map stats.
## Works with multi-touch and with mouse on desktop (emulate_touch_from_mouse).
##

signal move_vector(vec: Vector2)

var stats := ""
var overlay: Control


func _ready() -> void:
	overlay = Overlay.new()
	add_child(overlay)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.size = get_viewport().get_visible_rect().size
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.move_vector.connect(_on_overlay_move)
	overlay.stats = stats


func _on_overlay_move(v: Vector2) -> void:
	move_vector.emit(v)


func set_stats(s: String) -> void:
	stats = s
	if overlay != null:
		overlay.stats = s
		overlay.queue_redraw()


class Overlay extends Control:
	signal move_vector(vec: Vector2)

	const JOY_R := 62.0
	var stats := ""
	var touch_index := -1
	var joy_vec := Vector2.ZERO

	func _joy_origin() -> Vector2:
		return Vector2(112.0, size.y - 112.0)

	func _input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed:
				if touch_index == -1 and event.position.x < size.x * 0.5 and event.position.y > size.y * 0.32:
					touch_index = event.index
					_update_joy(event.position)
			elif event.index == touch_index:
				_clear_joy()
		elif event is InputEventScreenDrag:
			if event.index == touch_index:
				_update_joy(event.position)

	func _update_joy(p: Vector2) -> void:
		var d: Vector2 = (p - _joy_origin()).limit_length(JOY_R)
		if d.length() < JOY_R * 0.12:
			joy_vec = Vector2.ZERO
		else:
			joy_vec = d / JOY_R
		move_vector.emit(joy_vec)
		queue_redraw()

	func _clear_joy() -> void:
		touch_index = -1
		joy_vec = Vector2.ZERO
		move_vector.emit(Vector2.ZERO)
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		# Always-visible boot confirmation banner (proves HUD is alive on frame 1).
		var banner := Rect2(0.0, size.y - 38.0, size.x, 38.0)
		draw_rect(banner, Color(0.06, 0.22, 0.24, 0.82))
		draw_string(ThemeDB.fallback_font, Vector2(24.0, size.y - 12.0),
			"CUTAWAY CITY 3D  |  BOOT OK  |  " + stats,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.70, 1.0, 0.92, 1.0))
		var c := _joy_origin()
		draw_circle(c, JOY_R + 10.0, Color(0.04, 0.06, 0.11, 0.50))
		draw_arc(c, JOY_R, 0.0, TAU, 32, Color(0.62, 0.90, 0.96, 0.40), 2.0)
		draw_circle(c + joy_vec * JOY_R, 26.0, Color(0.38, 0.92, 0.86, 0.78))
		draw_circle(c + joy_vec * JOY_R, 26.0, Color(0.12, 0.22, 0.28, 0.65), false, 2.0)

		# Stats panel (top-left)
		var panel := Rect2(18.0, 18.0, 430.0, 92.0)
		draw_rect(panel, Color(0.04, 0.06, 0.11, 0.62))
		draw_rect(panel, Color(0.38, 0.92, 0.86, 0.40), false, 1.5)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(32.0, 44.0), "CUTAWAY CITY  |  3D OPEN WORLD MAP  |  v0.1.0",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.92, 0.96, 1.0, 0.95))
		draw_string(font, Vector2(32.0, 70.0), stats,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.55, 0.92, 0.86, 0.95))
		draw_string(font, Vector2(32.0, 94.0), "Drag left side to walk  |  WASD / Arrow keys on PC",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.72, 0.78, 0.88, 0.85))
