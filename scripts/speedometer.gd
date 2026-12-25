class_name Speedometer
extends Control
## A round speedometer with a needle, a number and the gear. Set the car on the HUD.

## The number at the end of the dial.
@export_range(60.0, 400.0, 20.0, "suffix:km/h") var dial_max: float = 160.0
@export_range(10.0, 50.0, 10.0, "suffix:km/h") var number_spacing: float = 20.0
## How quickly the needle follows the speed. Lower = lazier.
@export_range(1.0, 40.0, 1.0) var needle_smoothing: float = 14.0

const START_ANGLE: float = deg_to_rad(140.0)
const END_ANGLE: float = deg_to_rad(400.0)
const FACE_COLOR := Color(0.04, 0.05, 0.07, 0.6)
const COMPACT_SIZE := Vector2(144.0, 56.0)
const MARK_COLOR := Color(0.85, 0.88, 0.92)
const GEAR_COLOR := Color(1.0, 0.82, 0.3)
const SHIFT_LIGHT: float = 0.92
const LAMP_COLOR := Color(0.35, 0.95, 0.45)
const NEEDLE_COLOR := Color(0.95, 0.2, 0.15)

## Shows only the number, for the view from the driver's seat.
var compact: bool = false
var car: Car

var _shown_speed: float = 0.0


## Faster cars get a dial with bigger numbers.
func show_car(new_car: Car) -> void:
	car = new_car
	var fastest := car.top_speed
	if fastest > dial_max:
		number_spacing = 40.0
		dial_max = ceilf(fastest / number_spacing) * number_spacing


func _process(delta: float) -> void:
	if car == null:
		return
	var speed := car.linear_velocity.length() * 3.6
	_shown_speed = lerpf(_shown_speed, speed, 1.0 - exp(-needle_smoothing * delta))
	queue_redraw()


func _get_gear() -> String:
	if car.powertrain.gear < 0:
		return "R"
	return "N" if car.held or car.powertrain.gear == 0 else str(car.powertrain.gear)


## Red means: time to change up.
func _get_gear_color() -> Color:
	return NEEDLE_COLOR if car.powertrain.get_revs() > SHIFT_LIGHT else GEAR_COLOR


func _draw() -> void:
	if car == null:
		return
	var centre := size / 2.0
	var radius := minf(size.x, size.y) / 2.0
	var font := get_theme_default_font()
	if compact:
		var box := Rect2(size - COMPACT_SIZE, COMPACT_SIZE)
		draw_rect(box, FACE_COLOR)
		_draw_centred(font, box.position + Vector2(48.0, 28.0), str(roundi(_shown_speed)), 40, Color.WHITE)
		_draw_centred(font, box.position + Vector2(112.0, 40.0), "km/h", 14, MARK_COLOR)
		_draw_centred(font, box.position + Vector2(112.0, 18.0), _get_gear(), 22, _get_gear_color())
		_draw_lamp(box.position + Vector2(-24.0, 28.0))
		return

	draw_circle(centre, radius, FACE_COLOR, true, -1.0, true)
	draw_arc(centre, radius - 6.0, START_ANGLE, END_ANGLE, 64, Color(MARK_COLOR, 0.35), 3.0, true)
	draw_arc(centre, radius - 6.0, START_ANGLE, _get_angle(_shown_speed), 64, NEEDLE_COLOR, 4.0, true)

	var mark := 0.0
	while mark <= dial_max:
		var direction := Vector2.from_angle(_get_angle(mark))
		draw_line(centre + direction * (radius - 16.0), centre + direction * (radius - 7.0),
				MARK_COLOR, 2.0, true)
		_draw_centred(font, centre + direction * (radius - 32.0), str(roundi(mark)), 14, MARK_COLOR)
		mark += number_spacing

	var needle := Vector2.from_angle(_get_angle(_shown_speed))
	draw_line(centre - needle * 10.0, centre + needle * (radius - 46.0), NEEDLE_COLOR, 4.0, true)
	draw_circle(centre, 7.0, NEEDLE_COLOR, true, -1.0, true)

	_draw_centred(font, centre + Vector2(0.0, radius * 0.48), str(roundi(_shown_speed)), 40, Color.WHITE)
	_draw_centred(font, centre + Vector2(0.0, radius * 0.76), "km/h", 14, MARK_COLOR)
	_draw_centred(font, centre + Vector2(0.0, -radius * 0.3), _get_gear(), 26, _get_gear_color())
	_draw_lamp(centre + Vector2(radius * 0.36, -radius * 0.3))


## The green sign for the headlights, as in a real car. Only when they are on.
func _draw_lamp(middle: Vector2) -> void:
	if not car.headlights.is_on:
		return
	draw_arc(middle, 7.0, -PI / 2.0, PI / 2.0, 12, LAMP_COLOR, 2.0, true)
	draw_line(middle + Vector2(0.0, -7.0), middle + Vector2(0.0, 7.0), LAMP_COLOR, 2.0, true)
	for y: float in [-5.0, 0.0, 5.0]:
		draw_line(middle + Vector2(-5.0, y), middle + Vector2(-13.0, y + 3.0), LAMP_COLOR, 2.0, true)


func _get_angle(speed: float) -> float:
	return lerpf(START_ANGLE, END_ANGLE, clampf(speed / dial_max, 0.0, 1.0))


func _draw_centred(font: Font, middle: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var drop := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, middle + Vector2(-width / 2.0, drop), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
