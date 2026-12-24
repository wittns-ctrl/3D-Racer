extends Node3D
## The first screen of the game. Choose the race, then start.

## How far the camera swings to each side.
@export_range(0.0, 90.0, 1.0, "suffix:°") var camera_swing: float = 22.0
## Seconds for the camera to swing there and back.
@export_range(5.0, 120.0, 1.0, "suffix:s") var swing_time: float = 40.0

const CAR_SCENE: PackedScene = preload("res://scenes/car.tscn")

var _time: float = 0.0
var _start_angle: float

@onready var _car_place: Transform3D = $Car.transform
@onready var _car: Car = $Car
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _race_button: Button = $Ui/Panel/Rows/Race
@onready var _car_choice: ChoiceButton = $Ui/Panel/Rows/Car
@onready var _track_choice: ChoiceButton = $Ui/Panel/Rows/Track
@onready var _laps: ChoiceButton = $Ui/Panel/Rows/Laps
@onready var _difficulty: ChoiceButton = $Ui/Panel/Rows/Difficulty
@onready var _settings_button: Button = $Ui/Panel/Rows/Settings
@onready var _controls_button: Button = $Ui/Panel/Rows/Controls
@onready var _quit_button: Button = $Ui/Panel/Rows/Quit


func _ready() -> void:
	_car_choice.choices = PackedStringArray(CarList.NAMES)
	_car_choice.show_choice(GameSettings.car)
	_car_choice.chosen.connect(_on_car_chosen)
	_show_car()
	_start_angle = _camera_pivot.rotation.y

	_track_choice.choices = PackedStringArray(TrackList.NAMES)
	_track_choice.show_choice(GameSettings.track)
	_track_choice.chosen.connect(_on_track_chosen)
	_laps.show_choice(GameSettings.LAP_CHOICES.find(GameSettings.laps))
	_difficulty.show_choice(GameSettings.difficulty)
	_laps.chosen.connect(_on_laps_chosen)
	_difficulty.chosen.connect(_on_difficulty_chosen)
	_settings_button.pressed.connect(_open.bind($SettingsScreen, _settings_button))
	_controls_button.pressed.connect(_open.bind($ControlsScreen, _controls_button))

	_race_button.pressed.connect(_start_race)
	_quit_button.pressed.connect(_quit)
	_race_button.grab_focus()


func _physics_process(delta: float) -> void:
	_time += delta
	var swing := sin(_time * TAU / swing_time) * deg_to_rad(camera_swing)
	_camera_pivot.rotation.y = _start_angle + swing


## Shows another screen instead of the menu, until it is closed.
func _open(screen: CanvasLayer, button: Button) -> void:
	$Ui.hide()
	screen.open()
	await screen.closed
	$Ui.show()
	button.grab_focus()


## Parks the chosen car at the start line.
func _show_car() -> void:
	_car.free()
	_car = CAR_SCENE.instantiate()
	_car.spec = CarList.get_car(GameSettings.car)
	_car.transform = _car_place
	add_child(_car)
	# The car is only here to be looked at: no driving and no engine sound.
	_car.set_physics_process(false)
	_car.get_node("EngineSound").queue_free()


func _on_car_chosen(index: int) -> void:
	GameSettings.car = index
	GameSettings.save()
	_show_car()


func _on_track_chosen(index: int) -> void:
	GameSettings.track = index
	GameSettings.save()


func _on_laps_chosen(index: int) -> void:
	GameSettings.laps = GameSettings.LAP_CHOICES[index]
	GameSettings.save()


func _on_difficulty_chosen(index: int) -> void:
	GameSettings.difficulty = index as GameSettings.Difficulty
	GameSettings.save()


func _start_race() -> void:
	_race_button.text = "Loading..."
	_race_button.disabled = true
	GameSettings.pick_rivals()
	# Let the new text appear before the game is busy loading.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GameSettings.RACE_SCENE)


func _quit() -> void:
	get_tree().quit()
