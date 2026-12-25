class_name Championship
## One race on every track against the same three rivals. Points decide who wins.
## It is saved after each race, so it can be continued another day.

const SAVE_PATH: String = "user://championship.cfg"
## Points for 1st, 2nd, 3rd and 4th.
const POINTS: Array[int] = [10, 7, 5, 3]
## Stands for the player in the results. Rivals are their place in CarList.
const PLAYER: int = -1

## True while a championship race is on, and false for a single race.
static var is_racing: bool = false
## The finishing order of every race so far.
static var results: Array[Array] = []

## True when there is a championship to continue.
static var _exists: bool = false
static var _race: int = 0
static var _car: int = 0
static var _laps: int = 3
static var _difficulty: int = GameSettings.Difficulty.NORMAL
static var _rivals: Array[int] = []


static func _static_init() -> void:
	_load()


## Starts from the beginning, with the car, laps and difficulty from the menu.
static func begin() -> void:
	GameSettings.pick_rivals()
	_car = GameSettings.car
	_laps = GameSettings.laps
	_difficulty = GameSettings.difficulty
	_rivals = GameSettings.get_rivals()
	results.clear()
	_exists = true
	_save()


## Gets the next race ready. The race scene can be opened after this.
static func prepare_next_race() -> void:
	is_racing = true
	_race = results.size()
	GameSettings.track = _race
	GameSettings.car = _car
	GameSettings.laps = _laps
	GameSettings.difficulty = _difficulty as GameSettings.Difficulty
	GameSettings.set_rivals(_rivals)


static func is_in_progress() -> bool:
	return _exists and not is_complete()


static func is_complete() -> bool:
	return results.size() >= TrackList.PATHS.size()


static func get_car() -> int:
	return _car


## Writes down the finishing order of this race. It can be called again while the
## last cars are finishing, and replaces what was written before.
static func record(standings: Array[Race.Racer], player: Car) -> void:
	var order: Array[int] = []
	for racer in standings:
		var rival := racer.car as OpponentCar
		order.append(PLAYER if racer.car == player else GameSettings.get_rival_car(rival.rival_number))
	if results.size() > _race:
		if results[_race] == order:
			return
		results[_race] = order
	else:
		results.append(order)
	_save()
	if is_complete() and get_table()[0] == PLAYER:
		Progress.become_champion()


static func get_points(driver: int) -> int:
	var points := 0
	for order in results:
		points += POINTS[order.find(driver)]
	return points


## Every driver, with the leader first. If points are equal, the better place in
## the last race counts.
static func get_table() -> Array[int]:
	var table: Array[int] = []
	if results.is_empty():
		table.append(PLAYER)
		table.append_array(_rivals)
		return table
	table.assign(results.back())
	var last := table.duplicate()
	table.sort_custom(func(a: int, b: int) -> bool:
		var difference := get_points(a) - get_points(b)
		return difference > 0 if difference != 0 else last.find(a) < last.find(b))
	return table


static func get_driver_name(driver: int) -> String:
	return "You" if driver == PLAYER else CarList.NAMES[driver]


## Forgets a finished or abandoned championship.
static func end() -> void:
	is_racing = false
	_exists = false
	results.clear()
	_save()


static func _save() -> void:
	var file := ConfigFile.new()
	if _exists:
		file.set_value("championship", "car", _car)
		file.set_value("championship", "laps", _laps)
		file.set_value("championship", "difficulty", _difficulty)
		file.set_value("championship", "rivals", _rivals)
		file.set_value("championship", "results", results)
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the championship: %s" % error_string(error))


static func _load() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK or not file.has_section("championship"):
		return
	_car = int(file.get_value("championship", "car", 0))
	_laps = int(file.get_value("championship", "laps", 3))
	_difficulty = clampi(int(file.get_value("championship", "difficulty", 1)), 0, 2)
	_rivals.assign(file.get_value("championship", "rivals", []))
	results.assign(file.get_value("championship", "results", []))
	_exists = _is_sensible()
	if not _exists:
		results.clear()


## False if the file was damaged or edited by hand.
static func _is_sensible() -> bool:
	var drivers := _rivals.duplicate()
	drivers.append(PLAYER)
	drivers.sort()
	for i in GameSettings.CHAMPIONSHIP_OPPONENTS:
		if _rivals.size() != GameSettings.CHAMPIONSHIP_OPPONENTS or _rivals[i] < 0 or _rivals[i] >= CarList.PATHS.size() \
				or _rivals.count(_rivals[i]) != 1:
			return false
	for order in results:
		var sorted := order.duplicate()
		sorted.sort()
		if sorted != Array(drivers):
			return false
	return _car >= 0 and _car < CarList.PATHS.size() and _laps in GameSettings.LAP_CHOICES
