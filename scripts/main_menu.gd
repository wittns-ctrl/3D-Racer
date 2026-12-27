extends Node3D
## The first screen of the game. Choose the race, then start.

## How far the camera swings to each side.
@export_range(0.0, 90.0, 1.0, "suffix:°") var camera_swing: float = 22.0
## Seconds for the camera to swing there and back.
@export_range(5.0, 120.0, 1.0, "suffix:s") var swing_time: float = 40.0

## How full a bar is for the weakest car.
const WEAKEST_BAR: float = 0.3
## The buttons of the page "Customize", in the order of CarStyle.Part.
const STYLE_BUTTONS: Array[String] = [
	"Paint", "Finish", "Stripes", "StripeColor", "Rims", "Calipers", "Windows", "Tyres", "TyreLine"]
## The camera goes to the wheel for these.
const WHEEL_PARTS: Array[CarStyle.Part] = [
	CarStyle.Part.RIMS, CarStyle.Part.CALIPERS, CarStyle.Part.TYRES, CarStyle.Part.TYRE_LINE]
## Where the camera is then, from the middle of the wheel.
const WHEEL_VIEW := Vector3(2.6, 0.45, 1.1)
const WHEEL_LIGHT: float = 2.2
## The render layer of that light. On the body it would make hard white spots.
const WHEEL_LAYER: int = 8
## Seconds for the camera to get there.
const ZOOM_TIME: float = 0.7
const CAR_SCENE: PackedScene = preload("res://scenes/car.tscn")

enum Page { HOME, CAR, TRACK, RACE, CHAMPIONSHIP, STYLE }

var _time: float = 0.0
var _start_angle: float

@onready var _car_place: Transform3D = $Car.transform
@onready var _car: Car = $Car
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _home: Control = $Ui/Home
@onready var _race_button: Button = $Ui/Home/Rows/Race
@onready var _stars: Label = $Ui/Home/Rows/Stars
@onready var _championship_button: Button = $Ui/Home/Rows/Championship
@onready var _settings_button: Button = $Ui/Home/Rows/Settings
@onready var _controls_button: Button = $Ui/Home/Rows/Controls
@onready var _credits_button: Button = $Ui/Home/Rows/Credits
@onready var _quit_button: Button = $Ui/Home/Rows/Quit

@onready var _car_page: Control = $Ui/CarPage
@onready var _car_choice: ChoiceButton = $Ui/CarPage/Rows/Car
@onready var _car_step: Label = $Ui/CarPage/Rows/Step
@onready var _lock: Label = $Ui/CarPage/Rows/Lock
@onready var _car_next: Button = $Ui/CarPage/Rows/Next
@onready var _speed_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Speed
@onready var _power_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Power
@onready var _grip_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Grip
@onready var _brake_bar: ProgressBar = $Ui/CarPage/Rows/Bars/Brakes

@onready var _track_page: Control = $Ui/TrackPage
@onready var _track_choice: ChoiceButton = $Ui/TrackPage/Rows/Track
@onready var _map: TrackPreview = $Ui/TrackPage/Rows/Map
@onready var _facts: Label = $Ui/TrackPage/Rows/Facts

@onready var _medal: Label = $Ui/TrackPage/Rows/Medal
@onready var _goals: Label = $Ui/TrackPage/Rows/Goals

@onready var _race_page: Control = $Ui/RacePage
@onready var _summary: Label = $Ui/RacePage/Rows/Summary
@onready var _laps: ChoiceButton = $Ui/RacePage/Rows/Laps
@onready var _difficulty: ChoiceButton = $Ui/RacePage/Rows/Difficulty
@onready var _opponents: ChoiceButton = $Ui/RacePage/Rows/Opponents
@onready var _traffic: ChoiceButton = $Ui/RacePage/Rows/Traffic
@onready var _time_of_day: ChoiceButton = $Ui/RacePage/Rows/TimeOfDay
@onready var _start_button: Button = $Ui/RacePage/Rows/Start

@onready var _cup_page: Control = $Ui/ChampionshipPage
@onready var _cup_step: Label = $Ui/ChampionshipPage/Rows/Step
@onready var _cup_summary: Label = $Ui/ChampionshipPage/Rows/Summary
@onready var _cup_table: GridContainer = $Ui/ChampionshipPage/Rows/Table
@onready var _cup_laps: ChoiceButton = $Ui/ChampionshipPage/Rows/Laps
@onready var _cup_difficulty: ChoiceButton = $Ui/ChampionshipPage/Rows/Difficulty
@onready var _cup_start: Button = $Ui/ChampionshipPage/Rows/Start
@onready var _cup_new: Button = $Ui/ChampionshipPage/Rows/New

@onready var _style_page: Control = $Ui/StylePage
@onready var _style_button: Button = $Ui/CarPage/Rows/Style
@onready var _tyre_fact: Label = $Ui/StylePage/Rows/Fact
@onready var _camera: Camera3D = $CameraPivot/Camera
@onready var _wheel_light: OmniLight3D = $CameraPivot/Camera/WheelLight
@onready var _camera_place: Transform3D = _camera.transform

## The menu's screens, and the button chosen first on each.
@onready var _pages: Array[Control] = [
	_home, _car_page, _track_page, _race_page, _cup_page, _style_page]
@onready var _first_buttons: Array[Button] = [
	_race_button, _car_choice, _track_choice, _start_button, _cup_start,
	$Ui/StylePage/Rows/Paint]
var _page: Page = Page.HOME
## True on the way to a championship, and false on the way to a single race.
var _wants_championship: bool = false
## The car on screen. It may be locked, so it isn't always the chosen one.
var _shown_car: int = 0
var _is_loading: bool = false
var _style := CarStyle.new()
var _style_choices: Array[ChoiceButton] = []
## 0 = the camera shows the whole car, 1 = a wheel.
var _zoom: float = 0.0
var _wants_zoom: bool = false


## Nothing moves fast here, so there is time to draw the thin gaps in the car's body with
## extra smooth edges. The race can't afford it.
func _enter_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X


func _exit_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED


func _ready() -> void:
	Music.play(Music.MENU)
	_start_angle = _camera_pivot.rotation.y

	_car_choice.choices = PackedStringArray(CarList.names)
	Championship.is_racing = false
	if Championship.is_complete():
		# The game was closed before the final table.
		Championship.end()
	if not Progress.is_unlocked(GameSettings.car):
		GameSettings.car = 0
	_shown_car = GameSettings.car
	_car_choice.show_choice(_shown_car)
	_car_choice.chosen.connect(_on_car_chosen)
	_set_up_style_page()
	_show_car(_shown_car)
	_track_choice.choices = PackedStringArray(TrackList.names)
	_track_choice.show_choice(GameSettings.track)
	_track_choice.chosen.connect(_on_track_chosen)
	_show_track()
	for choice: ChoiceButton in [_laps, _cup_laps]:
		choice.chosen.connect(_on_laps_chosen)
	for choice: ChoiceButton in [_difficulty, _cup_difficulty]:
		choice.chosen.connect(_on_difficulty_chosen)
	_traffic.chosen.connect(_on_traffic_chosen)
	_time_of_day.chosen.connect(_on_time_chosen)
	var counts := PackedStringArray(["None"])
	for count in range(1, GameSettings.MOST_OPPONENTS + 1):
		counts.append(str(count))
	_opponents.choices = counts
	_opponents.chosen.connect(_on_opponents_chosen)
	_stars.text = "%d of %d stars" % [Progress.get_stars(), Progress.get_most_stars()]

	_race_button.pressed.connect(_choose_single_race)
	_championship_button.pressed.connect(_choose_championship)
	_settings_button.pressed.connect(_open.bind($SettingsScreen, _settings_button))
	_controls_button.pressed.connect(_open.bind($ControlsScreen, _controls_button))
	_controls_button.visible = not Phone.is_on
	_credits_button.pressed.connect(_open.bind($CreditsScreen, _credits_button))
	_quit_button.pressed.connect(_quit)
	for number in range(1, _pages.size()):
		(_pages[number].get_node("Rows/Back") as Button).pressed.connect(_go_back)
	_car_next.pressed.connect(_leave_car_page)
	(_track_page.get_node("Rows/Next") as Button).pressed.connect(_show_page.bind(Page.RACE))
	_start_button.pressed.connect(_start_race)
	_cup_start.pressed.connect(_start_championship)
	_cup_new.pressed.connect(_restart_championship)
	_show_time()
	_race_button.grab_focus()


## Esc, or B on a gamepad, goes back one screen.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _page != Page.HOME and not _is_loading:
		_go_back()
		get_viewport().set_input_as_handled()


## The back button of a phone.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _page == Page.HOME and $Ui.visible:
			_quit()
		else:
			Phone.press_once(&"ui_cancel")


func _choose_single_race() -> void:
	_wants_championship = false
	_show_page(Page.CAR)


func _choose_championship() -> void:
	_wants_championship = true
	if Championship.is_in_progress():
		# The car stays the same for the whole championship.
		_show_car(Championship.get_car())
		_show_page(Page.CHAMPIONSHIP)
	else:
		_show_page(Page.CAR)


func _leave_car_page() -> void:
	_show_page(Page.CHAMPIONSHIP if _wants_championship else Page.TRACK)


func _go_back() -> void:
	match _page:
		Page.CAR:
			_show_page(Page.HOME)
		Page.TRACK:
			_show_page(Page.CAR)
		Page.RACE:
			_show_page(Page.TRACK)
		Page.STYLE:
			_show_page(Page.CAR)
		Page.CHAMPIONSHIP:
			_show_page(Page.HOME if Championship.is_in_progress() else Page.CAR)


func _show_page(page: Page) -> void:
	var came_from := _page
	_page = page
	for i in _pages.size():
		_pages[i].visible = i == page
	if page == Page.HOME and _shown_car != GameSettings.car:
		# A locked car, or the championship's car, was on screen.
		_show_car(GameSettings.car)
	_car_step.text = "Step 1 of 2" if _wants_championship else "Step 1 of 3"
	_summary.text = "%s\n%s" % [CarList.names[GameSettings.car], TrackList.names[GameSettings.track]]
	for choice: ChoiceButton in [_laps, _cup_laps]:
		choice.show_choice(GameSettings.LAP_CHOICES.find(GameSettings.laps))
	for choice: ChoiceButton in [_difficulty, _cup_difficulty]:
		choice.show_choice(GameSettings.difficulty)
	_traffic.show_choice(int(GameSettings.traffic))
	_opponents.show_choice(GameSettings.opponents)
	_time_of_day.show_choice(int(GameSettings.night))
	_show_time()
	_wants_zoom = false
	if page == Page.CHAMPIONSHIP:
		_show_championship()
	if page == Page.HOME and came_from != Page.HOME and _wants_championship:
		_championship_button.grab_focus()
	elif came_from == Page.STYLE:
		_style_button.grab_focus()
	else:
		_first_buttons[page].grab_focus()


## Either the choices for a new championship, or how the current one is going.
func _show_championship() -> void:
	var goes_on := Championship.is_in_progress()
	var number := Championship.results.size()
	_cup_step.visible = not goes_on
	_cup_laps.visible = not goes_on
	_cup_difficulty.visible = not goes_on
	_cup_table.visible = goes_on
	_cup_new.visible = goes_on
	_cup_new.text = "Start again"
	_cup_start.text = "Continue" if goes_on else "Start"
	if not goes_on:
		_cup_summary.text = "One race on all %d tracks.\nPoints: %s" % [
				TrackList.get_count(), ", ".join(PackedStringArray(Championship.POINTS.map(str)))]
		return
	_cup_summary.text = "Race %d of %d: %s" % [
			number + 1, TrackList.get_count(), TrackList.names[number]]
	for old in _cup_table.get_children():
		old.free()
	var table := Championship.get_table()
	for i in table.size():
		for text: String in [TextFormat.place(i + 1), Championship.get_driver_name(table[i]),
				"%d points" % Championship.get_points(table[i])]:
			var label := Label.new()
			label.text = text
			label.add_theme_font_size_override("font_size", 20)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if table[i] == Championship.PLAYER:
				label.modulate = Progress.MEDAL_COLORS[Progress.Medal.GOLD]
			_cup_table.add_child(label)


func _start_championship() -> void:
	if not Championship.is_in_progress():
		Championship.begin()
	Championship.prepare_next_race()
	_open_race(_cup_start)


## Asks once more, because the points so far will be lost.
func _restart_championship() -> void:
	if _cup_new.text == "Start again":
		_cup_new.text = "Lose all points?"
		return
	Championship.end()
	_show_page(Page.CAR)


func _physics_process(delta: float) -> void:
	_time += delta
	var swing := sin(_time * TAU / swing_time) * deg_to_rad(camera_swing)
	_camera_pivot.rotation.y = _start_angle + swing
	_zoom = move_toward(_zoom, 1.0 if _wants_zoom else 0.0, delta / ZOOM_TIME)
	_move_camera()


## Between the usual place, which swings, and a place close to the front wheel.
func _move_camera() -> void:
	var usual := _camera_pivot.global_transform * _camera_place
	var wheel := _car.global_transform * _car.wheels[0].position
	var close := Transform3D(Basis.IDENTITY, wheel + WHEEL_VIEW).looking_at(wheel)
	# Beside the panel instead of behind it.
	close.origin -= close.basis.x * 0.55
	var share := smoothstep(0.0, 1.0, _zoom)
	_camera.global_transform = usual.interpolate_with(close, share)
	_camera.h_offset = lerpf(-1.5, 0.0, share)
	# The low sun hardly reaches the wheels.
	_wheel_light.light_energy = share * WHEEL_LIGHT
	_wheel_light.visible = share > 0.0


func _set_up_style_page() -> void:
	_style_button.pressed.connect(_show_page.bind(Page.STYLE))
	($Ui/StylePage/Rows/Reset as Button).pressed.connect(_reset_style)
	for part in STYLE_BUTTONS.size():
		var button := _style_page.get_node("Rows/" + STYLE_BUTTONS[part]) as ChoiceButton
		button.choices = PackedStringArray(CarStyle.get_names(part as CarStyle.Part))
		button.colors = CarStyle.get_colors(part as CarStyle.Part)
		button.chosen.connect(_on_style_chosen.bind(part))
		button.focus_entered.connect(_on_style_focused.bind(part))
		_style_choices.append(button)
	_show_style()


func _show_style() -> void:
	for part in _style_choices.size():
		_style_choices[part].show_choice(_style.choices[part])
	# There is nothing to colour without stripes.
	_style_choices[CarStyle.Part.STRIPE_COLOR].disabled = _style.choices[CarStyle.Part.STRIPES] == 0
	_tyre_fact.text = CarStyle.TYRE_FACTS[_style.choices[CarStyle.Part.TYRES]]


func _on_style_chosen(choice: int, part: int) -> void:
	_style.choices[part] = choice
	_change_style()


func _on_style_focused(part: int) -> void:
	_wants_zoom = part in WHEEL_PARTS


func _reset_style() -> void:
	_style = CarStyle.new()
	_change_style()


func _change_style() -> void:
	_style.save_for(_shown_car)
	_show_style()
	_place_car()


## Shows another screen instead of the menu, until it is closed.
func _open(screen: CanvasLayer, button: Button) -> void:
	$Ui.hide()
	screen.open()
	await screen.closed
	$Ui.show()
	button.grab_focus()


## Parks a car at the start line.
func _show_car(index: int) -> void:
	_shown_car = index
	_car_choice.show_choice(index)
	_style = CarStyle.load_for(index)
	_show_style()
	_place_car()
	var is_unlocked := Progress.is_unlocked(index)
	_style_button.disabled = not is_unlocked
	_car_next.disabled = not is_unlocked
	# The line stays when it is empty, so the buttons don't move under the mouse.
	_lock.text = "" if is_unlocked else "Locked: you have %d of %d stars" % [
			Progress.get_stars(), CarList.stars_needed[index]]


## Puts the shown car on the road, in its style.
func _place_car() -> void:
	_car.free()
	_car = CAR_SCENE.instantiate()
	_car.spec = CarList.get_car(_shown_car)
	_car.is_on_show = true
	_car.style = _style
	_car.transform = _car_place
	add_child(_car)
	(_car.get_node("Visuals") as CarModel).add_wheel_layer(WHEEL_LAYER)
	# The car is only here to be looked at: no driving and no engine sound.
	_car.set_physics_process(false)
	# Without its physics nothing holds the car up, so it would sink into the road.
	_car.freeze = true
	_car.get_node("EngineSound").queue_free()
	_show_bars()


## The bars compare the cars with each other, so the weakest isn't empty.
func _show_bars() -> void:
	var tween := create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fill_bar(tween, _speed_bar, _car.top_speed, CarList.SPEED_RANGE)
	_fill_bar(tween, _power_bar, _car.spec.sprint_time, CarList.SPRINT_RANGE)
	_fill_bar(tween, _grip_bar, (_car.front_grip + _car.rear_grip) / 2.0, CarList.GRIP_RANGE)
	_fill_bar(tween, _brake_bar, _car.brake_strength, CarList.BRAKE_RANGE)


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
	var medal := Progress.get_medal_for(GameSettings.track, best)
	_medal.text = "Your medal: %s" % Progress.MEDAL_NAMES[medal] if medal > 0 else "No medal yet"
	_medal.add_theme_color_override("font_color", Progress.MEDAL_COLORS[medal])
	var goals := PackedStringArray()
	for each: Progress.Medal in [Progress.Medal.BRONZE, Progress.Medal.SILVER, Progress.Medal.GOLD]:
		goals.append("%s %s" % [Progress.MEDAL_NAMES[each],
				TextFormat.short_time(Progress.get_medal_time(GameSettings.track, each))])
	_goals.text = "   ".join(goals)


func _on_car_chosen(index: int) -> void:
	_show_car(index)
	if Progress.is_unlocked(index):
		GameSettings.car = index
		GameSettings.save()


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


func _on_traffic_chosen(index: int) -> void:
	GameSettings.traffic = index == 1
	GameSettings.save()


func _on_time_chosen(index: int) -> void:
	GameSettings.night = index == 1
	GameSettings.save()
	_show_time()


## The race page shows the time you chose. On the other pages it is day, to see the car well.
func _show_time() -> void:
	($Daylight/DayAndNight as DayAndNight).set_night(_page == Page.RACE and GameSettings.night)


func _on_opponents_chosen(index: int) -> void:
	GameSettings.opponents = index
	GameSettings.save()


func _start_race() -> void:
	Championship.is_racing = false
	GameSettings.pick_rivals()
	_open_race(_start_button)


func _open_race(button: Button) -> void:
	_is_loading = true
	button.text = "Loading..."
	button.disabled = true
	# Let the new text appear before the game is busy loading.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GameSettings.RACE_SCENE)


func _quit() -> void:
	get_tree().quit()
