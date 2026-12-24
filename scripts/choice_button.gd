class_name ChoiceButton
extends Button
## A button that steps through a list of choices. Press Enter for the next one, or
## use left and right. Clicking the left part goes back.

signal chosen(index: int)

@export var label: String = ""
@export var choices: PackedStringArray

var selected: int = 0

## True after a mouse click on the left part of the button.
var _clicked_left: bool = false


func _ready() -> void:
	pressed.connect(_on_pressed)


func _on_pressed() -> void:
	_step(-1 if _clicked_left else 1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_clicked_left = event.position.x < size.x * 0.35
	elif event is InputEventKey or event is InputEventJoypadButton:
		_clicked_left = false
	if event.is_action_pressed("ui_right"):
		_step(1)
		accept_event()
	elif event.is_action_pressed("ui_left"):
		_step(-1)
		accept_event()


## Shows a choice without sending the signal.
func show_choice(index: int) -> void:
	selected = index
	var start := "" if label == "" else label + ":  "
	text = "%s‹  %s  ›" % [start, choices[index]]


func _step(direction: int) -> void:
	show_choice(posmod(selected + direction, choices.size()))
	chosen.emit(selected)
