extends CanvasLayer
## The settings, on four pages: driving, controls, screen and sound.
## Used by the main menu and the pause menu: call open(), then wait for closed.
## To add a setting, add it to GameSettings.SETTINGS and to PAGES here.

signal closed

## Seconds of engine sound played after moving a slider, to hear the volume.
const SAMPLE_TIME: float = 0.6
const FONT_SIZE: int = 21
const ROW_SIZE := Vector2(460.0, 52.0)
const TAB_SIZE := Vector2(200.0, 48.0)
const ON_OFF: Array[String] = ["Off", "On"]
## The bus on which each volume can be heard. The music itself plays all the time.
const SAMPLE_BUSES: Dictionary[StringName, StringName] = {
	&"volume": &"Master", &"engine_volume": &"Engine", &"effects_volume": &"Effects",
	&"rivals_volume": &"Rivals"}
## These have no use on a phone, which is always fullscreen and has no gears or gamepad.
const NOT_ON_PHONES: Array[StringName] = [
	&"manual_gears", &"dead_zone", &"vibration", &"fullscreen", &"vsync"]
const ONLY_ON_PHONES: Array[StringName] = [&"phone_steering"]

## The settings on each page. A list of words is a button with choices. Numbers are a slider: the
## lowest and highest value, the step and how it is written. The last text explains it.
const PAGES: Dictionary[String, Array] = {
	"Driving": [
		[&"auto_accelerate", "Auto accelerate", ON_OFF, "The car accelerates by itself. You only steer and brake."],
		[&"manual_gears", "Gears", ["Automatic", "Manual"], "Manual: you change gear yourself."],
		[&"driving_line", "Braking line", ["Off", "Corners", "Full"], "Dashes on the road: green = go, yellow = lift off, red = brake."],
		[&"damage", "Damage", ON_OFF, "Crashes leave dents and scratches. The car still drives the same."],
		[&"abs_brakes", "ABS brakes", ON_OFF, "Keeps the wheels turning while you brake, so you can still steer. Off is harder."],
		[&"traction_control", "Traction control", ON_OFF, "Stops the wheels from spinning when you accelerate. Off is harder."],
		[&"stability_control", "Stability control", ON_OFF, "Holds the car steady in corners and helps it out of a spin. Off is harder."],
	],
	"Controls": [
		[&"phone_steering", "Steer with", ["Arrows", "Tilt", "Wheel", "Tap"], "Two arrows, tilting the phone, a steering wheel, or tapping the left or right half of the screen."],
		[&"steering_speed", "Steering speed", [50, 150, 10, "%d%%"], "How quickly the wheels turn when you steer."],
		[&"dead_zone", "Stick dead zone", [0, 40, 5, "%d%%"], "Raise this if the car steers by itself with a worn gamepad."],
		[&"vibration", "Vibration", ON_OFF, "The gamepad shakes in crashes, in slides and on grass."],
	],
	"Screen": [
		[&"graphics", "Graphics", ["Low", "Medium", "High"], "Low is the fastest. High needs a strong computer."],
		[&"fullscreen", "Fullscreen", ON_OFF, "The game fills the whole screen."],
		[&"frame_limit", "Frame limit", ["Off", "30", "60", "120"], "The most pictures per second. A limit keeps the computer cooler and quieter."],
		[&"vsync", "V-Sync", ON_OFF, "Stops the picture from tearing. Off reacts a little faster."],
		[&"brightness", "Brightness", [50, 150, 5, "%d%%"], "Makes the picture darker or brighter."],
		[&"field_of_view", "Field of view", [-15, 25, 5, "%+d°"], "How much you see to the left and right."],
		[&"speed_effect", "Speed effect", ON_OFF, "The view gets wider at high speed. Turn it off if it makes you dizzy."],
		[&"miles", "Speed in", ["km/h", "mph"], "The unit on every speedometer."],
		[&"show_map", "Map", ON_OFF, "The map of the track during a race."],
		[&"show_places", "Place signs", ON_OFF, "The signs 1st, 2nd and so on above the other cars."],
		[&"clear_colors", "Colour-blind line", ON_OFF, "The braking line in blue, white and orange."],
		[&"show_fps", "FPS counter", ON_OFF, "Shows how smoothly the game runs. F4 does the same."],
	],
	"Sound": [
		[&"volume", "Volume", [0, 100, 5, "%d%%"], "The whole game."],
		[&"music", "Music", [0, 100, 5, "%d%%"], "The music in the menu and in races."],
		[&"engine_volume", "Your engine", [0, 100, 5, "%d%%"], "The engine of your car."],
		[&"effects_volume", "Effects", [0, 100, 5, "%d%%"], "Tyres, crashes and wind."],
		[&"rivals_volume", "Other cars", [0, 100, 5, "%d%%"], "The engines of the other cars."],
	],
}

## Holds the graphics settings. See graphics_quality.gd.
var _daylight: Node
var _page: String = "Driving"
var _tabs: Dictionary[String, Button] = {}
## The row of each setting on this page: a ChoiceButton or a SliderRow.
var _rows: Dictionary[StringName, Control] = {}

@onready var _tab_row: HBoxContainer = $Shade/Centre/Panel/Rows/Tabs
@onready var _columns: Array[VBoxContainer] = [
	$Shade/Centre/Panel/Rows/Page/Left, $Shade/Centre/Panel/Rows/Page/Right]
@onready var _help: Label = $Shade/Centre/Panel/Rows/Help
@onready var _defaults_button: Button = $Shade/Centre/Panel/Rows/Buttons/Defaults
@onready var _back_button: Button = $Shade/Centre/Panel/Rows/Buttons/Back
@onready var _sample: AudioStreamPlayer = $Sample
@onready var _sample_timer: Timer = $SampleTimer


func _ready() -> void:
	hide()
	_daylight = get_tree().get_first_node_in_group("graphics")
	# F1, F2 and F3 work here too.
	_daylight.quality_chosen.connect(func(_index: int) -> void: _show_values())
	for page in PAGES:
		var tab := Button.new()
		tab.text = page
		tab.custom_minimum_size = TAB_SIZE
		tab.add_theme_font_size_override("font_size", 23)
		tab.pressed.connect(_show_page.bind(page))
		# With keys or a gamepad, moving to a tab is enough.
		tab.focus_entered.connect(_show_page.bind(page))
		_tab_row.add_child(tab)
		_tabs[page] = tab
	_defaults_button.pressed.connect(_reset_to_defaults)
	_back_button.pressed.connect(close)
	_sample_timer.timeout.connect(_sample.stop)


func open() -> void:
	show()
	_show_page("Driving")
	_tabs["Driving"].grab_focus()


func close() -> void:
	_sample.stop()
	GameSettings.save()
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()


func _show_page(page: String) -> void:
	if page == _page and not _rows.is_empty():
		return
	_page = page
	for each in _tabs:
		_tabs[each].theme_type_variation = &"MainButton" if each == page else &""
	for row: Control in _rows.values():
		row.free()
	_rows.clear()
	_help.text = ""
	var settings := PAGES[page].filter(func(setting: Array) -> bool:
		return not setting[0] in (NOT_ON_PHONES if Phone.is_on else ONLY_ON_PHONES))
	for i in settings.size():
		var is_left := i < ceili(settings.size() / 2.0)
		_add_row(settings[i], _columns[0 if is_left else 1])
	_connect_focus()
	_show_values()


func _add_row(setting: Array, column: VBoxContainer) -> void:
	var its_name: StringName = setting[0]
	var choices: Array = setting[2]
	var row: Control
	if choices[0] is String:
		var button := ChoiceButton.new()
		button.label = setting[1]
		button.choices = PackedStringArray(choices)
		button.add_theme_font_size_override("font_size", FONT_SIZE)
		button.chosen.connect(_on_changed.bind(its_name))
		row = button
	else:
		var slider := SliderRow.new(setting[1], choices[0], choices[1], choices[2], choices[3], FONT_SIZE)
		slider.changed.connect(_on_changed.bind(its_name))
		row = slider
	row.custom_minimum_size = ROW_SIZE
	column.add_child(row)
	_rows[its_name] = row
	var explain := _help.set_text.bind(setting[3])
	_get_focus(row).focus_entered.connect(explain)
	_get_focus(row).mouse_entered.connect(explain)


## Left and right change a value, so up and down go through both columns, one after the other.
func _connect_focus() -> void:
	var tab := _tabs[_page]
	var order: Array[Control] = [tab]
	for row: Control in _rows.values():
		order.append(_get_focus(row))
	order.append(_back_button)
	for i in order.size() - 1:
		order[i].focus_neighbor_bottom = order[i].get_path_to(order[i + 1])
		order[i + 1].focus_neighbor_top = order[i + 1].get_path_to(order[i])
	_defaults_button.focus_neighbor_top = _back_button.focus_neighbor_top


## The part of a row that keys and gamepads can choose.
func _get_focus(row: Control) -> Control:
	return (row as SliderRow).slider if row is SliderRow else row


func _show_values() -> void:
	for setting in _rows:
		var value := int(GameSettings.read(setting))
		if _rows[setting] is SliderRow:
			(_rows[setting] as SliderRow).show_value(value)
		else:
			(_rows[setting] as ChoiceButton).show_choice(value)


func _on_changed(value: int, setting: StringName) -> void:
	GameSettings.change(setting, value)
	GameSettings.apply()
	_daylight.apply_settings()
	match setting:
		&"graphics":
			_daylight.choose_quality(value)
		&"fullscreen":
			GameSettings.apply_fullscreen()
			GameSettings.save()
	if SAMPLE_BUSES.has(setting):
		_sample.bus = SAMPLE_BUSES[setting]
		if not _sample.playing:
			_sample.play()
		_sample_timer.start(SAMPLE_TIME)


func _reset_to_defaults() -> void:
	var was_fullscreen := GameSettings.fullscreen
	GameSettings.reset_to_defaults()
	GameSettings.apply()
	if was_fullscreen != GameSettings.fullscreen:
		GameSettings.apply_fullscreen()
	_daylight.apply_settings()
	_daylight.choose_quality(GameSettings.graphics)
	_show_values()
	_help.text = "All settings are back to normal."
