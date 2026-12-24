extends CanvasLayer
## Shows the finishing order after the player crosses the line for the last time.
## Cars that are still racing get their time when they finish.

@export var race: Race

## Seconds between crossing the line and the results.
const DELAY: float = 1.5
## Space is both the handbrake and "press this button". The buttons wait this
## long, so braking at the finish doesn't restart the race by accident.
const BUTTON_DELAY: float = 1.0

## Counts up after the finish. Negative = the player is still racing.
var _time_since_finish: float = -1.0

@onready var _title: Label = $Centre/Panel/Rows/Title
@onready var _table: GridContainer = $Centre/Panel/Rows/Table
@onready var _again_button: Button = $Centre/Panel/Rows/Again
@onready var _menu_button: Button = $Centre/Panel/Rows/Menu
@onready var _quit_button: Button = $Centre/Panel/Rows/Quit


func _ready() -> void:
	add_to_group("restartable")
	race.player_finished.connect(_on_player_finished)
	_again_button.pressed.connect(_race_again)
	_menu_button.pressed.connect(_go_to_menu)
	_quit_button.pressed.connect(_quit)
	restart()


func restart() -> void:
	_time_since_finish = -1.0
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
	_title.text = "You win!" if place == 1 else "You finished %s" % TextFormat.place(place)


func _fill_table() -> void:
	var cells := _table.get_children()
	var columns := _table.columns
	for i in race.standings.size():
		var racer := race.standings[i]
		while cells.size() < (i + 1) * columns:
			var label := Label.new()
			label.add_theme_font_size_override("font_size", 24)
			_table.add_child(label)
			cells.append(label)
		var texts := [TextFormat.place(i + 1), racer.car.driver_name,
				TextFormat.time(racer.finish_time) if racer.finish_time > 0.0 else "Still racing"]
		for c in columns:
			var cell := cells[i * columns + c] as Label
			cell.text = texts[c]
			var is_player := racer.car == race.player
			cell.modulate = Color(1.0, 0.82, 0.3) if is_player else Color.WHITE


func _race_again() -> void:
	get_tree().call_group("restartable", "restart")


func _go_to_menu() -> void:
	get_tree().change_scene_to_file(GameSettings.MENU_SCENE)


func _quit() -> void:
	get_tree().quit()
