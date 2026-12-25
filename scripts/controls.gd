class_name Controls
## The keys and gamepad buttons for driving. The defaults are in the project's
## Input Map. Changes made on the controls screen are saved between games.

const SAVE_PATH: String = "user://controls.cfg"

## Every action has a key, a second key and something on the gamepad.
enum Slot { KEY, SECOND_KEY, GAMEPAD }

## The actions players can change, in the order the controls screen shows them.
const NAMES: Dictionary[StringName, String] = {
	&"accelerate": "Accelerate",
	&"brake": "Brake / reverse",
	&"steer_left": "Steer left",
	&"steer_right": "Steer right",
	&"handbrake": "Drift / handbrake",
	&"shift_up": "Gear up",
	&"shift_down": "Gear down",
	&"reset_car": "Back to the road",
	&"change_camera": "Change camera",
	&"look_behind": "Look behind",
	&"headlights": "Headlights",
}

## These always do the same thing, so they can't be used for driving.
const RESERVED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_F4]
const RESERVED_BUTTON: JoyButton = JOY_BUTTON_START

const BUTTON_NAMES: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Left stick press", JOY_BUTTON_RIGHT_STICK: "Right stick press",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
## Each stick direction: the name for minus, then the name for plus.
const AXIS_NAMES: Dictionary[int, Array] = {
	JOY_AXIS_LEFT_X: ["Left stick left", "Left stick right"],
	JOY_AXIS_LEFT_Y: ["Left stick up", "Left stick down"],
	JOY_AXIS_RIGHT_X: ["Right stick left", "Right stick right"],
	JOY_AXIS_RIGHT_Y: ["Right stick up", "Right stick down"],
	JOY_AXIS_TRIGGER_LEFT: ["LT", "LT"],
	JOY_AXIS_TRIGGER_RIGHT: ["RT", "RT"],
}

## For each action, what is in its three slots. An empty slot is null.
static var _slots: Dictionary[StringName, Array] = {}


static func _static_init() -> void:
	_read_defaults()
	_load()
	_apply()


static func get_slot_name(action: StringName, slot: Slot) -> String:
	return get_event_name(_slots[action][slot])


## For messages, for example "R (Y on a gamepad)".
static func get_hint(action: StringName) -> String:
	var key := get_slot_name(action, Slot.KEY)
	if _slots[action][Slot.KEY] == null:
		key = get_slot_name(action, Slot.SECOND_KEY)
	return "%s (%s on a gamepad)" % [key, get_slot_name(action, Slot.GAMEPAD)]


static func get_event_name(event: InputEvent) -> String:
	if event is InputEventKey:
		# The letter printed on the player's own keyboard.
		var key := DisplayServer.keyboard_get_label_from_physical(event.physical_keycode)
		return OS.get_keycode_string(key if key != KEY_NONE else event.physical_keycode)
	if event is InputEventJoypadButton:
		return BUTTON_NAMES.get(event.button_index, "Button %d" % event.button_index)
	if event is InputEventJoypadMotion and event.axis in AXIS_NAMES:
		return AXIS_NAMES[event.axis][0 if event.axis_value < 0.0 else 1]
	return "-"


## Puts a key or button in a slot. If another action was using it, the two swap.
## Returns a message for the player, which is empty when there is nothing to say.
static func change(action: StringName, slot: Slot, event: InputEvent) -> String:
	var old: InputEvent = _slots[action][slot]
	var message := ""
	for other in NAMES:
		for other_slot: Slot in Slot.values():
			if not _is_same(_slots[other][other_slot], event):
				continue
			if other != action:
				if old == null and _count_keys(other) == 1:
					return "%s is the only key for \"%s\"." % [get_event_name(event), NAMES[other]]
				message = "%s was used for \"%s\". The two have swapped." % [
						get_event_name(event), NAMES[other]]
				if old == null:
					message = "%s is no longer used for \"%s\"." % [
							get_event_name(event), NAMES[other]]
			_slots[other][other_slot] = old
	_slots[action][slot] = event
	_apply()
	_save()
	return message


static func reset_to_defaults() -> void:
	_read_defaults()
	_apply()
	_save()


## A clean copy of a pressed key, button or stick. Null if it isn't one of those.
static func make_event(pressed: InputEvent) -> InputEvent:
	if pressed is InputEventKey:
		var key: Key = pressed.physical_keycode
		return _from_text("key:%d" % (key if key != KEY_NONE else pressed.keycode))
	if pressed is InputEventJoypadButton:
		return _from_text("button:%d" % pressed.button_index)
	if pressed is InputEventJoypadMotion:
		return _from_text("axis:%d:%d" % [pressed.axis, -1 if pressed.axis_value < 0.0 else 1])
	return null


static func _count_keys(action: StringName) -> int:
	return int(_slots[action][Slot.KEY] != null) + int(_slots[action][Slot.SECOND_KEY] != null)


static func _is_same(a: InputEvent, b: InputEvent) -> bool:
	return a != null and _to_text(a) == _to_text(b)


static func _read_defaults() -> void:
	for action in NAMES:
		var slots: Array = [null, null, null]
		for event: InputEvent in ProjectSettings.get_setting("input/%s" % action)["events"]:
			if not event is InputEventKey:
				slots[Slot.GAMEPAD] = event
			elif slots[Slot.KEY] == null:
				slots[Slot.KEY] = event
			else:
				slots[Slot.SECOND_KEY] = event
		_slots[action] = slots


static func _apply() -> void:
	for action in NAMES:
		InputMap.action_erase_events(action)
		for event: InputEvent in _slots[action]:
			if event != null:
				InputMap.action_add_event(action, event)


static func _save() -> void:
	var file := ConfigFile.new()
	for action in NAMES:
		file.set_value("controls", action, _slots[action].map(_to_text))
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the controls: %s" % error_string(error))


static func _load() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	for action in NAMES:
		var saved: Variant = file.get_value("controls", action, null)
		# Keep the defaults if the file was damaged or edited by hand.
		if not saved is Array or saved.size() != Slot.size():
			continue
		var events: Array = saved.map(func(text: Variant) -> InputEvent: return _from_text(str(text)))
		var has_key := events[Slot.KEY] is InputEventKey or events[Slot.SECOND_KEY] is InputEventKey
		if has_key and events[Slot.GAMEPAD] != null and not events[Slot.GAMEPAD] is InputEventKey:
			_slots[action] = events
	_clear_doubles(file)


## An action added in a newer version of the game isn't in an older save file. Its
## default key may already be used for something the player chose.
static func _clear_doubles(file: ConfigFile) -> void:
	for action in NAMES:
		if file.has_section_key("controls", action):
			continue
		for slot: Slot in Slot.values():
			for other in NAMES:
				if other != action and _slots[other].any(_is_same.bind(_slots[action][slot])):
					_slots[action][slot] = null


## Turns a key or button into text for the save file, such as "key:87".
static func _to_text(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key:%d" % event.physical_keycode
	if event is InputEventJoypadButton:
		return "button:%d" % event.button_index
	if event is InputEventJoypadMotion:
		return "axis:%d:%d" % [event.axis, signf(event.axis_value)]
	return ""


static func _from_text(text: String) -> InputEvent:
	var parts := text.split(":")
	var event: InputEvent = null
	if parts[0] == "key" and parts.size() == 2:
		event = InputEventKey.new()
		event.physical_keycode = int(parts[1]) as Key
	elif parts[0] == "button" and parts.size() == 2:
		event = InputEventJoypadButton.new()
		event.button_index = int(parts[1]) as JoyButton
	elif parts[0] == "axis" and parts.size() == 3:
		event = InputEventJoypadMotion.new()
		event.axis = int(parts[1]) as JoyAxis
		event.axis_value = float(parts[2])
	if event != null:
		# Any keyboard or gamepad, not only the first one.
		event.device = -1
	return event
