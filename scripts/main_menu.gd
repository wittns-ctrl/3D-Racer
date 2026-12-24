extends Node3D
## The first screen of the game. Choose the race, then start.

## How far the camera swings to each side.
@export_range(0.0, 90.0, 1.0, "suffix:°") var camera_swing: float = 22.0
## Seconds for the camera to swing there and back.
@export_range(5.0, 120.0, 1.0, "suffix:s") var swing_time: float = 40.0

## How full a bar is for the weakest car.
const WEAKEST_BAR: float = 0.3
const CAR_SCENE: PackedScene = preload("res://scenes/car.tscn")

var _time: float = 0.0
var _start_angle: float

@onready var _car_place: Transform3D = $Car.transform
@onready var _car: Car = $Car
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _home: Control = $Ui/Home
@onready var _race_button: Button = $Ui/Home/Rows/Race
@onready var _settings_button: Button = $Ui/Home/Rows/Settings
@onready var _controls_button: Button = $Ui/Home/Rows/Controls
@onready var _quit_button: Button = $Ui/Home/Rows/Quit

@onready var _car_page: Control = $Ui/CarPage
@onready var _car_choice: ChoiceButton = $Ui/CarPage/Rows/Car
@onready var _speed_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Speed
@onready var _power_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Power
@onready var _grip_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Grip
@onready var _brake_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Brakes

@onready var _track_page: Control = $Ui/TrackPage
@onready var _track_choice: ChoiceButton = $Ui/TrackPage/Rows/Track
@onready var _map: TrackPreview = $Ui/TrackPage/Rows/Map
@onready var _facts: Label = $Ui/TrackPage/Rows/Facts

@onready var _race_page: Control = $Ui/RacePage
@onready var _summary: Label = $Ui/RacePage/Rows/Summary
@onready var _laps: ChoiceButton = $Ui/RacePage/Rows/Laps
@onready var _difficulty: ChoiceButton = $Ui/RacePage/Rows/Difficulty
@onready var _start_button: Button = $Ui/RacePage/Rows/Start

## The screens on the way to a race, in order, and the button chosen first on each.
@onready var _pages: Array[Control] = [_home, _car_page, _track_page, _race_page]
@onready var _first_buttons: Array[Button] = [
	_race_button, _car_choice, _track_choice, _start_button]
var _page: int = 0


func _ready() -> void:
	_start_angle = _camera_pivot.rotation.y

	_car_choice.choices = PackedStringArray(CarList.NAMES)
	_car_choice.show_choice(GameSettings.car)
	_car_choice.chosen.connect(_on_car_chosen)
	_show_car()
	_track_choice.choices = PackedStringArray(TrackList.NAMES)
	_track_choice.show_choice(GameSettings.track)
	_track_choice.chosen.connect(_on_track_chosen)
	_show_track()
	_laps.show_choice(GameSettings.LAP_CHOICES.find(GameSettings.laps))
	_difficulty.show_choice(GameSettings.difficulty)
	_laps.chosen.connect(_on_laps_chosen)
	_difficulty.chosen.connect(_on_difficulty_chosen)

	_race_button.pressed.connect(_show_page.bind(1))
	_settings_button.pressed.connect(_open.bind($SettingsScreen, _settings_button))
	_controls_button.pressed.connect(_open.bind($ControlsScreen, _controls_button))
	_quit_button.pressed.connect(_quit)
	for number in range(1, _pages.size()):
		(_pages[number].get_node("Rows/Back") as Button).pressed.connect(_show_page.bind(number - 1))
	(_car_page.get_node("Rows/Next") as Button).pressed.connect(_show_page.bind(2))
	(_track_page.get_node("Rows/Next") as Button).pressed.connect(_show_page.bind(3))
	_start_button.pressed.connect(_start_race)
	_race_button.grab_focus()


## Esc, or B on a gamepad, goes back one screen.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _page > 0 and not _start_button.disabled:
		_show_page(_page - 1)
		get_viewport().set_input_as_handled()


func _show_page(number: int) -> void:
	_page = number
	for i in _pages.size():
		_pages[i].visible = i == number
	_summary.text = "%s\n%s" % [CarList.NAMES[GameSettings.car], TrackList.NAMES[GameSettings.track]]
	_first_buttons[number].grab_focus()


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
	_show_bars(_car.spec)


## The bars compare the cars with each other, so the weakest isn't empty.
func _show_bars(spec: CarSpec) -> void:
	var tween := create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fill_bar(tween, _speed_bar, spec.top_speed, CarList.SPEED_RANGE)
	_fill_bar(tween, _power_bar, spec.engine_power, CarList.POWER_RANGE)
	_fill_bar(tween, _grip_bar, (spec.front_grip + spec.rear_grip) / 2.0, CarList.GRIP_RANGE)
	_fill_bar(tween, _brake_bar, spec.brake_strength, CarList.BRAKE_RANGE)


func _fill_bar(tween: Tween, bar: ProgressBar, value: float, limits: Vector2) -> void:
	var amount := lerpf(WEAKEST_BAR, 1.0, clampf(inverse_lerp(limits.x, limits.y, value), 0.0, 1.0))
	tween.tween_property(bar, "value", amount, 0.25)


func _show_track() -> void:
	var route := TrackList.get_route(GameSettings.track)
	var length := route.get_baked_length()
	_map.show_route(route)
	var best := LapTimer.read_best(GameSettings.track, length)
	_facts.text = "%.1f km      Best lap  %s" % [
			length / 1000.0, TextFormat.time(best) if best > 0.0 else "none yet"]


func _on_car_chosen(index: int) -> void:
	GameSettings.car = index
	GameSettings.save()
	_show_car()


func _on_track_chosen(index: int) -> void:
	GameSettings.track = index
	GameSettings.save()
	_show_track()


func _on_laps_chosen(index: int) -> void:
	GameSettings.laps = GameSettings.LAP_CHOICES[index]
	GameSettings.save()


func _on_difficulty_chosen(index: int) -> void:
	GameSettings.difficulty = index as GameSettings.Difficulty
	GameSettings.save()


func _start_race() -> void:
	_start_button.text = "Loading..."
	_start_button.disabled = true
	GameSettings.pick_rivals()
	# Let the new text appear before the game is busy loading.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GameSettings.RACE_SCENE)


func _quit() -> void:
	get_tree().quit()
