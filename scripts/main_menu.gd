extends Node3D
## The first screen of the game. Choose the race and the graphics, then start.

## How far the camera swings to each side.
@export_range(0.0, 90.0, 1.0, "suffix:°") var camera_swing: float = 22.0
## Seconds for the camera to swing there and back.
@export_range(5.0, 120.0, 1.0, "suffix:s") var swing_time: float = 40.0

var _time: float = 0.0
var _start_angle: float

@onready var _car: Car = $Car
@onready var _daylight: Node3D = $Daylight
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _race_button: Button = $Ui/Panel/Rows/Race
@onready var _laps: ChoiceButton = $Ui/Panel/Rows/Laps
@onready var _difficulty: ChoiceButton = $Ui/Panel/Rows/Difficulty
@onready var _graphics: ChoiceButton = $Ui/Panel/Rows/Graphics
@onready var _quit_button: Button = $Ui/Panel/Rows/Quit


func _ready() -> void:
	# The car is only here to be looked at: no driving and no engine sound.
	_car.set_physics_process(false)
	_car.get_node("EngineSound").queue_free()
	_start_angle = _camera_pivot.rotation.y

	_laps.show_choice(GameSettings.LAP_CHOICES.find(GameSettings.laps))
	_difficulty.show_choice(GameSettings.difficulty)
	_graphics.show_choice(GameSettings.graphics)
	_laps.chosen.connect(_on_laps_chosen)
	_difficulty.chosen.connect(_on_difficulty_chosen)
	_graphics.chosen.connect(_daylight.choose_quality)
	# F1, F2 and F3 work here too.
	_daylight.quality_chosen.connect(_graphics.show_choice)

	_race_button.pressed.connect(_start_race)
	_quit_button.pressed.connect(_quit)
	_race_button.grab_focus()


func _physics_process(delta: float) -> void:
	_time += delta
	var swing := sin(_time * TAU / swing_time) * deg_to_rad(camera_swing)
	_camera_pivot.rotation.y = _start_angle + swing


func _on_laps_chosen(index: int) -> void:
	GameSettings.laps = GameSettings.LAP_CHOICES[index]
	GameSettings.save()


func _on_difficulty_chosen(index: int) -> void:
	GameSettings.difficulty = index as GameSettings.Difficulty
	GameSettings.save()


func _start_race() -> void:
	_race_button.text = "Loading..."
	_race_button.disabled = true
	# Let the new text appear before the game is busy loading.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GameSettings.RACE_SCENE)


func _quit() -> void:
	get_tree().quit()
