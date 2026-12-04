extends Control

const STICK_RADIUS := 84.0
const ACTION_RADIUS := 55.0
const GOLD := Color("#ffc960")
const CREAM := Color("#fff1d7")
const INK := Color("#18172bd9")

var movement := Vector2.ZERO
var sprinting: bool:
	get: return sprint_touch >= 0
var pass_requested := false
var shot_requested := false
var power_requested := false
var power_visible := false
var power_ready := 1.0 # 0..1 cooldown fill, drawn on the POWER button

var stick_touch := -1
var sprint_touch := -1
var pass_touch := -1
var shot_touch := -1
var power_touch := -1
var stick_offset := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_VISIBILITY_CHANGED:
		clear_touches()

func clear_touches() -> void:
	stick_touch = -1
	sprint_touch = -1
	pass_touch = -1
	shot_touch = -1
	power_touch = -1
	stick_offset = Vector2.ZERO
	movement = Vector2.ZERO
	pass_requested = false
	shot_requested = false
	power_requested = false
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if stick_touch < 0 and event.position.distance_to(stick_center()) <= STICK_RADIUS + 24:
				stick_touch = event.index
				move_stick(event.position)
			elif sprint_touch < 0 and event.position.distance_to(sprint_center()) <= ACTION_RADIUS:
				sprint_touch = event.index
			elif pass_touch < 0 and event.position.distance_to(pass_center()) <= ACTION_RADIUS:
				pass_touch = event.index
				pass_requested = true
			elif shot_touch < 0 and event.position.distance_to(shot_center()) <= ACTION_RADIUS:
				shot_touch = event.index
				shot_requested = true
			elif power_visible and power_touch < 0 and event.position.distance_to(power_center()) <= ACTION_RADIUS:
				power_touch = event.index
				power_requested = true
			else:
				return
		elif event.index == stick_touch:
			stick_touch = -1
			stick_offset = Vector2.ZERO
			movement = Vector2.ZERO
		elif event.index == sprint_touch:
			sprint_touch = -1
		elif event.index == pass_touch:
			pass_touch = -1
		elif event.index == shot_touch:
			shot_touch = -1
		elif event.index == power_touch:
			power_touch = -1
		else:
			return
	elif event is InputEventScreenDrag and event.index == stick_touch:
		move_stick(event.position)
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()

func move_stick(point: Vector2) -> void:
	stick_offset = (point - stick_center()).limit_length(STICK_RADIUS * .8)
	var strength := clampf(inverse_lerp(10, STICK_RADIUS * .8, stick_offset.length()), 0, 1)
	movement = stick_offset.normalized() * strength

func stick_center() -> Vector2:
	return Vector2(136, size.y - 197)

func sprint_center() -> Vector2:
	return Vector2(size.x - 264, size.y - 175)

func pass_center() -> Vector2:
	return Vector2(size.x - 147, size.y - 267)

func shot_center() -> Vector2:
	return Vector2(size.x - 81, size.y - 168)

func power_center() -> Vector2:
	return Vector2(size.x - 330, size.y - 290)

func _draw() -> void:
	var center := stick_center()
	draw_circle(center, STICK_RADIUS, INK, true, -1, true)
	draw_circle(center, STICK_RADIUS, GOLD, false, 2, true)
	draw_circle(center + stick_offset, 32, GOLD if stick_touch >= 0 else CREAM, true, -1, true)
	draw_action(sprint_center(), "SPRINT", sprint_touch >= 0)
	draw_action(pass_center(), "PASS", pass_touch >= 0)
	draw_action(shot_center(), "SHOOT", shot_touch >= 0)
	if power_visible:
		draw_action(power_center(), "POWER" if power_ready >= 1.0 else "%d%%" % int(power_ready*100), power_touch >= 0)

func draw_action(center: Vector2, caption: String, held: bool) -> void:
	draw_circle(center, ACTION_RADIUS, GOLD if held else INK, true, -1, true)
	draw_circle(center, ACTION_RADIUS, GOLD, false, 2, true)
	var font := ThemeDB.fallback_font
	var text_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(font, center + Vector2(-text_width * .5, 9), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, INK if held else CREAM)
