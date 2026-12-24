extends CanvasLayer
## The pause menu. Esc on the keyboard or Start on a gamepad opens and closes it.
## Its Process Mode is Always, so it keeps working while the game is paused.

@onready var _resume_button: Button = $Shade/Centre/Panel/Rows/Resume
@onready var _restart_button: Button = $Shade/Centre/Panel/Rows/Restart
@onready var _menu_button: Button = $Shade/Centre/Panel/Rows/Menu
@onready var _quit_button: Button = $Shade/Centre/Panel/Rows/Quit

## The button that was chosen before pausing, on the results screen for example.
var _chosen_before: Control


func _ready() -> void:
	hide()
	_resume_button.pressed.connect(_set_paused.bind(false))
	_restart_button.pressed.connect(_restart)
	_menu_button.pressed.connect(_go_to_menu)
	_quit_button.pressed.connect(_quit)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	if paused:
		_chosen_before = get_viewport().gui_get_focus_owner()
	get_tree().paused = paused
	visible = paused
	if paused:
		# Lets the arrow keys and the gamepad choose a button straight away.
		_resume_button.grab_focus()
	elif _chosen_before != null:
		_chosen_before.grab_focus()


func _restart() -> void:
	_set_paused(false)
	get_tree().call_group("restartable", "restart")


func _go_to_menu() -> void:
	_set_paused(false)
	get_tree().change_scene_to_file(GameSettings.MENU_SCENE)


func _quit() -> void:
	get_tree().quit()
