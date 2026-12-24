extends Node
## Gives every button in the game a sound. Runs all the time (see Autoload in the
## project settings), so new menus get the sounds without any extra work.

const MOVE: String = "res://assets/audio/menu_move.wav"
const CHOOSE: String = "res://assets/audio/menu_choose.wav"
const VOLUME: float = -14.0
## In milliseconds. The menus also move the outline by themselves, for example
## when they open. That is silent unless the player pressed something just now.
const JUST_NOW: int = 100

var _last_input: int = -JUST_NOW
var _last_choice: int = -JUST_NOW
var _move: AudioStreamPlayer
var _choose: AudioStreamPlayer


func _enter_tree() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_move = _make_player(MOVE)
	_choose = _make_player(CHOOSE)
	get_tree().node_added.connect(_on_node_added)
	# The window sees every press, even those a menu keeps to itself.
	get_window().window_input.connect(_on_input)


func _on_input(event: InputEvent) -> void:
	if event.is_pressed() or event is InputEventJoypadMotion:
		_last_input = Time.get_ticks_msec()


func _make_player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path)
	player.volume_db = VOLUME
	add_child(player)
	return player


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(_on_pressed)
		node.focus_entered.connect(_on_moved)
	if node is ChoiceButton:
		node.chosen.connect(_on_moved.unbind(1))


func _on_pressed() -> void:
	_last_choice = Time.get_ticks_msec()
	_choose.play()


func _on_moved() -> void:
	var now := Time.get_ticks_msec()
	# Choosing a button often moves the outline too. One sound is enough.
	if now - _last_input < JUST_NOW and now - _last_choice >= JUST_NOW:
		_move.play()
