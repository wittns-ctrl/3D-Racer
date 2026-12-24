extends CanvasLayer
## Shows the keys and gamepad buttons, and lets the player change them.
## Used by the main menu and the pause menu: call open(), then wait for closed.

signal closed

const COLUMNS: Array[String] = ["", "Key", "Second key", "Gamepad"]
const HELP: String = "Choose a box to change it."

## The box being changed, or null.
var _waiting: Button
var _action: StringName
var _slot: Controls.Slot
## Every box, with its action and slot.
var _boxes: Dictionary[Button, Array] = {}

@onready var _table: GridContainer = $Shade/Centre/Panel/Rows/Table
@onready var _message: Label = $Shade/Centre/Panel/Rows/Message
@onready var _defaults_button: Button = $Shade/Centre/Panel/Rows/Buttons/Defaults
@onready var _back_button: Button = $Shade/Centre/Panel/Rows/Buttons/Back


func _ready() -> void:
	hide()
	_defaults_button.pressed.connect(_reset_to_defaults)
	_back_button.pressed.connect(close)
	for title in COLUMNS:
		_add_label(title, HORIZONTAL_ALIGNMENT_CENTER)
	for action in Controls.NAMES:
		_add_label(Controls.NAMES[action], HORIZONTAL_ALIGNMENT_LEFT)
		for slot: Controls.Slot in Controls.Slot.values():
			_add_box(action, slot)
	# Pause can't be changed, so there is always a way back to the menu.
	_add_label("Pause", HORIZONTAL_ALIGNMENT_LEFT)
	_add_label("Esc", HORIZONTAL_ALIGNMENT_CENTER)
	_add_label("", HORIZONTAL_ALIGNMENT_CENTER)
	_add_label("Start", HORIZONTAL_ALIGNMENT_CENTER)


func open() -> void:
	_waiting = null
	_message.text = HELP
	_show_names()
	show()
	_back_button.grab_focus()


func close() -> void:
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting != null:
		_wait_for_press(event)
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _add_label(text: String, alignment: HorizontalAlignment) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", 20)
	_table.add_child(label)


func _add_box(action: StringName, slot: Controls.Slot) -> void:
	var box := Button.new()
	box.custom_minimum_size = Vector2(180, 40)
	box.add_theme_font_size_override("font_size", 20)
	box.pressed.connect(_start_waiting.bind(box))
	_table.add_child(box)
	_boxes[box] = [action, slot]


func _show_names() -> void:
	for box in _boxes:
		box.text = Controls.get_slot_name(_boxes[box][0], _boxes[box][1])


func _start_waiting(box: Button) -> void:
	_waiting = box
	_action = _boxes[box][0]
	_slot = _boxes[box][1]
	box.text = "..."
	var what := "button on the gamepad" if _slot == Controls.Slot.GAMEPAD else "key"
	_message.text = "Press a %s for \"%s\". Esc cancels." % [what, Controls.NAMES[_action]]


func _wait_for_press(event: InputEvent) -> void:
	# Nothing else may react to the key while it is being chosen.
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed or event.is_action_pressed("ui_cancel") \
			and (event is InputEventKey or _slot != Controls.Slot.GAMEPAD):
		_stop_waiting(HELP)
		return
	if not _is_usable(event):
		return
	var chosen := Controls.make_event(event)
	if event is InputEventKey and chosen.physical_keycode in Controls.RESERVED_KEYS \
			or event is InputEventJoypadButton and event.button_index == Controls.RESERVED_BUTTON:
		_message.text = "%s is already used by the game. Try another." % Controls.get_event_name(chosen)
		return
	var message := Controls.change(_action, _slot, chosen)
	_stop_waiting(message if message != "" else HELP)


## True for a fresh press of the right kind: a key, or something on the gamepad.
func _is_usable(event: InputEvent) -> bool:
	if _slot != Controls.Slot.GAMEPAD:
		return event is InputEventKey and event.pressed and not event.echo
	if event is InputEventJoypadMotion:
		return absf(event.axis_value) > 0.6 and event.axis in Controls.AXIS_NAMES
	return event is InputEventJoypadButton and event.pressed


func _stop_waiting(message: String) -> void:
	_waiting = null
	_message.text = message
	_show_names()


func _reset_to_defaults() -> void:
	Controls.reset_to_defaults()
	_message.text = "All controls are back to normal."
	_show_names()
