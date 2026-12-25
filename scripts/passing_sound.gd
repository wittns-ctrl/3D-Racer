class_name PassingSound
extends Node
## The whoosh when you pass another car, or another car passes you. It starts a
## moment early, so it is loudest when the cars are side by side.

signal passed(other: Node3D)

@export var car: Car
@export var sound: AudioStream
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -5.0
## A smaller difference in speed than this makes no whoosh.
@export_range(1.0, 100.0, 1.0, "suffix:km/h") var least_difference: float = 14.0
## The whoosh is loudest at this difference in speed.
@export_range(10.0, 300.0, 5.0, "suffix:km/h") var full_difference: float = 90.0
## Cars further to the side than this make no whoosh.
@export_range(2.0, 20.0, 0.5, "suffix:m") var widest: float = 8.0

## The loudest moment of the recording, in seconds from its start.
const PEAK: float = 0.6
## The same car is quiet for this long afterwards.
const PAUSE: float = 3.0
const PLAYERS: int = 3

var _players: Array[AudioStreamPlayer3D] = []
## The car each player follows, so the sound moves from front to back.
var _sources: Array[Node3D] = []
## Time left until each car may whoosh again.
var _waits: Dictionary[Node3D, float] = {}


func _ready() -> void:
	for i in PLAYERS:
		var player := AudioStreamPlayer3D.new()
		player.stream = sound
		player.bus = &"Effects"
		# The recording already gets louder and quieter by itself.
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		player.attenuation_filter_cutoff_hz = 20500.0
		add_child(player)
		_players.append(player)
		_sources.append(null)


func _physics_process(delta: float) -> void:
	for other: Node3D in _waits.keys():
		_waits[other] -= delta
		if _waits[other] <= 0.0:
			_waits.erase(other)
	for i in PLAYERS:
		if _players[i].playing and is_instance_valid(_sources[i]):
			_players[i].global_position = _sources[i].global_position
	for other: RigidBody3D in get_tree().get_nodes_in_group("cars") + get_tree().get_nodes_in_group("traffic"):
		if other != car and not _waits.has(other):
			_listen_to(other)


func _listen_to(other: RigidBody3D) -> void:
	var place := car.global_basis.inverse() * (other.global_position - car.global_position)
	if absf(place.x) > widest or absf(place.y) > 3.0 or absf(place.z) > 60.0:
		return
	# Positive when we catch up with it, negative when it catches up with us.
	var closing := (car.linear_velocity - Traffic.get_velocity(other)).dot(car.global_basis.z)
	if absf(closing) * 3.6 < least_difference or place.z * closing < 0.0:
		return
	if place.z / closing > PEAK:
		return
	_waits[other] = PAUSE
	_play(other, absf(closing) * 3.6)
	passed.emit(other)


func _play(other: Node3D, difference: float) -> void:
	var strength := clampf(inverse_lerp(least_difference, full_difference, difference), 0.0, 1.0)
	for i in PLAYERS:
		if _players[i].playing:
			continue
		_sources[i] = other
		_players[i].global_position = other.global_position
		_players[i].volume_db = volume + lerpf(-10.0, 0.0, strength)
		_players[i].pitch_scale = lerpf(0.9, 1.15, strength) * randf_range(0.97, 1.03)
		_players[i].play()
		return
