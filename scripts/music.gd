class_name Music
extends Node
## Plays the music. It is an autoload (MusicPlayer), so it keeps playing when the
## screen changes. Use it from anywhere, for example Music.play(Music.MENU).
## Its loudness is the Music slider in the settings, on the Music audio bus.

const MENU: String = "res://assets/audio/music_menu.ogg"
const RACE: String = "res://assets/audio/music_race.ogg"
## A short piece. The results music follows it.
const WIN: String = "res://assets/audio/music_win.ogg"
const RESULTS: String = "res://assets/audio/music_results.ogg"

## Loudness of each piece in dB. The race music leaves room for the engine.
const VOLUMES: Dictionary[String, float] = {
	MENU: -3.0,
	RACE: -5.0,
	WIN: -2.0,
	RESULTS: -4.0,
}
## Seconds for the old piece to fade away.
const FADE_TIME: float = 0.6

static var _instance: Music

var _playing: String = ""
var _player: AudioStreamPlayer


func _enter_tree() -> void:
	_instance = self
	# The music goes on while the game is paused.
	process_mode = PROCESS_MODE_ALWAYS


## Changes to another piece. If it is playing already, it just goes on.
static func play(piece: String) -> void:
	if _instance != null and _instance._playing != piece:
		_instance._change_to(piece)


func _change_to(piece: String) -> void:
	_playing = piece
	if _player != null:
		if _player.finished.is_connected(_on_win_finished):
			_player.finished.disconnect(_on_win_finished)
		var fade := create_tween()
		fade.tween_property(_player, "volume_linear", 0.0, FADE_TIME)
		fade.tween_callback(_player.queue_free)
	_player = AudioStreamPlayer.new()
	_player.stream = load(piece)
	_player.volume_db = VOLUMES[piece]
	_player.bus = &"Music"
	add_child(_player)
	_player.play()
	if piece == WIN:
		_player.finished.connect(_on_win_finished)


func _on_win_finished() -> void:
	_change_to(RESULTS)
