class_name EngineSound
extends CarSound
## Plays the engine. Every car has six loops of its own: standing still, four with the accelerator
## down at different revs, and one after letting go. They are blended together, and sped up or
## slowed down to match the engine. The revs come from the Powertrain.
## tools/build_engine_sounds.py makes the loops.

@export var car: Car
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -4.0
## How much quieter the engine is when you let go of the accelerator.
@export_range(0.0, 20.0, 0.5, "suffix:dB") var coasting_drop: float = 5.0
## How loud the engine is at low revs, compared with the redline.
@export_range(0.1, 1.0, 0.05) var low_revs_volume: float = 0.5

const FOLDER: String = "res://assets/audio/engines/"
const DEFAULT_CAR: String = "la_ferrari"
## The revs of each loop, as a share of the redline. The tool that makes them uses the same shares.
const POWER_REVS: Dictionary[String, float] = {
	"PowerLow": 0.35, "PowerMid": 0.55, "PowerHigh": 0.78, "PowerTop": 1.0,
}
const COAST_REVS: float = 0.6

## The revs you hear.
var rpm: float = 0.0

var _load: float = 0.0

## Each player, and the revs of its loop, from low to high.
var _power: Dictionary[Node, float]
var _coast: Dictionary[Node, float]


func _ready() -> void:
	if car.is_on_show:
		# A car in the menu makes no sound.
		set_physics_process(false)
		return
	var car_name := DEFAULT_CAR
	if car.spec != null:
		car_name = car.spec.resource_path.get_file().get_basename()
	for player: AudioStreamPlayer in get_children():
		player.stream = load("%s%s/%s.wav" % [FOLDER, car_name, player.name.to_snake_case()])
	_set_up_players()
	for player in get_children():
		player.volume_db = -80.0
		player.play()


func _physics_process(delta: float) -> void:
	var engine := car.powertrain
	if _power.is_empty():
		# Not in _ready, because the car puts its engine in after that.
		_find_loop_revs(engine)
	rpm = engine.rpm
	var wanted_load := 0.0 if engine.is_shifting else engine.throttle
	_load = move_toward(_load, wanted_load, delta * 12.0)
	# Every second step is enough for the others.
	if car is OpponentCar and (Engine.get_physics_frames() + car.get_index()) % 2 == 0:
		return
	_blend_sounds()


func _find_loop_revs(engine: Powertrain) -> void:
	_power[$Idle] = engine.idle_rpm
	for player_name in POWER_REVS:
		_power[get_node(player_name)] = POWER_REVS[player_name] * engine.redline_rpm
	_coast = {
		$Idle: engine.idle_rpm, $PowerLow: _power[$PowerLow], $Coast: COAST_REVS * engine.redline_rpm,
	}


func _blend_sounds() -> void:
	var loudness := db_to_linear(volume - coasting_drop * (1.0 - _load))
	loudness *= lerpf(low_revs_volume, 1.0, car.powertrain.get_revs())

	# Add up power rather than loudness, so blends don't get louder or quieter.
	var energy: Dictionary[Node, float] = {}
	_add_energy(energy, _power, _load)
	_add_energy(energy, _coast, 1.0 - _load)
	for player in energy:
		var recorded_rpm: float = _power.get(player, _coast.get(player))
		player.volume_db = linear_to_db(maxf(sqrt(energy[player]) * loudness, 0.0001))
		player.pitch_scale = clampf(rpm / recorded_rpm, 0.2, 4.0)


## Shares the sound between the two loops nearest to the current revs.
func _add_energy(energy: Dictionary[Node, float],
		loops: Dictionary[Node, float], amount: float) -> void:
	var players := loops.keys()
	var revs := loops.values()
	for i in players.size():
		var share := 1.0
		if i > 0 and rpm < revs[i]:
			share = inverse_lerp(revs[i - 1], revs[i], rpm)
		elif i < players.size() - 1 and rpm > revs[i]:
			share = inverse_lerp(revs[i + 1], revs[i], rpm)
		energy[players[i]] = energy.get(players[i], 0.0) + clampf(share, 0.0, 1.0) * amount
