extends CarSound
## Tyres squealing. Louder and higher the more they slide. A drift has a sound of its
## own. Spins and sudden turns use the other one.

@export var effects: TireEffects
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -6.5
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var drift_volume: float = -7.0

var _loudness: float = 0.0
var _drift_loudness: float = 0.0
var _squeal: Node
var _drift: Node


func _ready() -> void:
	_set_up_players()
	_squeal = $Squeal
	_drift = $Drift
	for player: Node in [_squeal, _drift]:
		player.volume_db = -80.0
		player.play()


func _physics_process(delta: float) -> void:
	# Starts quickly and fades out a little slower.
	var handling := effects.car.handling
	var is_drifting := handling != null and handling.is_drifting and effects.on_grass < 0.5
	var angle := handling.drift_amount if is_drifting else 0.0
	var wanted_drift := lerpf(0.35, 1.0, angle) if is_drifting else 0.0
	_drift_loudness = move_toward(_drift_loudness, wanted_drift, delta * (7.0 if is_drifting else 4.0))
	_drift.volume_db = drift_volume + linear_to_db(maxf(_drift_loudness, 0.0001))
	_drift.pitch_scale = lerpf(0.92, 1.05, angle)

	var wanted := 0.0 if is_drifting else effects.slide
	_loudness = move_toward(_loudness, wanted, delta * (9.0 if wanted > _loudness else 5.0))
	_squeal.volume_db = volume + linear_to_db(maxf(sqrt(_loudness), 0.0001))
	_squeal.pitch_scale = lerpf(0.85, 1.12, _loudness)
