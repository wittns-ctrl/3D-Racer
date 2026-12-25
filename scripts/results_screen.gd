extends CanvasLayer
## Shows the finishing order after the player crosses the line for the last time.
## Cars that are still racing get their time when they finish. In a championship it
## also shows the points, then the table, and leads on to the next race.

@export var race: Race

## Seconds between crossing the line and the results.
const DELAY: float = 1.5
## Space is both the handbrake and "press this button". The buttons wait this
## long, so braking at the finish doesn't restart the race by accident.
const BUTTON_DELAY: float = 1.0
## With more cars than this, the rows are smaller, so the buttons stay on the screen.
const BIG_ROWS: int = 5
const PLAYER_COLOR := Color(1.0, 0.82, 0.3)

## Counts up after the finish. Negative = the player is still racing.
var _time_since_finish: float = -1.0
## True while the championship table is on screen instead of the race results.
var _shows_table: bool = false
## Stars before this race, to show what it earned.
var _stars_before: int = 0

@onready var _title: Label = $Centre/Panel/Rows/Title
@onready var _table: GridContainer = $Centre/Panel/Rows/Table
@onready var _news: Label = $Centre/Panel/Rows/News
@onready var _again_button: Button = $Centre/Panel/Rows/Again
@onready var _menu_button: Button = $Centre/Panel/Rows/Menu
@onready var _quit_button: Button = $Centre/Panel/Rows/Quit


func _ready() -> void:
	add_to_group("restartable")
	race.player_finished.connect(_on_player_finished)
	_again_button.pressed.connect(_go_on)
	_menu_button.pressed.connect(_go_to_menu)
	_quit_button.pressed.connect(_quit)
	restart()


func restart() -> void:
	Music.play(Music.RACE)
	_time_since_finish = -1.0
	_shows_table = false
	_stars_before = Progress.get_stars()
	_again_button.disabled = true
	_menu_button.disabled = true
	_quit_button.disabled = true
	hide()


func _process(delta: float) -> void:
	if _time_since_finish < 0.0:
		return
	_time_since_finish += delta
	if _time_since_finish < DELAY:
		return
	if _shows_table:
		return
	_fill_table()
	show()
	if _again_button.disabled and _time_since_finish > DELAY + BUTTON_DELAY:
		_again_button.disabled = false
		_menu_button.disabled = false
		_quit_button.disabled = false
		_again_button.grab_focus()


func _on_player_finished() -> void:
	_time_since_finish = 0.0
	var place := race.get_player_place()
	# Without rivals there is nobody to beat.
	var is_alone := race.standings.size() == 1
	var has_won := place == 1 and not is_alone
	Music.play(Music.WIN if has_won else Music.RESULTS)
	_title.text = "You win!" if has_won else "You finished %s" % TextFormat.place(place)
	if is_alone:
		_title.text = "Finished"
	if has_won:
		Progress.add_win(GameSettings.track)
	if Championship.is_racing:
		Championship.record(race.standings, race.player)
	_again_button.text = "Championship table" if Championship.is_racing else "Race again"


func _fill_table() -> void:
	if Championship.is_racing:
		# Someone may still be overtaken on the way to the finish.
		Championship.record(race.standings, race.player)
	var rows: Array[Array] = []
	for i in race.standings.size():
		var racer := race.standings[i]
		var row := [TextFormat.place(i + 1), racer.car.driver_name,
				TextFormat.time(racer.finish_time) if racer.finish_time > 0.0 else "Still racing"]
		if Championship.is_racing:
			row.append("+%d" % Championship.POINTS[i])
		rows.append(row)
	_show_rows(rows, race.get_player_place() - 1)
	_show_news()


func _show_rows(rows: Array[Array], player_row: int) -> void:
	var cell_count := rows.size() * rows[0].size()
	_table.columns = rows[0].size()
	while _table.get_child_count() < cell_count:
		_table.add_child(Label.new())
	for i in _table.get_child_count():
		var cell := _table.get_child(i) as Label
		cell.visible = i < cell_count
		if cell.visible:
			cell.add_theme_font_size_override("font_size", 24 if rows.size() <= BIG_ROWS else 19)
			var row := floori(float(i) / _table.columns)
			cell.text = rows[row][i % _table.columns]
			cell.modulate = PLAYER_COLOR if row == player_row else Color.WHITE


## Tells the player about new stars and cars.
func _show_news() -> void:
	var stars := Progress.get_stars()
	var earned := stars - _stars_before
	_news.visible = earned > 0
	if earned <= 0:
		return
	_news.text = "+%d %s   (%d of %d)" % [
			earned, "star" if earned == 1 else "stars", stars, Progress.get_most_stars()]
	var cars := Progress.get_new_cars(_stars_before, stars)
	if not cars.is_empty():
		_news.text += "\nNew car: %s" % ", ".join(cars)


## The main button: race again, or the next step of the championship.
func _go_on() -> void:
	if not Championship.is_racing:
		get_tree().call_group("restartable", "restart")
	elif not _shows_table:
		_show_championship_table()
	elif Championship.is_complete():
		_go_to_menu()
	else:
		_again_button.text = "Loading..."
		_again_button.disabled = true
		Championship.prepare_next_race()
		await get_tree().process_frame
		await get_tree().process_frame
		get_tree().change_scene_to_file(GameSettings.RACE_SCENE)


func _show_championship_table() -> void:
	_shows_table = true
	var table := Championship.get_table()
	var rows: Array[Array] = []
	for i in table.size():
		rows.append([TextFormat.place(i + 1), Championship.get_driver_name(table[i]),
				"%d points" % Championship.get_points(table[i])])
	var place := table.find(Championship.PLAYER)
	_show_rows(rows, place)
	var next := Championship.results.size()
	if not Championship.is_complete():
		_title.text = "After race %d of %d" % [next, TrackList.PATHS.size()]
		_again_button.text = "Next: %s" % TrackList.NAMES[next]
		return
	_title.text = "You are the champion!" if place == 0 else "You came %s" % TextFormat.place(place + 1)
	_again_button.text = "Finish"
	if place == 0:
		Music.play(Music.WIN)
	_show_news()


func _go_to_menu() -> void:
	if Championship.is_complete():
		Championship.end()
	get_tree().change_scene_to_file(GameSettings.MENU_SCENE)


func _quit() -> void:
	get_tree().quit()
