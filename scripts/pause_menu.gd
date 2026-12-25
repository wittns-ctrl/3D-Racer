extends CanvasLayer
## The pause menu. Esc on the keyboard or Start on a gamepad opens and closes it.
## Its Process Mode is Always, so it keeps working while the game is paused.
## Buttons that end a race ask "are you sure?" first.

## Leave this empty on maps without a race. Then it never asks.
@export var race: Race

@onready var _rows: Control = $Shade/Centre/Panel/Rows
@onready var _confirm: Control = $Shade/Centre/Panel/Confirm
@onready var _question: Label = $Shade/Centre/Panel/Confirm/Question
@onready var _no_button: Button = $Shade/Centre/Panel/Confirm/No
@onready var _yes_button: Button = $Shade/Centre/Panel/Confirm/Yes
@onready var _resume_button: Button = $Shade/Centre/Panel/Rows/Resume
@onready var _restart_button: Button = $Shade/Centre/Panel/Rows/Restart
@onready var _settings_button: Button = $Shade/Centre/Panel/Rows/Settings
@onready var _controls_button: Button = $Shade/Centre/Panel/Rows/Controls
@onready var _menu_button: Button = $Shade/Centre/Panel/Rows/Menu
@onready var _quit_button: Button = $Shade/Centre/Panel/Rows/Quit

## The button that was chosen before pausing, on the results screen for example.
var _chosen_before: Control
## The button that asked "are you sure?", and what it does after a yes.
var _asked_by: Button
var _after_yes: Callable


func _ready() -> void:
	hide()
	_resume_button.pressed.connect(_set_paused.bind(false))
	_restart_button.pressed.connect(_ask.bind(_restart_button, "Restart the race?", _restart))
	_settings_button.pressed.connect(_open.bind($SettingsScreen, _settings_button))
	_controls_button.visible = not Phone.is_on
	_controls_button.pressed.connect(_open.bind($ControlsScreen, _controls_button))
	_menu_button.pressed.connect(_ask.bind(_menu_button, "Leave the race?", _go_to_menu))
	_quit_button.pressed.connect(_ask.bind(_quit_button, "Quit the game?", _quit))
	_no_button.pressed.connect(_go_back)
	_yes_button.pressed.connect(func() -> void: _after_yes.call())


## Shows another screen instead of this menu, until it is closed. The screens are
## children of this node, so they get Esc first.
func _open(screen: CanvasLayer, button: Button) -> void:
	$Shade.hide()
	screen.open()
	await screen.closed
	$Shade.show()
	button.grab_focus()


func _input(event: InputEvent) -> void:
	if _confirm.visible and visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_go_back()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


## The back button of a phone, and going to another app.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Phone.press_once(&"pause")
	elif what == NOTIFICATION_APPLICATION_PAUSED and not get_tree().paused:
		_set_paused(true)


func _set_paused(paused: bool) -> void:
	if paused:
		_chosen_before = get_viewport().gui_get_focus_owner()
	get_tree().paused = paused
	visible = paused
	_rows.show()
	_confirm.hide()
	if paused:
		# Lets the arrow keys and the gamepad choose a button straight away.
		_resume_button.grab_focus()
	elif _chosen_before != null:
		_chosen_before.grab_focus()


## Asks before throwing away a race. Otherwise does it straight away.
func _ask(button: Button, question: String, action: Callable) -> void:
	if race == null or not race.has_started() or race.player.has_finished:
		action.call()
		return
	_asked_by = button
	_after_yes = action
	_question.text = question
	_rows.hide()
	_confirm.show()
	# Start on No, so pressing Enter twice by accident is harmless.
	_no_button.grab_focus()


func _go_back() -> void:
	_confirm.hide()
	_rows.show()
	_asked_by.grab_focus()


func _restart() -> void:
	_set_paused(false)
	get_tree().call_group("restartable", "restart")


func _go_to_menu() -> void:
	_set_paused(false)
	get_tree().change_scene_to_file(GameSettings.MENU_SCENE)


func _quit() -> void:
	get_tree().quit()
