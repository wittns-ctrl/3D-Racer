extends CanvasLayer
## Volume, music, fullscreen, graphics and gamepad vibration.
## Used by the main menu and the pause menu: call open(), then wait for closed.

signal closed

## Seconds of engine sound played after moving the slider, to hear the volume.
const SAMPLE_TIME: float = 0.6
const CHOSEN_COLOR := Color(1.0, 0.82, 0.3)

## Holds the graphics settings. See graphics_quality.gd.
var _daylight: Node

@onready var _volume_name: Label = $Shade/Centre/Panel/Rows/Volume/Name
@onready var _volume: HSlider = $Shade/Centre/Panel/Rows/Volume/Slider
@onready var _volume_label: Label = $Shade/Centre/Panel/Rows/Volume/Percent
@onready var _music_name: Label = $Shade/Centre/Panel/Rows/Music/Name
@onready var _music: HSlider = $Shade/Centre/Panel/Rows/Music/Slider
@onready var _music_label: Label = $Shade/Centre/Panel/Rows/Music/Percent
@onready var _fullscreen: ChoiceButton = $Shade/Centre/Panel/Rows/Fullscreen
@onready var _graphics: ChoiceButton = $Shade/Centre/Panel/Rows/Graphics
@onready var _driving_line: ChoiceButton = $Shade/Centre/Panel/Rows/DrivingLine
@onready var _vibration: ChoiceButton = $Shade/Centre/Panel/Rows/Vibration
@onready var _gears: ChoiceButton = $Shade/Centre/Panel/Rows/Gears
@onready var _gas: ChoiceButton = $Shade/Centre/Panel/Rows/Gas
@onready var _back_button: Button = $Shade/Centre/Panel/Rows/Back
@onready var _sample: AudioStreamPlayer = $Sample
@onready var _sample_timer: Timer = $SampleTimer


func _ready() -> void:
	hide()
	_daylight = get_tree().get_first_node_in_group("graphics")
	# Sliders have no outline when chosen, so the name lights up instead.
	_volume.focus_entered.connect(_volume_name.set_modulate.bind(CHOSEN_COLOR))
	_volume.focus_exited.connect(_volume_name.set_modulate.bind(Color.WHITE))
	_volume.value_changed.connect(_on_volume_changed)
	_music.focus_entered.connect(_music_name.set_modulate.bind(CHOSEN_COLOR))
	_music.focus_exited.connect(_music_name.set_modulate.bind(Color.WHITE))
	_music.value_changed.connect(_on_music_changed)
	_fullscreen.chosen.connect(_on_fullscreen_chosen)
	_graphics.chosen.connect(_daylight.choose_quality)
	# F1, F2 and F3 work here too.
	_daylight.quality_chosen.connect(_graphics.show_choice)
	_driving_line.chosen.connect(func(index: int) -> void:
		GameSettings.driving_line = index as DrivingLine.Mode)
	_vibration.chosen.connect(func(index: int) -> void: GameSettings.vibration = index == 1)
	_gears.chosen.connect(func(index: int) -> void: GameSettings.manual_gears = index == 1)
	_gas.chosen.connect(func(index: int) -> void: GameSettings.auto_gas = index == 0)
	# A phone is always fullscreen, and has no gears or gamepad.
	_gas.visible = Phone.is_on
	for row: Control in [_fullscreen, _vibration, _gears]:
		row.visible = not Phone.is_on
	_back_button.pressed.connect(close)
	_sample_timer.timeout.connect(_sample.stop)


func open() -> void:
	_volume.set_value_no_signal(GameSettings.volume)
	_music.set_value_no_signal(GameSettings.music)
	_show_volume()
	_fullscreen.show_choice(int(GameSettings.fullscreen))
	_graphics.show_choice(GameSettings.graphics)
	_driving_line.show_choice(GameSettings.driving_line)
	_vibration.show_choice(int(GameSettings.vibration))
	_gears.show_choice(int(GameSettings.manual_gears))
	_gas.show_choice(0 if GameSettings.auto_gas else 1)
	show()
	_volume.grab_focus()


func close() -> void:
	_sample.stop()
	GameSettings.save()
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()


func _show_volume() -> void:
	_volume_label.text = "%d%%" % GameSettings.volume
	_music_label.text = "%d%%" % GameSettings.music


func _on_volume_changed(value: float) -> void:
	GameSettings.volume = roundi(value)
	GameSettings.apply_volume()
	_show_volume()
	if not _sample.playing:
		_sample.play()
	_sample_timer.start(SAMPLE_TIME)


## The music itself lets the player hear the change.
func _on_music_changed(value: float) -> void:
	GameSettings.music = roundi(value)
	GameSettings.apply_volume()
	_show_volume()


func _on_fullscreen_chosen(index: int) -> void:
	GameSettings.fullscreen = index == 1
	GameSettings.apply_fullscreen()
	GameSettings.save()
