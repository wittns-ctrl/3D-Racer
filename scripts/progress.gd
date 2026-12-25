class_name Progress
## What the player has achieved. Medals, wins and the championship give stars, and
## stars unlock cars. Medals are worked out from the saved best laps.

enum Medal { NONE, BRONZE, SILVER, GOLD }

const SAVE_PATH: String = "user://progress.cfg"
const MEDAL_NAMES: Array[String] = ["No medal", "Bronze", "Silver", "Gold"]
const MEDAL_COLORS: Array[Color] = [
	Color(0.7, 0.75, 0.82), Color(0.87, 0.58, 0.35), Color(0.8, 0.85, 0.9), Color(1.0, 0.82, 0.3)]
## A medal gives 1, 2 or 3 stars. The first win on each track gives 1.
const CHAMPION_STARS: int = 3

## The tracks (places in TrackList) where the player has won a race.
static var wins: Array[int] = []
static var is_champion: bool = false


static func _static_init() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	for track: Variant in file.get_value("progress", "wins", []):
		if track is int and track >= 0 and track < TrackList.PATHS.size() and not track in wins:
			wins.append(track)
	is_champion = bool(file.get_value("progress", "champion", false))


static func add_win(track: int) -> void:
	if not track in wins:
		wins.append(track)
		_save()


static func become_champion() -> void:
	is_champion = true
	_save()


static func get_stars() -> int:
	var stars := wins.size() + (CHAMPION_STARS if is_champion else 0)
	for track in TrackList.PATHS.size():
		stars += get_medal(track)
	return stars


static func get_most_stars() -> int:
	return TrackList.PATHS.size() * (Medal.GOLD + 1) + CHAMPION_STARS


static func get_medal(track: int) -> Medal:
	var length := TrackList.get_route(track).get_baked_length()
	return get_medal_for(track, LapTimer.read_best(track, length))


## The medal a lap time is worth. 0.0 means there is no lap yet.
static func get_medal_for(track: int, lap_time: float) -> Medal:
	if lap_time <= 0.0:
		return Medal.NONE
	for medal: Medal in [Medal.GOLD, Medal.SILVER, Medal.BRONZE]:
		if lap_time <= get_medal_time(track, medal):
			return medal
	return Medal.NONE


static func get_medal_time(track: int, medal: Medal) -> float:
	return TrackList.MEDAL_TIMES[track][medal - 1]


static func is_unlocked(car: int) -> bool:
	return get_stars() >= CarList.STARS_NEEDED[car]


## The names of the cars that this many stars unlock and fewer did not.
static func get_new_cars(stars_before: int, stars_now: int) -> PackedStringArray:
	var cars := PackedStringArray()
	for i in CarList.NAMES.size():
		if CarList.STARS_NEEDED[i] > stars_before and CarList.STARS_NEEDED[i] <= stars_now:
			cars.append(CarList.NAMES[i])
	return cars


static func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("progress", "wins", wins)
	file.set_value("progress", "champion", is_champion)
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the progress: %s" % error_string(error))
