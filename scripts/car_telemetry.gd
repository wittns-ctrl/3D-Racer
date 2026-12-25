class_name CarTelemetry
extends Node
## Measures what the player's car is doing, mostly as numbers from 0 to 1, so the
## race audio doesn't need to know how the car works. It only reads the car.

## The driver let go of the accelerator while the turbo was at high pressure.
signal blow_off(boost: float)

enum Surface { ASPHALT, GRASS, KERB, AIR }

@export var car: Car

@export_group("Turbo")
## Seconds for the turbo to reach full pressure.
@export_range(0.1, 3.0, 0.05, "suffix:s") var spool_time: float = 0.9
## Letting go above this pressure opens the blow-off valve.
@export_range(0.0, 1.0, 0.05) var blow_off_boost: float = 0.6

@export_group("Tunnels")
## A roof further away than this doesn't count.
@export_range(3.0, 50.0, 1.0, "suffix:m") var roof_height: float = 14.0

## This much of the road's width at each side counts as the kerb, in metres.
const KERB_WIDTH: float = 0.8
## Looks for a roof: straight up, and slanted to each side, forwards and backwards.
const ROOF_DIRECTIONS: Array[Vector3] = [
	Vector3(0, 1, 0), Vector3(0.7, 1, 0), Vector3(-0.7, 1, 0),
	Vector3(0, 1, 0.9), Vector3(0, 1, -0.9),
]

## 0 = idle, 1 = redline.
var rpm: float = 0.0
## 0 = coasting, 1 = full throttle.
var throttle_load: float = 0.0
## 0 = standing still, 1 = top speed.
var speed: float = 0.0
## Turbo pressure. It is worked out for the sound only: it doesn't push the car.
var turbo_boost: float = 0.0
## True only in the step when the blow-off valve opens.
var bov_trigger: bool = false
var nitro_active: bool = false
## How hard the tyres drift or skid.
var tire_slip: float = 0.0
var surface: Surface = Surface.ASPHALT
## 0 = open road, 1 = inside a tunnel.
var enclosure: float = 0.0

var _roof_hits: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _next_ray: int = 0

@onready var _engine: EngineSound = car.get_node("EngineSound")
@onready var _tires: TireEffects = car.get_node("TireEffects")


func _physics_process(delta: float) -> void:
	rpm = clampf(inverse_lerp(_engine.idle_rpm, _engine.top_rpm, _engine.rpm), 0.0, 1.0)
	throttle_load = car.throttle
	speed = clampf(absf(car.get_forward_speed()) * 3.6 / car.top_speed, 0.0, 1.0)
	tire_slip = _tires.slide
	nitro_active = false
	if car.handling != null:
		nitro_active = car.handling.is_boosting()
		if car.handling.is_drifting:
			tire_slip = maxf(tire_slip, car.handling.drift_amount)
	surface = _find_surface()
	_update_turbo(delta)
	_update_enclosure(delta)


func _update_turbo(delta: float) -> void:
	# Pressure needs both an open throttle and some revs.
	var wanted := throttle_load * smoothstep(0.2, 0.7, rpm)
	bov_trigger = false
	if throttle_load < 0.2 and turbo_boost > blow_off_boost:
		bov_trigger = true
		blow_off.emit(turbo_boost)
		turbo_boost = 0.0
	turbo_boost = move_toward(turbo_boost, wanted, delta / spool_time)


func _find_surface() -> Surface:
	var on_ground := 0
	for wheel in _tires.get_wheels():
		if wheel.is_in_contact():
			on_ground += 1
	if on_ground == 0:
		return Surface.AIR
	if _tires.on_grass >= 0.5:
		return Surface.GRASS
	if car.track != null:
		var along := car.track.get_along(car.global_position)
		var side := absf(car.track.get_side_offset(car.global_position, along))
		# The wheels are about a metre from the middle of the car.
		if side + 1.0 > car.track.road_width / 2.0 - KERB_WIDTH:
			return Surface.KERB
	return Surface.ASPHALT


## Looks in one direction each step, which costs almost nothing.
func _update_enclosure(delta: float) -> void:
	var from := car.global_position + Vector3.UP
	var direction := (car.global_basis * ROOF_DIRECTIONS[_next_ray]).normalized()
	var ray := PhysicsRayQueryParameters3D.create(from, from + direction * roof_height)
	ray.exclude = [car.get_rid()]
	var hit := car.get_world_3d().direct_space_state.intersect_ray(ray)
	_roof_hits[_next_ray] = 0.0 if hit.is_empty() else 1.0
	_next_ray = (_next_ray + 1) % ROOF_DIRECTIONS.size()
	var covered := 0.0
	for each in _roof_hits:
		covered += each / _roof_hits.size()
	# One slanted hit is only a wall or a tree. A tunnel covers most directions.
	enclosure = move_toward(enclosure, smoothstep(0.3, 0.9, covered), delta * 3.0)
