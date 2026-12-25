extends CarSound
## Tyres squealing. Louder and higher the more they slide.

@export var effects: TireEffects
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = -6.5

var _loudness: float = 0.0
var _squeal: Node


func _ready() -> void:
	_set_up_players()
	_squeal = $Squeal
	_squeal.volume_db = -80.0
	_squeal.play()


func _physics_process(delta: float) -> void:
	# Starts quickly and fades out a little slower.
	var wanted := effects.slide
	_loudness = move_toward(_loudness, wanted, delta * (9.0 if wanted > _loudness else 5.0))
	_squeal.volume_db = volume + linear_to_db(maxf(sqrt(_loudness), 0.0001))
	_squeal.pitch_scale = lerpf(0.85, 1.12, _loudness)
