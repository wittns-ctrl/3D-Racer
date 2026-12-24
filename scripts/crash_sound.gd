extends CarSound
## Plays a crash when the car hits something, and a scrape while it slides
## along a barrier. The harder the hit, the louder and heavier the sound.

## The car hit something. The strength is its sudden change of speed in km/h.
signal hit(strength: float)

@export var car: Car
## Overall loudness.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume: float = 0.0
## Hits that change the car's speed by less than this make no crash sound.
@export_range(1.0, 30.0, 0.5, "suffix:km/h") var smallest_hit: float = 5.0
## Hits harder than this use the heavy crash sounds.
@export_range(5.0, 100.0, 1.0, "suffix:km/h") var hard_hit: float = 18.0
## A hit this hard is played at full loudness.
@export_range(10.0, 150.0, 1.0, "suffix:km/h") var loudest_hit: float = 55.0

## Shortest time between two crash sounds, so one hit doesn't stutter.
const PAUSE: float = 0.18
## A hit is spread over a few physics steps. Its strength is added up over this
## many before the sound plays, which is too short a wait to notice.
const STEPS_PER_HIT: int = 3
## Sliding slower than this (m/s) makes no scraping sound.
const SCRAPE_SPEED: float = 1.5

## How hard the last hit was, in km/h of speed change.
var last_hit: float = 0.0

var _last_velocity: Vector3
var _last_position: Vector3
var _pause_left: float = 0.0
var _scrape: float = 0.0
var _hit_so_far: float = 0.0
var _steps_left: int = 0

var _light: Node
var _hard: Node
var _scraping: Node


func _ready() -> void:
	_set_up_players()
	_light = $Light
	_hard = $Hard
	_scraping = $Scrape
	_scraping.volume_db = -80.0
	_scraping.play()


func _physics_process(delta: float) -> void:
	_pause_left = maxf(_pause_left - delta, 0.0)
	var velocity := car.linear_velocity
	var change := (velocity - _last_velocity).length() * 3.6
	# Resetting the car also stops it suddenly, but it jumps to a new place.
	var expected_move := maxf(_last_velocity.length(), velocity.length()) * delta
	var was_moved := car.global_position.distance_to(_last_position) > expected_move + 0.3
	_last_velocity = velocity
	_last_position = car.global_position

	var is_touching := car.get_contact_count() > 0
	if was_moved:
		_steps_left = 0
	elif _steps_left > 0:
		_hit_so_far += change
		_steps_left -= 1
		if _steps_left == 0:
			_play_hit(_hit_so_far)
	elif is_touching and change > smallest_hit and _pause_left == 0.0:
		_hit_so_far = change
		_steps_left = STEPS_PER_HIT - 1

	_update_scrape(is_touching, velocity.length(), delta)


func _play_hit(strength: float) -> void:
	last_hit = strength
	hit.emit(strength)
	_pause_left = PAUSE
	var player := _hard if strength > hard_hit else _light
	var loudness := clampf(inverse_lerp(0.0, loudest_hit, strength), 0.15, 1.0)
	player.volume_db = volume + linear_to_db(sqrt(loudness))
	player.play()


func _update_scrape(is_touching: bool, speed: float, delta: float) -> void:
	var wanted := 0.0
	if is_touching and speed > SCRAPE_SPEED:
		wanted = clampf(speed / 25.0, 0.2, 1.0)
	# Starts quickly and fades out a little slower.
	_scrape = move_toward(_scrape, wanted, delta * (12.0 if wanted > _scrape else 5.0))
	_scraping.volume_db = volume - 8.0 + linear_to_db(maxf(_scrape, 0.0001))
	_scraping.pitch_scale = lerpf(0.75, 1.25, clampf(speed / 35.0, 0.0, 1.0))
