class_name Phone
## Tells whether the game runs on a phone or tablet. To try the phone version on a computer:
## godot --path . -- --phone

static var is_on: bool = OS.has_feature("mobile") or "--phone" in OS.get_cmdline_user_args()


## Presses an action for a moment, as if it had a button.
static func press_once(action: StringName) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = is_pressed
		Input.parse_input_event(event)
