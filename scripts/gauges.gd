class_name Gauges
extends Control
## Draws the instruments of a car: revs, speed and gear, live. Cockpit shows this picture on
## the screen behind the steering wheel. Each car has the style of the real one.

enum Style {
	## One big rev counter in the middle, like a Ferrari or a Corvette.
	CENTRE,
	## Revs on the left and speed on the right, like the American muscle cars.
	TWIN,
	## Two bent bars around the numbers, like a BMW M car.
	BARS,
	## A low, wide strip with only the most important numbers, like the Lotus.
	STRIP,
	## The display of a racing car, with shift lights and a huge gear number.
	RACE,
}

const BACK := Color(0.012, 0.014, 0.018)
const WHITE := Color(0.93, 0.95, 0.97)
const GREY := Color(0.5, 0.54, 0.6)
const RED := Color(1.0, 0.13, 0.08)
const GREEN := Color(0.2, 0.9, 0.35)
const YELLOW := Color(1.0, 0.8, 0.15)
const START_ANGLE: float = deg_to_rad(140.0)
const END_ANGLE: float = deg_to_rad(400.0)
## From here on, the rev counter is red.
const RED_ZONE: float = 0.88
const SHIFT_LIGHTS: int = 10
## The speed at the end of a dial goes up in steps of this.
const DIAL_STEP: float = 40.0

var car: Car
var style: Style = Style.CENTRE
var accent: Color = YELLOW

var _speed: float = 0.0
var _revs: float = 0.0
var _dial_max: float = 200.0


func set_up(new_car: Car, new_style: Style, new_accent: Color) -> void:
	car = new_car
	style = new_style
	accent = new_accent


func _process(delta: float) -> void:
	# Cockpit stops this picture in the other views. Being hidden doesn't reach into a viewport.
	if (get_viewport() as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var smoothing := 1.0 - exp(-18.0 * delta)
	_speed = lerpf(_speed, TextFormat.speed(car.linear_velocity.length() * 3.6), smoothing)
	_revs = lerpf(_revs, clampf(car.powertrain.rpm / car.powertrain.redline_rpm, 0.0, 1.0), smoothing)
	_dial_max = maxf(ceilf(TextFormat.speed(car.top_speed) * 1.1 / DIAL_STEP) * DIAL_STEP, 160.0)
	queue_redraw()


func _draw() -> void:
	if car == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	match style:
		Style.CENTRE:
			_draw_centre()
		Style.TWIN:
			_draw_twin()
		Style.BARS:
			_draw_bars()
		Style.STRIP:
			_draw_strip()
		Style.RACE:
			_draw_race()


func _draw_centre() -> void:
	var middle := size / 2.0
	var radius := size.y * 0.47
	_draw_rev_dial(middle, radius)
	_write(middle + Vector2(0.0, radius * 0.06), _get_gear(), radius * 0.72, _get_gear_color())
	_write(middle + Vector2(0.0, radius * 0.72), "x1000 rpm", radius * 0.13, GREY)
	var left := Vector2((middle.x - radius) / 2.0, middle.y)
	_write(left + Vector2(0.0, -radius * 0.1), str(roundi(_speed)), radius * 0.66, WHITE)
	_write(left + Vector2(0.0, radius * 0.38), TextFormat.speed_unit(), radius * 0.2, GREY)
	var right := Vector2(size.x - left.x, middle.y)
	_draw_pedals(right, radius)


func _draw_twin() -> void:
	var radius := minf(size.y * 0.47, size.x * 0.21)
	var left := Vector2(size.x * 0.22, size.y / 2.0)
	var right := Vector2(size.x * 0.78, size.y / 2.0)
	_draw_rev_dial(left, radius)
	_write(left + Vector2(0.0, radius * 0.62), "rpm", radius * 0.2, GREY)
	_draw_dial(right, radius, _speed / _dial_max, roundi(_dial_max / DIAL_STEP), roundi(DIAL_STEP), 2.0)
	_write(right + Vector2(0.0, radius * 0.62), TextFormat.speed_unit(), radius * 0.2, GREY)
	var middle := size / 2.0
	_write(middle + Vector2(0.0, -radius * 0.25), _get_gear(), radius * 0.85, _get_gear_color())
	_write(middle + Vector2(0.0, radius * 0.48), str(roundi(_speed)), radius * 0.46, WHITE)


func _draw_bars() -> void:
	var middle := size / 2.0
	var tall := size.y * 0.82
	for side: float in [-1.0, 1.0]:
		var share := _speed / _dial_max if side < 0.0 else _revs
		var steps := 16
		for i in steps:
			var at := (i + 0.5) / steps
			var bend := sin(at * PI) * size.x * 0.05
			var spot := middle + Vector2(side * (size.x * 0.27 + bend), tall * (0.5 - at))
			var is_red := side > 0.0 and at > RED_ZONE
			var color := RED if is_red else accent
			if at > share:
				color = Color(color, 0.16)
			var wide := Vector2(size.x * 0.045, tall / steps * 0.62)
			draw_rect(Rect2(spot - wide / 2.0, wide), color)
		for i in 5:
			var at := i / 4.0
			var bend := sin(at * PI) * size.x * 0.05
			var number := roundi(at * (_dial_max if side < 0.0 else car.powertrain.redline_rpm / 1000.0))
			_write(middle + Vector2(side * (size.x * 0.345 + bend), tall * (0.47 - at * 0.94)), str(number),
					size.y * 0.095, GREY)
	_write(middle + Vector2(0.0, -size.y * 0.16), str(roundi(_speed)), size.y * 0.38, WHITE)
	_write(middle + Vector2(0.0, size.y * 0.08), TextFormat.speed_unit(), size.y * 0.1, GREY)
	_write(middle + Vector2(0.0, size.y * 0.3), _get_gear(), size.y * 0.28, _get_gear_color())


func _draw_strip() -> void:
	var middle := size / 2.0
	_write(middle, str(roundi(_speed)), size.y * 0.85, WHITE)
	_write(Vector2(size.x * 0.62, size.y * 0.6), TextFormat.speed_unit(), size.y * 0.3, GREY)
	_write(Vector2(size.x * 0.36, size.y * 0.5), _get_gear(), size.y * 0.7, _get_gear_color())
	var bar := Rect2(size.x * 0.05, size.y * 0.38, size.x * 0.24, size.y * 0.24)
	_draw_bar(bar, _revs, RED if _revs > RED_ZONE else accent)
	bar.position.x = size.x * 0.71
	_draw_bar(bar, car.accelerate_input, GREEN)


func _draw_race() -> void:
	var middle := size / 2.0
	var unit := size.y
	for i in SHIFT_LIGHTS:
		var at := 0.55 + 0.4 * i / (SHIFT_LIGHTS - 1.0)
		var color := GREEN if i < 4 else YELLOW if i < 7 else RED
		var spot := Vector2(size.x * (0.1 + 0.8 * i / (SHIFT_LIGHTS - 1.0)), unit * 0.09)
		draw_circle(spot, unit * 0.045, color if _revs > at else Color(color, 0.14), true, -1.0, true)
	draw_rect(Rect2(middle + Vector2(-0.17, -0.29) * unit, Vector2(0.34, 0.5) * unit), Color(accent, 0.9), false, unit * 0.012)
	_write(middle + Vector2(0.0, -0.04) * unit, _get_gear(), unit * 0.5, _get_gear_color())
	var left := Vector2((middle.x - 0.17 * unit) / 2.0, unit * 0.5)
	_write(left + Vector2(0.0, -0.1) * unit, str(roundi(_speed)), unit * 0.24, WHITE)
	_write(left + Vector2(0.0, 0.09) * unit, TextFormat.speed_unit(), unit * 0.09, GREY)
	var right := Vector2(size.x - left.x, unit * 0.5)
	_write(right + Vector2(0.0, -0.1) * unit, str(roundi(_revs * car.powertrain.redline_rpm / 10.0) * 10), unit * 0.17, WHITE)
	_write(right + Vector2(0.0, 0.09) * unit, "rpm", unit * 0.09, GREY)
	var wide := size.x * 0.42
	_draw_bar(Rect2(size.x * 0.05, unit * 0.84, wide, unit * 0.07), car.brake_input, RED)
	_draw_bar(Rect2(size.x * 0.53, unit * 0.84, wide, unit * 0.07), car.accelerate_input, GREEN)


## The rev counter goes on a little after the redline, up to a whole thousand.
func _draw_rev_dial(middle: Vector2, radius: float) -> void:
	var redline := car.powertrain.redline_rpm / 1000.0
	var last := ceili(redline)
	_draw_dial(middle, radius, _revs * redline / last, last, 1, RED_ZONE * redline / last)


## A round dial. Its numbers go up to steps x step.
func _draw_dial(middle: Vector2, radius: float, share: float, steps: int, step: int, red_from: float) -> void:
	draw_circle(middle, radius, Color(0.03, 0.034, 0.042), true, -1.0, true)
	draw_arc(middle, radius * 0.97, START_ANGLE, END_ANGLE, 48, Color(accent, 0.55), radius * 0.03, true)
	if red_from < 1.0:
		draw_arc(middle, radius * 0.92, lerpf(START_ANGLE, END_ANGLE, red_from), END_ANGLE, 12, RED, radius * 0.08, true)
	for i in steps * 2 + 1:
		var way := Vector2.from_angle(lerpf(START_ANGLE, END_ANGLE, i / (steps * 2.0)))
		var is_big := i % 2 == 0
		draw_line(middle + way * radius * (0.82 if is_big else 0.88), middle + way * radius * 0.95, WHITE,
				radius * (0.035 if is_big else 0.018), true)
		if is_big:
			_write(middle + way * radius * 0.66, str(i / 2 * step), radius * (0.2 if step == 1 else 0.15), WHITE)
	var needle := Vector2.from_angle(lerpf(START_ANGLE, END_ANGLE, clampf(share, 0.0, 1.02)))
	# The gear stands in the middle of the big dial, so the needle starts further out.
	var from := 0.42 if style == Style.CENTRE else 0.0
	draw_line(middle + needle * radius * from, middle + needle * radius * 0.9, RED, radius * 0.045, true)
	if from == 0.0:
		draw_circle(middle, radius * 0.1, GREY, true, -1.0, true)


## How far the brake and the accelerator are pressed.
func _draw_pedals(middle: Vector2, radius: float) -> void:
	for side: float in [-1.0, 1.0]:
		var share := car.brake_input if side < 0.0 else car.accelerate_input
		var color := RED if side < 0.0 else GREEN
		var bar := Rect2(middle.x + side * radius * 0.24 - radius * 0.1, middle.y - radius * 0.55, radius * 0.2, radius * 1.1)
		draw_rect(bar, Color(color, 0.16))
		var full := bar.size.y * clampf(share, 0.0, 1.0)
		draw_rect(Rect2(bar.position.x, bar.end.y - full, bar.size.x, full), color)


func _draw_bar(bar: Rect2, share: float, color: Color) -> void:
	draw_rect(bar, Color(color, 0.16))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(share, 0.0, 1.0), bar.size.y)), color)


func _get_gear() -> String:
	return car.powertrain.get_gear_name()


## Red means: time to change up.
func _get_gear_color() -> Color:
	return RED if _revs > RED_ZONE and not car.powertrain.is_electric() else accent


func _write(middle: Vector2, text: String, height: float, color: Color) -> void:
	var font := get_theme_default_font()
	var font_size := maxi(roundi(height), 1)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var drop := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, middle + Vector2(-width / 2.0, drop), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
