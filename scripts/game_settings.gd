class_name GameSettings
## What the player chose in the main menu. It is saved between games.
## Use it from anywhere, for example GameSettings.laps.

enum Difficulty { EASY, NORMAL, HARD }

const SAVE_PATH: String = "user://settings.cfg"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const RACE_SCENE: String = "res://scenes/main.tscn"
## The laps the menu offers.
const LAP_CHOICES: Array[int] = [1, 3, 5, 10]
## Rivals in a championship race. A single race can have from 0 to MOST_OPPONENTS.
const CHAMPIONSHIP_OPPONENTS: int = 3
const MOST_OPPONENTS: int = 7

## How the rivals drive at each difficulty. Their cars are always as fast as the player's:
## only the drivers get better.
## Added to every rival's pace.
const RIVAL_PACE: Dictionary[Difficulty, float] = {
	Difficulty.EASY: -0.14, Difficulty.NORMAL: -0.04, Difficulty.HARD: 0.025,
}
## How far the slower rivals are behind the best one. 0 = all equally good.
const RIVAL_SPREAD: Dictionary[Difficulty, float] = {
	Difficulty.EASY: 1.0, Difficulty.NORMAL: 1.0, Difficulty.HARD: 0.35,
}
## How much they trust the extra grip in corners (see CarDynamics.corner_help). Above 1.6,
## they run wide.
const RIVAL_CORNERS: Dictionary[Difficulty, float] = {
	Difficulty.EASY: 1.0, Difficulty.NORMAL: 1.2, Difficulty.HARD: 1.5,
}
## How late they brake.
const RIVAL_BRAKING: Dictionary[Difficulty, float] = {
	Difficulty.EASY: 0.8, Difficulty.NORMAL: 1.0, Difficulty.HARD: 1.3,
}
## How long they wait after GO, compared with their own reaction time.
const RIVAL_REACTION: Dictionary[Difficulty, float] = {
	Difficulty.EASY: 2.5, Difficulty.NORMAL: 1.0, Difficulty.HARD: 0.4,
}

static var laps: int = 3
static var difficulty: Difficulty = Difficulty.NORMAL
## Rivals in single races.
static var opponents: int = 3
## Ordinary cars on the road in single races.
static var traffic: bool = true
## Single races at night.
static var night: bool = false
## 0 = Low, 1 = Medium, 2 = High. See graphics_quality.gd.
static var graphics: int = 0
## How much the game leaves out by itself to stay smooth, from 0 to 4. See smooth_helper.gd.
## A phone starts with less, and gets more when it is fast enough.
static var savings: int = 2 if Phone.is_on else 0
## Loudness of the whole game, from 0 to 100.
static var volume: int = 100
## Loudness of the music, from 0 to 100.
static var music: int = 70
static var fullscreen: bool = false
## The player changes gear, instead of the car.
static var manual_gears: bool = false
## On a phone, the car accelerates by itself.
static var auto_gas: bool = true
## The dashes on the road that show where to brake.
static var driving_line: DrivingLine.Mode = DrivingLine.Mode.FULL
## Lets the gamepad shake.
static var vibration: bool = true
## A place in TrackList.
static var track: int = 0
## A place in CarList.
static var car: int = 0
## A view from follow_camera.gd.
static var camera_view: int = 0

## Cars for the rivals, in a random order.
static var _rivals: Array[int] = []


## Runs once, when the game first uses this script.
static func _static_init() -> void:
	_load()
	apply_volume()
	if fullscreen:
		apply_fullscreen()


static func _load() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	# Ignore values that make no sense, in case the file was edited by hand.
	var saved_laps := int(file.get_value("race", "laps", laps))
	if saved_laps in LAP_CHOICES:
		laps = saved_laps
	difficulty = clampi(int(file.get_value("race", "difficulty", difficulty)), 0, 2) as Difficulty
	traffic = bool(file.get_value("race", "traffic", traffic))
	night = bool(file.get_value("race", "night", night))
	opponents = clampi(int(file.get_value("race", "opponents", opponents)), 0, MOST_OPPONENTS)
	driving_line = clampi(int(file.get_value("display", "driving_line", driving_line)), 0, 2) as DrivingLine.Mode
	graphics = clampi(int(file.get_value("display", "graphics", graphics)), 0, 2)
	savings = clampi(int(file.get_value("display", "savings", savings)), 0, SmoothHelper.MOST_SAVINGS)
	camera_view = clampi(int(file.get_value("display", "camera_view", camera_view)), 0, 4)
	volume = clampi(int(file.get_value("sound", "volume", volume)), 0, 100)
	music = clampi(int(file.get_value("sound", "music", music)), 0, 100)
	manual_gears = bool(file.get_value("controls", "manual_gears", manual_gears))
	auto_gas = bool(file.get_value("controls", "auto_gas", auto_gas))
	vibration = bool(file.get_value("controls", "vibration", vibration))
	fullscreen = bool(file.get_value("display", "fullscreen", fullscreen))
	track = clampi(int(file.get_value("race", "track", track)), 0, TrackList.get_count() - 1)
	car = clampi(int(file.get_value("race", "car", car)), 0, CarList.get_count() - 1)


static func apply_volume() -> void:
	AudioServer.set_bus_volume_linear(0, volume / 100.0)
	AudioServer.set_bus_mute(0, volume == 0)
	var bus := AudioServer.get_bus_index(&"Music")
	AudioServer.set_bus_volume_linear(bus, music / 100.0)
	AudioServer.set_bus_mute(bus, music == 0)


static func apply_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen
			else DisplayServer.WINDOW_MODE_WINDOWED)


## The championship is always by day.
static func is_night() -> bool:
	return night and not Championship.is_racing


## How many rivals the next race has.
static func get_opponent_count() -> int:
	return CHAMPIONSHIP_OPPONENTS if Championship.is_racing else opponents


## Picks a different car for every rival. The menu does this for each race.
static func pick_rivals() -> void:
	_rivals.clear()
	for index in CarList.get_count():
		if index != car:
			_rivals.append(index)
	_rivals.shuffle()


## The cars for a championship.
static func get_rivals() -> Array[int]:
	return _rivals.slice(0, CHAMPIONSHIP_OPPONENTS)


static func set_rivals(rivals: Array[int]) -> void:
	_rivals = rivals.duplicate()


static func get_rival_car(number: int) -> int:
	if number >= _rivals.size() or car in _rivals:
		pick_rivals()
	return _rivals[number]


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("race", "laps", laps)
	file.set_value("race", "difficulty", difficulty)
	file.set_value("race", "traffic", traffic)
	file.set_value("race", "night", night)
	file.set_value("race", "opponents", opponents)
	file.set_value("display", "driving_line", driving_line)
	file.set_value("display", "graphics", graphics)
	file.set_value("display", "savings", savings)
	file.set_value("display", "camera_view", camera_view)
	file.set_value("display", "fullscreen", fullscreen)
	file.set_value("controls", "vibration", vibration)
	file.set_value("controls", "manual_gears", manual_gears)
	file.set_value("controls", "auto_gas", auto_gas)
	file.set_value("sound", "volume", volume)
	file.set_value("sound", "music", music)
	file.set_value("race", "track", track)
	file.set_value("race", "car", car)
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the settings: %s" % error_string(error))
