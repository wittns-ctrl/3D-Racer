class_name ChoiceButton
extends Button
## A button that steps through a list of choices. Click it or press Enter for
## the next one, or use left and right.

signal chosen(index: int)

@export var label: String = ""
@export var choices: PackedStringArray

var selected: int = 0


func _ready() -> void:
	pressed.connect(_step.bind(1))


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right"):
		_step(1)
		accept_event()
	elif event.is_action_pressed("ui_left"):
		_step(-1)
		accept_event()


## Shows a choice without sending the signal.
func show_choice(index: int) -> void:
	selected = index
	text = "%s:  ‹ %s ›" % [label, choices[index]]


func _step(direction: int) -> void:
	show_choice(posmod(selected + direction, choices.size()))
	chosen.emit(selected)
