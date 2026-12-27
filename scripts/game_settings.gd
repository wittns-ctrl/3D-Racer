class_name GameSettings
## What the player chose in the main menu. It is saved between games.
## Use it from anywhere, for example GameSettings.laps.

enum Difficulty { EASY, NORMAL, HARD }
## The ways to steer on a phone. See touch_controls.gd.
enum PhoneSteering { ARROWS, TILT, WHEEL, TAP }

const SAVE_PATH: String = "user://settings.cfg"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const RACE_SCENE: String = "res://scenes/main.tscn"
## The laps the menu offers.
const LAP_CHOICES: Array[int] = [1, 3, 5, 10]
## Rivals in a championship race. A single race can have from 0 to MOST_OPPONENTS.
const CHAMPIONSHIP_OPPONENTS: int = 3
const MOST_OPPONENTS: int = 7

## Rivals drive cars of about the same pace as the player's: their cars are picked from the most similar
## ones. This is how many more of those there are to choose from than there are rivals.
const SPARE_RIVALS: int = 4
## Every rival's car has its own speed and acceleration, but it can't be better or worse than the
## player's by more than this. So a race can be won in a slow car, and is not too easy in a fast one.
const MOST_SPEED_DIFFERENCE: float = 0.03
const MOST_SPRINT_DIFFERENCE: float = 0.1

## How the rivals drive at each difficulty. Their cars stay the same: only the drivers get better.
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

## Everything on the settings page: where it is saved, and its lowest and highest value.
const SETTINGS: Dictionary[StringName, Array] = {
	&"auto_accelerate": ["controls", 0, 1], &"manual_gears": ["controls", 0, 1],
	&"driving_line": ["display", 0, 2], &"abs_brakes": ["driving", 0, 1],
	&"traction_control": ["driving", 0, 1], &"stability_control": ["driving", 0, 1],
	&"damage": ["driving", 0, 1],
	&"phone_steering": ["controls", 0, 3], &"steering_speed": ["controls", 50, 150], &"dead_zone": ["controls", 0, 40],
	&"vibration": ["controls", 0, 1],
	&"graphics": ["display", 0, 2], &"fullscreen": ["display", 0, 1],
	&"frame_limit": ["display", 0, 3], &"vsync": ["display", 0, 1],
	&"brightness": ["display", 50, 150], &"field_of_view": ["display", -15, 25],
	&"speed_effect": ["display", 0, 1], &"miles": ["display", 0, 1],
	&"show_map": ["display", 0, 1], &"show_places": ["display", 0, 1],
	&"show_fps": ["display", 0, 1], &"clear_colors": ["display", 0, 1],
	&"volume": ["sound", 0, 100], &"music": ["sound", 0, 100],
	&"engine_volume": ["sound", 0, 100], &"effects_volume": ["sound", 0, 100],
	&"rivals_volume": ["sound", 0, 100],
}
## Frames per second for each choice of frame_limit. 0 = no limit.
const FRAME_LIMITS: Array[int] = [0, 30, 60, 120]

## The car accelerates by itself, except while braking.
static var auto_accelerate: bool = Phone.is_on
## The player changes gear, instead of the car.
static var manual_gears: bool = false
## The dashes on the road that show where to brake.
static var driving_line: DrivingLine.Mode = DrivingLine.Mode.FULL
## The driving help of the player's car. Rivals always have it.
static var abs_brakes: bool = true
static var traction_control: bool = true
static var stability_control: bool = true
## Crashes leave dents and scratches. They are only for looks.
static var damage: bool = true
static var phone_steering: PhoneSteering = PhoneSteering.ARROWS
## How quickly the wheels follow the keys or the stick, in percent.
static var steering_speed: int = 100
## The part of the stick's way that does nothing, in percent.
static var dead_zone: int = 15
## Lets the gamepad shake.
static var vibration: bool = true
static var fullscreen: bool = false
## A place in FRAME_LIMITS.
static var frame_limit: int = 0
## Waits for the screen before showing a picture, so that no picture is torn.
static var vsync: bool = true
static var brightness: int = 100
## Makes the view wider or narrower, in degrees.
static var field_of_view: int = 0
## The view gets wider at high speed.
static var speed_effect: bool = true
## Speeds in mph instead of km/h.
static var miles: bool = false
static var show_map: bool = true
## The signs 1st, 2nd and so on above the other cars.
static var show_places: bool = true
static var show_fps: bool = false
## Braking line in colours that everyone can tell apart.
static var clear_colors: bool = false
## Loudness of the whole game, and of its parts, from 0 to 100.
static var volume: int = 100
static var music: int = 70
static var engine_volume: int = 100
static var effects_volume: int = 100
static var rivals_volume: int = 100
## A place in TrackList.
static var track: int = 0
## A place in CarList.
static var car: int = 0
## A view from follow_camera.gd.
static var camera_view: int = 0

## Cars for the rivals, in a random order.
static var _rivals: Array[int] = []


## The settings before anything was changed.
static var _defaults: Dictionary[StringName, Variant] = {}


## Runs once, when the game first uses this script.
static func _static_init() -> void:
	for setting in SETTINGS:
		_defaults[setting] = read(setting)
	_load()
	apply()
	if fullscreen:
		apply_fullscreen()


## The value of one of the SETTINGS, by its name.
static func read(setting: StringName) -> Variant:
	var script: Object = GameSettings
	return script.get(setting)


## Changes one of the SETTINGS. On and off can also be 1 and 0.
static func change(setting: StringName, value: int) -> void:
	var script: Object = GameSettings
	var is_switch: bool = _defaults[setting] is bool
	script.set(setting, value == 1 if is_switch else clampi(value, SETTINGS[setting][1], SETTINGS[setting][2]))


static func reset_to_defaults() -> void:
	for setting in _defaults:
		change(setting, int(_defaults[setting]))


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
	savings = clampi(int(file.get_value("display", "savings", savings)), 0, SmoothHelper.MOST_SAVINGS)
	camera_view = clampi(int(file.get_value("display", "camera_view", camera_view)), 0, 4)
	if Phone.is_on:
		# The name of this setting in older versions, where only phones had it.
		auto_accelerate = bool(file.get_value("controls", "auto_gas", auto_accelerate))
	for setting in SETTINGS:
		change(setting, int(file.get_value(SETTINGS[setting][0], setting, read(setting))))
	track = clampi(int(file.get_value("race", "track", track)), 0, TrackList.get_count() - 1)
	car = clampi(int(file.get_value("race", "car", car)), 0, CarList.get_count() - 1)


## Makes the sound, the screen and the stick follow the settings. Everything else reads them
## when it needs them.
static func apply() -> void:
	var loudness: Dictionary[StringName, int] = {&"Master": volume, &"Music": music,
			&"Engine": engine_volume, &"Effects": effects_volume, &"Rivals": rivals_volume}
	for bus_name in loudness:
		var bus := AudioServer.get_bus_index(bus_name)
		AudioServer.set_bus_volume_linear(bus, loudness[bus_name] / 100.0)
		AudioServer.set_bus_mute(bus, loudness[bus_name] == 0)
	for action: StringName in [&"steer_left", &"steer_right"]:
		InputMap.action_set_deadzone(action, dead_zone / 100.0)
	Engine.max_fps = FRAME_LIMITS[frame_limit]
	var mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != mode:
		DisplayServer.window_set_vsync_mode(mode)


static func apply_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen
			else DisplayServer.WINDOW_MODE_WINDOWED)


## The championship is always by day.
static func is_night() -> bool:
	return night and not Championship.is_racing


## How many rivals the next race has.
static func get_opponent_count() -> int:
	return CHAMPIONSHIP_OPPONENTS if Championship.is_racing else opponents


## Picks a different car for every rival, from those most like the player's. The menu does this for each race.
static func pick_rivals() -> void:
	_rivals.clear()
	for index in CarList.get_count():
		if index != car:
			_rivals.append(index)
	_rivals.sort_custom(func(a: int, b: int) -> bool:
		return absi(CarList.paces[a] - CarList.paces[car]) < absi(CarList.paces[b] - CarList.paces[car]))
	var likely := _rivals.slice(0, get_opponent_count() + SPARE_RIVALS)
	likely.shuffle()
	for i in likely.size():
		_rivals[i] = likely[i]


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
	file.set_value("display", "savings", savings)
	file.set_value("display", "camera_view", camera_view)
	for setting in SETTINGS:
		file.set_value(SETTINGS[setting][0], setting, read(setting))
	file.set_value("race", "track", track)
	file.set_value("race", "car", car)
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the settings: %s" % error_string(error))
