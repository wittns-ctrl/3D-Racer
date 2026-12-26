class_name TouchControls
extends Control
## The buttons on the screen of a phone. Every finger presses the button it is on, and it can
## slide from one to the next. They work through the same actions as the keys.
## The player chooses how to steer in the settings: arrows, tilting the phone, a steering wheel,
## or tapping the left or right half of the screen.

## The round buttons.
@export var button_color: Color = Color(0.04, 0.05, 0.07, 0.42)
@export var pressed_color: Color = Color(0.9, 0.16, 0.12, 0.7)
## A finger this far outside a button still counts, as a share of its size.
@export_range(1.0, 1.6, 0.05) var finger_room: float = 1.25

## With a steering speed of 100%, tilting the phone this far steers fully.
@export_range(10.0, 60.0, 1.0, "suffix:°") var full_tilt: float = 28.0
## Tilting less than this does nothing, so the car can drive straight.
@export_range(0.0, 10.0, 0.5, "suffix:°") var tilt_dead_zone: float = 2.0
## With a steering speed of 100%, turning the steering wheel this far steers fully.
@export_range(30.0, 180.0, 5.0, "suffix:°") var full_wheel_turn: float = 90.0
## How quickly the steering wheel goes back to the middle when you let go, in degrees per second.
@export_range(90.0, 1440.0, 30.0) var wheel_return: float = 540.0

const LINE_COLOR := Color(1.0, 1.0, 1.0, 0.85)
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.3)
## Things to hold, and things to tap.
const DRIVING: Array[StringName] = [
	&"accelerate", &"brake", &"handbrake"]
const TAPS: Array[StringName] = [&"pause", &"change_camera", &"headlights", &"reset_car"]
const WORDS: Dictionary[StringName, String] = {
	&"accelerate": "GAS", &"brake": "BRAKE", &"handbrake": "DRIFT"}
const TAP_SIZE: float = 36.0
const TAP_SPACE: float = 92.0
## Not buttons, but they hold a finger too: the halves of the screen and the steering wheel.
const LEFT_HALF: StringName = &"left_half"
const RIGHT_HALF: StringName = &"right_half"
const WHEEL: StringName = &"wheel"
const WHEEL_SIZE: float = 122.0
## A phone without a tilt sensor gets the arrows after this many seconds.
const SENSOR_WAIT: float = 2.0

## The middle of each button (x and y) and its size (z).
var _places: Dictionary[StringName, Vector3] = {}
## Which button each finger is on. Empty = none.
var _fingers: Dictionary[int, StringName] = {}
var _pressed: Dictionary[StringName, bool] = {}
## The way to steer that is on the screen now.
var _way := GameSettings.PhoneSteering.ARROWS
## 1 = fully to the right, -1 = fully to the left.
var _steering: float = 0.0
## How far the steering wheel is turned to the right, in radians.
var _wheel_angle: float = 0.0
## Seconds without any news from the tilt sensor.
var _no_tilt_time: float = 0.0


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
	_way = _get_way()
	_places = {
		&"brake": Vector3(right - 300.0, low - 106.0, 74.0),
		&"handbrake": Vector3(right - 116.0, low - 118.0, 84.0),
	}
	match _way:
		GameSettings.PhoneSteering.ARROWS:
			_places[&"steer_left"] = Vector3(left + 112.0, low - 118.0, 84.0)
			_places[&"steer_right"] = Vector3(left + 306.0, low - 118.0, 84.0)
		GameSettings.PhoneSteering.WHEEL:
			_places[WHEEL] = Vector3(left + 164.0, low - 146.0, WHEEL_SIZE)
		_:
			# The left thumb is free for the brake.
			_places[&"brake"] = Vector3(left + 116.0, low - 118.0, 84.0)
	if not GameSettings.auto_accelerate:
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
			if button == WHEEL and WHEEL in _fingers.values():
				# One finger turns the wheel. A second one would turn it twice as far.
				button = &""
			_fingers[event.index] = button
			if button in TAPS:
				Phone.press_once(button)
		else:
			_fingers.erase(event.index)
		_update()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var held := _fingers[event.index]
		if held == WHEEL:
			# The finger keeps the wheel until it leaves the screen.
			_turn_wheel(event.position - event.relative, event.position)
		elif not held in TAPS:
			var button := _find_button(event.position)
			_fingers[event.index] = &"" if button in TAPS or button == WHEEL else button
			_update()


func _physics_process(delta: float) -> void:
	_no_tilt_time = 0.0 if _get_gravity() != Vector3.ZERO else _no_tilt_time + delta
	if GameSettings.auto_accelerate == _places.has(&"accelerate") or _way != _get_way():
		# The setting was changed in the pause menu.
		_let_go()
		_place_buttons()
	if _way == GameSettings.PhoneSteering.TILT:
		_steer(_get_tilt() if visible else 0.0)
	elif _way == GameSettings.PhoneSteering.WHEEL:
		if not WHEEL in _fingers.values() and _wheel_angle != 0.0:
			_wheel_angle = move_toward(_wheel_angle, 0.0, deg_to_rad(wheel_return) * delta)
			queue_redraw()
		_steer(_wheel_angle / _get_full_wheel_turn())


func _get_way() -> GameSettings.PhoneSteering:
	if GameSettings.phone_steering == GameSettings.PhoneSteering.TILT and _no_tilt_time > SENSOR_WAIT:
		return GameSettings.PhoneSteering.ARROWS
	return GameSettings.phone_steering


## Which way is down, seen from the phone: x to the right of the screen, y up, z out of it.
## The gravity sensor is calmer, but simple phones only have the other one.
func _get_gravity() -> Vector3:
	var gravity := Input.get_gravity()
	return gravity if gravity != Vector3.ZERO else Input.get_accelerometer()


## How far the phone is turned like a steering wheel, from -1 (left) to 1 (right). It doesn't
## matter how far it leans back.
func _get_tilt() -> float:
	var down := _get_gravity()
	var angle := rad_to_deg(atan2(down.x, Vector2(down.y, down.z).length()))
	var full := full_tilt * 100.0 / GameSettings.steering_speed
	return signf(angle) * clampf(inverse_lerp(tilt_dead_zone, full, absf(angle)), 0.0, 1.0)


func _get_full_wheel_turn() -> float:
	return deg_to_rad(full_wheel_turn) * 100.0 / GameSettings.steering_speed


func _turn_wheel(from: Vector2, to: Vector2) -> void:
	var middle := Vector2(_places[WHEEL].x, _places[WHEEL].y)
	if minf(from.distance_to(middle), to.distance_to(middle)) < WHEEL_SIZE * 0.15:
		# So near the middle, a small move would be half a turn.
		return
	var most := _get_full_wheel_turn()
	_wheel_angle = clampf(_wheel_angle + (from - middle).angle_to(to - middle), -most, most)
	queue_redraw()


## Steers through the same actions as the keys, but as finely as a stick.
func _steer(amount: float) -> void:
	if amount == _steering:
		return
	_steering = amount
	for action: StringName in [&"steer_left", &"steer_right"]:
		var strength := maxf(amount if action == &"steer_right" else -amount, 0.0)
		if strength > 0.0:
			Input.action_press(action, strength)
		else:
			Input.action_release(action)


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
	if best == &"" and _way == GameSettings.PhoneSteering.TAP:
		return LEFT_HALF if place.x < size.x / 2.0 else RIGHT_HALF
	return best


func _update() -> void:
	for action in DRIVING:
		_press(action, action in _fingers.values())
	var held := _fingers.values()
	match _way:
		GameSettings.PhoneSteering.ARROWS:
			_steer(float(&"steer_right" in held) - float(&"steer_left" in held))
		GameSettings.PhoneSteering.TAP:
			_steer(float(RIGHT_HALF in held) - float(LEFT_HALF in held))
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
	_wheel_angle = 0.0
	_steer(0.0)
	for action in DRIVING:
		_press(action, false)
	queue_redraw()


func _draw() -> void:
	if _way == GameSettings.PhoneSteering.TAP:
		for half: StringName in [LEFT_HALF, RIGHT_HALF]:
			_draw_half(half)
	for button in _places:
		var spot := _places[button]
		var middle := Vector2(spot.x, spot.y)
		if button == WHEEL:
			_draw_wheel(middle)
			continue
		var is_down: bool = button in _fingers.values()
		draw_circle(middle, spot.z, pressed_color if is_down else button_color, true, -1.0, true)
		draw_arc(middle, spot.z, 0.0, TAU, 48, RING_COLOR, 2.0, true)
		if WORDS.has(button):
			_draw_word(middle, WORDS[button], roundi(spot.z * 0.36))
		else:
			_draw_sign(button, middle, spot.z)


func _draw_wheel(middle: Vector2) -> void:
	var rim := pressed_color if WHEEL in _fingers.values() else Color(button_color, 0.6)
	draw_circle(middle, WHEEL_SIZE, Color(button_color, 0.2), true, -1.0, true)
	draw_arc(middle, WHEEL_SIZE - 14.0, 0.0, TAU, 64, rim, 28.0, true)
	draw_arc(middle, WHEEL_SIZE, 0.0, TAU, 64, RING_COLOR, 2.0, true)
	draw_arc(middle, WHEEL_SIZE - 28.0, 0.0, TAU, 64, RING_COLOR, 2.0, true)
	for spoke: float in [0.0, PI / 2.0, PI]:
		var way := Vector2.from_angle(_wheel_angle + spoke)
		draw_line(middle + way * 26.0, middle + way * (WHEEL_SIZE - 28.0), LINE_COLOR, 12.0, true)
	draw_circle(middle, 28.0, LINE_COLOR, true, -1.0, true)
	# The mark at the top shows how far the wheel is turned.
	draw_arc(middle, WHEEL_SIZE - 14.0, _wheel_angle - PI / 2.0 - 0.09, _wheel_angle - PI / 2.0 + 0.09,
			6, LINE_COLOR, 26.0, true)


## A small arrow at the edge of the screen, because a tap anywhere in this half steers.
func _draw_half(half: StringName) -> void:
	var way := -1.0 if half == LEFT_HALF else 1.0
	var margins := get_safe_margins()
	var tip := Vector2(margins.x + 26.0 if way < 0.0 else size.x - margins.y - 26.0, size.y * 0.56)
	var color := pressed_color if half in _fingers.values() else RING_COLOR
	draw_polyline(PackedVector2Array([tip + Vector2(-26.0 * way, -44.0), tip, tip + Vector2(-26.0 * way, 44.0)]),
			color, 9.0, true)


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
