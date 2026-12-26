class_name EngineSound
extends CarSound
## Plays the engine from parts of a real recording of a car accelerating, and the
## idle of another. Each part was recorded at certain revs. They are blended together, and sped up or
## slowed down to match the engine. One part is for letting go of the
## accelerator. The revs come from the Powertrain.

@export var car: Car
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -4.0
## How much quieter the engine is when you let go of the accelerator.
@export_range(0.0, 20.0, 0.5, "suffix:dB") var coasting_drop: float = 5.0

@export_group("Revs")
@export_range(500.0, 3000.0, 50.0, "suffix:rpm") var idle_rpm: float = 1300.0
## Higher = a higher-pitched scream at full speed.
@export_range(3000.0, 12000.0, 100.0, "suffix:rpm") var top_rpm: float = 5600.0

const IDLE_RECORDED_RPM: float = 1440.0

## The revs of the sound. The real engine revs higher than the one in the recording.
var rpm: float = 0.0

var _load: float = 0.0

## Each player, and the revs of its recording, from low to high.
var _power: Dictionary[Node, float]
var _coast: Dictionary[Node, float]


func _ready() -> void:
	_set_up_players()
	_power = {
		$Idle: IDLE_RECORDED_RPM, $PowerLow: 2100.0, $PowerMid: 2850.0, $PowerHigh: 3450.0, $PowerTop: 3960.0,
	}
	_coast = {
		$Idle: IDLE_RECORDED_RPM, $PowerLow: 2100.0, $Coast: 3600.0,
	}
	rpm = idle_rpm
	for player in get_children():
		player.volume_db = -80.0
		player.play()


func _physics_process(delta: float) -> void:
	var engine := car.powertrain
	rpm = lerpf(idle_rpm, top_rpm, engine.get_revs())
	var wanted_load := 0.0 if engine.is_shifting else engine.throttle
	_load = move_toward(_load, wanted_load, delta * 12.0)
	# Every second step is enough for the others.
	if car is OpponentCar and (Engine.get_physics_frames() + car.get_index()) % 2 == 0:
		return
	_blend_sounds()


func _blend_sounds() -> void:
	var pitch := car.spec.engine_pitch if car.spec != null else 1.0
	var loudness := db_to_linear(volume - coasting_drop * (1.0 - _load))
	loudness *= lerpf(0.5, 1.0, rpm / top_rpm)

	# Add up power rather than loudness, so blends don't get louder or quieter.
	var energy: Dictionary[Node, float] = {}
	_add_energy(energy, _power, _load)
	_add_energy(energy, _coast, 1.0 - _load)
	for player in energy:
		var recorded_rpm: float = _power.get(player, _coast.get(player))
		player.volume_db = linear_to_db(maxf(sqrt(energy[player]) * loudness, 0.0001))
		player.pitch_scale = clampf(rpm / recorded_rpm * pitch, 0.2, 4.0)


## Shares the sound between the two recordings nearest to the current revs.
func _add_energy(energy: Dictionary[Node, float],
		recordings: Dictionary[Node, float], amount: float) -> void:
	var players := recordings.keys()
	var revs := recordings.values()
	for i in players.size():
		var share := 1.0
		if i > 0 and rpm < revs[i]:
			share = inverse_lerp(revs[i - 1], revs[i], rpm)
		elif i < players.size() - 1 and rpm > revs[i]:
			share = inverse_lerp(revs[i + 1], revs[i], rpm)
		energy[players[i]] = energy.get(players[i], 0.0) + clampf(share, 0.0, 1.0) * amount
