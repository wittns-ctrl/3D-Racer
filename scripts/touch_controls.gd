class_name TouchControls
extends Control
## The buttons on the screen of a phone. Every finger presses the button it is on, and it can
## slide from one to the next. They work through the same actions as the keys.

## The round buttons.
@export var button_color: Color = Color(0.04, 0.05, 0.07, 0.42)
@export var pressed_color: Color = Color(0.9, 0.16, 0.12, 0.7)
## A finger this far outside a button still counts, as a share of its size.
@export_range(1.0, 1.6, 0.05) var finger_room: float = 1.25

const LINE_COLOR := Color(1.0, 1.0, 1.0, 0.85)
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.3)
## Things to hold, and things to tap.
const DRIVING: Array[StringName] = [
	&"steer_left", &"steer_right", &"accelerate", &"brake", &"handbrake"]
const TAPS: Array[StringName] = [&"pause", &"change_camera", &"headlights", &"reset_car"]
const WORDS: Dictionary[StringName, String] = {
	&"accelerate": "GAS", &"brake": "BRAKE", &"handbrake": "DRIFT"}
const TAP_SIZE: float = 36.0
const TAP_SPACE: float = 92.0

## The middle of each button (x and y) and its size (z).
var _places: Dictionary[StringName, Vector3] = {}
## Which button each finger is on. Empty = none.
var _fingers: Dictionary[int, StringName] = {}
var _pressed: Dictionary[StringName, bool] = {}


func _ready() -> void:
	if not Phone.is_on:
		queue_free()
		return
	resized.connect(_place_buttons)
	_place_buttons()


func _exit_tree() -> void:
	_let_go()


func _notification(what: int) -> void:
	# The pause menu is open, or another app.
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_let_go()


func _place_buttons() -> void:
	# Keeps clear of the camera hole and the round corners.
	var margins := get_safe_margins()
	var left := margins.x
	var right := size.x - margins.y
	var low := size.y
	_places = {
		&"steer_left": Vector3(left + 112.0, low - 118.0, 84.0),
		&"steer_right": Vector3(left + 306.0, low - 118.0, 84.0),
		&"brake": Vector3(right - 300.0, low - 106.0, 74.0),
		&"handbrake": Vector3(right - 116.0, low - 118.0, 84.0),
	}
	if not GameSettings.auto_gas:
		_places[&"accelerate"] = _places[&"handbrake"]
		_places[&"handbrake"] = Vector3(right - 104.0, low - 288.0, 64.0)
	for i in TAPS.size():
		_places[TAPS[i]] = Vector3(left + 262.0 + i * TAP_SPACE, 54.0, TAP_SIZE)
	queue_redraw()


## The parts at the left and right of the screen that the phone hides, in the game's pixels.
func get_safe_margins() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var window := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	var scaling := size.x / maxf(window.x, 1.0)
	return Vector2(maxf(safe.position.x, 0.0), maxf(window.x - safe.end.x, 0.0)) * scaling


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		# Someone plays with a gamepad.
		hide()
		_let_go()
	elif event is InputEventScreenTouch:
		show()
		if event.pressed:
			var button := _find_button(event.position)
			_fingers[event.index] = button
			if button in TAPS:
				Phone.press_once(button)
		else:
			_fingers.erase(event.index)
		_update()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		if not _fingers[event.index] in TAPS:
			var button := _find_button(event.position)
			_fingers[event.index] = button if not button in TAPS else &""
			_update()


func _physics_process(_delta: float) -> void:
	# The gas is automatic, except while braking.
	if GameSettings.auto_gas and visible:
		_press(&"accelerate", not _pressed.get(&"brake", false))
	if GameSettings.auto_gas == _places.has(&"accelerate"):
		# The setting was changed in the pause menu.
		_let_go()
		_place_buttons()


## The nearest button under this place.
func _find_button(place: Vector2) -> StringName:
	var best: StringName = &""
	var nearest := finger_room
	for button in _places:
		var spot := _places[button]
		var distance := place.distance_to(Vector2(spot.x, spot.y)) / spot.z
		if distance < nearest:
			nearest = distance
			best = button
	return best


func _update() -> void:
	for action in DRIVING:
		if action != &"accelerate" or not GameSettings.auto_gas:
			_press(action, action in _fingers.values())
	queue_redraw()


func _press(action: StringName, is_down: bool) -> void:
	if _pressed.get(action, false) == is_down:
		return
	_pressed[action] = is_down
	if is_down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _let_go() -> void:
	_fingers.clear()
	for action in DRIVING:
		_press(action, false)
	queue_redraw()


func _draw() -> void:
	for button in _places:
		var spot := _places[button]
		var middle := Vector2(spot.x, spot.y)
		var is_down: bool = button in _fingers.values()
		draw_circle(middle, spot.z, pressed_color if is_down else button_color, true, -1.0, true)
		draw_arc(middle, spot.z, 0.0, TAU, 48, RING_COLOR, 2.0, true)
		if WORDS.has(button):
			_draw_word(middle, WORDS[button], roundi(spot.z * 0.36))
		else:
			_draw_sign(button, middle, spot.z)


func _draw_word(middle: Vector2, word: String, font_size: int) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var drop := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, middle + Vector2(-wide / 2.0, drop), word,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LINE_COLOR)


func _draw_sign(button: StringName, middle: Vector2, radius: float) -> void:
	match button:
		&"steer_left", &"steer_right":
			var way := -1.0 if button == &"steer_left" else 1.0
			draw_colored_polygon(PackedVector2Array([
				middle + Vector2(0.42 * way, 0.0) * radius,
				middle + Vector2(-0.24 * way, -0.42) * radius,
				middle + Vector2(-0.24 * way, 0.42) * radius]), LINE_COLOR)
		&"pause":
			for x: float in [-9.0, 3.0]:
				draw_rect(Rect2(middle + Vector2(x, -11.0), Vector2(6.0, 22.0)), LINE_COLOR)
		&"change_camera":
			draw_rect(Rect2(middle + Vector2(-15.0, -9.0), Vector2(30.0, 20.0)), LINE_COLOR, false, 2.5)
			draw_rect(Rect2(middle + Vector2(-6.0, -14.0), Vector2(12.0, 5.0)), LINE_COLOR)
			draw_arc(middle + Vector2(0.0, 1.0), 5.5, 0.0, TAU, 20, LINE_COLOR, 2.5, true)
		&"headlights":
			draw_arc(middle + Vector2(3.0, 0.0), 10.0, -PI / 2.0, PI / 2.0, 14, LINE_COLOR, 2.5, true)
			draw_line(middle + Vector2(3.0, -10.0), middle + Vector2(3.0, 10.0), LINE_COLOR, 2.5, true)
			for y: float in [-7.0, 0.0, 7.0]:
				draw_line(middle + Vector2(-3.0, y), middle + Vector2(-15.0, y + 3.0), LINE_COLOR, 2.5, true)
		&"reset_car":
			draw_arc(middle, 12.0, -PI * 0.35, PI * 1.25, 24, LINE_COLOR, 3.0, true)
			draw_colored_polygon(PackedVector2Array([middle + Vector2(-2.0, -15.0),
				middle + Vector2(9.0, -16.0), middle + Vector2(8.0, -4.0)]), LINE_COLOR)
