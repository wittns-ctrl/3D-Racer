extends Node
## Plays the engine. Three recordings at low, middle and high revs are blended
## and sped up or slowed down to match the engine. The gears are only for the
## sound. They don't change how the car drives.

@export var car: Car
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -9.0
## How much quieter the engine is when you let go of the accelerator.
@export_range(0.0, 20.0, 0.5, "suffix:dB") var coasting_drop: float = 7.0

@export_group("Revs")
@export_range(500.0, 2000.0, 50.0, "suffix:rpm") var idle_rpm: float = 1000.0
@export_range(4000.0, 12000.0, 100.0, "suffix:rpm") var top_rpm: float = 8800.0
## The top speed of each gear in km/h, used only for the sound.
@export var gear_speeds: Array[float] = [38.0, 62.0, 88.0, 114.0, 145.0]
## Time the engine goes quiet while changing gear.
@export_range(0.0, 0.5, 0.01, "suffix:s") var shift_time: float = 0.12

## The revs each recording was made at. They match tools/make_engine_sounds.gd.
const LOOP_RPM: Array[float] = [1500.0, 4000.0, 7500.0]

var rpm: float = 0.0
var gear: int = 0

var _load: float = 0.0
var _shift_left: float = 0.0

@onready var _players: Array[AudioStreamPlayer] = [$Low, $Mid, $High]


func _ready() -> void:
	rpm = idle_rpm
	for player in _players:
		player.volume_db = -80.0
		player.play()


func _exit_tree() -> void:
	for player in _players:
		player.stop()


func _physics_process(delta: float) -> void:
	var speed := absf(car.get_forward_speed()) * 3.6
	_choose_gear(speed)
	_shift_left = maxf(_shift_left - delta, 0.0)

	# Revs follow the wheels. When nearly stopped, they follow the accelerator,
	# as if the clutch were slipping.
	var wheel_rpm := top_rpm * speed / gear_speeds[gear]
	var slip_rpm := lerpf(idle_rpm, top_rpm * 0.45, car.throttle)
	var target := clampf(maxf(wheel_rpm, slip_rpm), idle_rpm, top_rpm)
	rpm = lerpf(rpm, target, 1.0 - exp(-14.0 * delta))

	var wanted_load := 0.0 if _shift_left > 0.0 else car.throttle
	_load = move_toward(_load, wanted_load, delta * 9.0)
	_blend_sounds()


## Changes down a little later than it changes up, so it doesn't jump about.
func _choose_gear(speed: float) -> void:
	if gear < gear_speeds.size() - 1 and speed > gear_speeds[gear] * 0.96:
		gear += 1
		_shift_left = shift_time
	elif gear > 0 and speed < gear_speeds[gear - 1] * 0.78:
		gear -= 1


func _blend_sounds() -> void:
	var loudness := db_to_linear(volume - coasting_drop * (1.0 - _load))
	loudness *= lerpf(0.55, 1.0, rpm / top_rpm)
	for i in _players.size():
		var share := 0.0
		if i > 0 and rpm < LOOP_RPM[i]:
			share = inverse_lerp(LOOP_RPM[i - 1], LOOP_RPM[i], rpm)
		elif i < LOOP_RPM.size() - 1 and rpm >= LOOP_RPM[i]:
			share = 1.0 - inverse_lerp(LOOP_RPM[i], LOOP_RPM[i + 1], rpm)
		else:
			share = 1.0
		# A square root keeps the loudness even while two recordings overlap.
		share = sqrt(clampf(share, 0.0, 1.0))
		_players[i].volume_db = linear_to_db(maxf(share * loudness, 0.0001))
		_players[i].pitch_scale = clampf(rpm / LOOP_RPM[i], 0.1, 4.0)
