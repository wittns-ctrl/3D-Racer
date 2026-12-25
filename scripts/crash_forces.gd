class_name CrashForces
extends RefCounted
## Keeps crashes believable. Real cars weigh more than a ton and hit each other with their
## bumpers, so an ordinary crash pushes and spins them, but hardly lifts them. Only a huge
## impact throws a car into the air. The racing cars and the traffic both use this.

## Impacts up to this strength keep the car on the road. The strength is the sudden change
## of speed, in km/h. Driving into a parked car at 100 km/h changes the speed by about 50.
const ORDINARY: float = 85.0
## From this strength, nothing holds the car down.
const HUGE: float = 150.0
## The fastest an ordinary crash can lift a car (m/s) and tip it (radians per second).
const LIFT: float = 0.35
const TIP: float = 0.5
## Speeds that huge impacts reach anyway, so more than that counts as free.
const FREE_LIFT: float = 9.0
const FREE_TIP: float = 9.0
## Smaller changes of speed than this are driving, not a crash. In km/h.
const SMALLEST: float = 4.0
## A crash is over this long after the last touch, in seconds.
const TIME: float = 0.5
## After a hit, the driver has no control over the car for about this long, in seconds.
const SHOCK_TIME: float = 0.7

## How much the last hit shook the driver, from 0 to 1. It fades away.
var shock: float = 0.0

var _body: RigidBody3D
var _strength: float = 0.0
var _time_left: float = 0.0
var _last_velocity: Vector3
var _before: Vector3


func _init(body: RigidBody3D) -> void:
	_body = body


## For when the car is put somewhere else.
func reset() -> void:
	shock = 0.0
	_strength = 0.0
	_time_left = 0.0
	_last_velocity = Vector3.ZERO


## For a car that starts to move as a real object at this speed.
func start_at(velocity: Vector3) -> void:
	_last_velocity = velocity


## Call this at the start of every physics step. ground is the direction the road faces.
func update(delta: float, ground: Vector3) -> void:
	var velocity := _body.linear_velocity
	var change := (velocity - _last_velocity).length() * 3.6
	shock = move_toward(shock, 0.0, delta / SHOCK_TIME)
	_time_left -= delta
	if _body.get_contact_count() > 0:
		if change > SMALLEST:
			if _time_left <= 0.0:
				_before = _last_velocity
			# One crash takes a few steps, so compare with the speed before it.
			_strength = maxf(_strength, (velocity - _before).length() * 3.6)
			shock = maxf(shock, smoothstep(8.0, 45.0, _strength))
			_time_left = TIME
		elif _time_left > 0.0:
			_time_left = TIME
	if _time_left > 0.0 and _strength < HUGE:
		_hold_down(ground, clampf(inverse_lerp(ORDINARY, HUGE, _strength), 0.0, 1.0))
	elif _time_left <= 0.0:
		_strength = 0.0
	_last_velocity = _body.linear_velocity


func _hold_down(ground: Vector3, freedom: float) -> void:
	var free := freedom * freedom
	var rising := _body.linear_velocity.dot(ground)
	var most := lerpf(LIFT, FREE_LIFT, free)
	if rising > most:
		_body.linear_velocity -= ground * (rising - most)
	var turning := _body.angular_velocity
	var spin := ground * turning.dot(ground)
	_body.angular_velocity = spin + (turning - spin).limit_length(lerpf(TIP, FREE_TIP, free))
