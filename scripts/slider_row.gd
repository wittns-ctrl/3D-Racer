class_name SliderRow
extends HBoxContainer
## A name, a slider and its value, for the settings page.

signal changed(value: int)

const CHOSEN_COLOR := Color(1.0, 0.82, 0.3)

var slider := HSlider.new()
var _name := Label.new()
var _value := Label.new()
## How the value is written, for example "%d%%".
var _format: String


func _init(title: String, lowest: int, highest: int, step: int, format: String, font_size: int) -> void:
	_format = format
	add_theme_constant_override("separation", 12)
	_name.text = title
	_name.custom_minimum_size.x = 176.0
	slider.min_value = lowest
	slider.max_value = highest
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_value.custom_minimum_size.x = 64.0
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in [_name, _value]:
		label.add_theme_font_size_override("font_size", font_size)
	add_child(_name)
	add_child(slider)
	add_child(_value)
	# A slider has no outline when it is chosen, so its name lights up instead.
	slider.focus_entered.connect(_name.set_modulate.bind(CHOSEN_COLOR))
	slider.focus_exited.connect(_name.set_modulate.bind(Color.WHITE))
	slider.value_changed.connect(func(value: float) -> void:
		_value.text = _format % roundi(value)
		changed.emit(roundi(value)))


## Shows a value without sending the signal.
func show_value(value: int) -> void:
	slider.set_value_no_signal(value)
	_value.text = _format % value
