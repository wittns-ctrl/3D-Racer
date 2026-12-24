class_name GameSettings
## What the player chose in the main menu. It is saved between games.
## Use it from anywhere, for example GameSettings.laps.

enum Difficulty { EASY, NORMAL, HARD }

const SAVE_PATH: String = "user://settings.cfg"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const RACE_SCENE: String = "res://scenes/main.tscn"
## The laps the menu offers.
const LAP_CHOICES: Array[int] = [1, 3, 5, 10]
## Added to every opponent's pace. 0.01 is about 0.3 seconds a lap.
const PACE_CHANGE: Dictionary[Difficulty, float] = {
	Difficulty.EASY: -0.1,
	Difficulty.NORMAL: 0.0,
	Difficulty.HARD: 0.04,
}

static var laps: int = 3
static var difficulty: Difficulty = Difficulty.NORMAL
## 0 = Low, 1 = Medium, 2 = High. See graphics_quality.gd.
static var graphics: int = 0


## Runs once, when the game first uses this script.
static func _static_init() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	# Ignore values that make no sense, in case the file was edited by hand.
	var saved_laps := int(file.get_value("race", "laps", laps))
	if saved_laps in LAP_CHOICES:
		laps = saved_laps
	difficulty = clampi(int(file.get_value("race", "difficulty", difficulty)), 0, 2) as Difficulty
	graphics = clampi(int(file.get_value("display", "graphics", graphics)), 0, 2)


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("race", "laps", laps)
	file.set_value("race", "difficulty", difficulty)
	file.set_value("display", "graphics", graphics)
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the settings: %s" % error_string(error))
