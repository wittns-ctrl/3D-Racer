class_name BrakeDrift
extends Node
## The brake key works like in Asphalt 8. In a straight line it only brakes. While
## steering, a tap throws the car into a drift that keeps its speed. Car calls this in
## every physics step.
##
## Steer into the corner to keep drifting. Straighten up to leave the drift, or tap the
## brake again to snap out of it. Holding the brake slows the drift down.
##
## The handbrake is different: that slide comes only from the tyres.

@export var car: Car
## Off for the rivals, who only brake when they want to slow down.
@export var enabled: bool = true

@export_group("Start")
## Below this speed the brake only brakes.
@export_range(10.0, 150.0, 1.0, "suffix:km/h") var min_speed: float = 50.0
## How far you must steer. Higher = small corrections while braking never start a drift.
@export_range(0.1, 1.0, 0.05) var min_steering: float = 0.5

@export_group("Drift")
## How far the nose points into the corner with full steering.
@export_range(10.0, 60.0, 1.0, "suffix:°") var angle: float = 32.0
## How quickly the car swings into and out of the drift.
@export_range(1.0, 15.0, 0.5) var response: float = 5.0
## How tightly the drift turns, compared with normal cornering at that speed.
@export_range(0.5, 2.0, 0.05) var cornering: float = 1.2

@export_group("Speed lost each second")
## With the accelerator down.
@export_range(0.0, 20.0, 0.5, "suffix:m/s²") var loss: float = 1.0
## Without the accelerator.
@export_range(0.0, 20.0, 0.5, "suffix:m/s²") var coasting_loss: float = 4.0
## While holding the brake. A short tap costs almost nothing.
@export_range(0.0, 20.0, 0.5, "suffix:m/s²") var braking_loss: float = 11.0

## Holding the brake longer than this is braking, not a tap. In seconds.
const TAP_TIME: float = 0.3
## Letting go of the steering for this long ends the drift, in seconds.
const STRAIGHTEN_WAIT: float = 0.12
## The drift is over when the nose is this close to the direction of travel, in degrees.
const END_ANGLE: float = 6.0
## It also ends below this share of min_speed.
const END_SPEED: float = 0.6
## A drift survives small bumps, but not a shock bigger than this.
const BIGGEST_SHOCK: float = 0.25
## The most this script may push (m/s²) and turn (rad/s²) the car.
const MOST_PUSH: float = 22.0
const MOST_TURN: float = 30.0

var is_active: bool = false

## 1 = drifting to the left, -1 = to the right.
var _side: float = 0.0
var _is_leaving: bool = false
## The driver tapped the brake again, so steering can't keep the drift going.
var _is_snapping: bool = false
var _straight_time: float = 0.0
var _press_time: float = 0.0
## The brake must be let go before it can do something new.
var _is_brake_ready: bool = true
## This press ended a drift, so a short one doesn't brake.
var _ended_drift: bool = false
## Extra push along the direction of travel (x) and towards the left of it (y), in m/s².
var _push: Vector2 = Vector2.ZERO


## For when the car is put somewhere else.
func stop() -> void:
	is_active = false
	_is_leaving = false
	_is_snapping = false
	_ended_drift = false
	_push = Vector2.ZERO


## Reads the brake, before the pedals do their work.
func update(delta: float) -> void:
	var is_pressed := car.brake_input > 0.3
	_press_time = _press_time + delta if is_pressed else 0.0
	if not is_pressed:
		_is_brake_ready = true
		_ended_drift = false
	if is_active:
		_watch_end(delta, is_pressed)
	elif is_pressed and _is_brake_ready and _can_start():
		_is_brake_ready = false
		is_active = true
		_is_leaving = false
		_is_snapping = false
		_side = signf(car.steer_input)
		_straight_time = 0.0
	if is_active:
		_find_push()


## The part of the pedal that goes to the real brakes.
func get_pedal(brake: float) -> float:
	if is_active or (_ended_drift and _press_time < TAP_TIME):
		return 0.0
	return brake


## The push on the car, in newtons. It makes up for the speed that sliding tyres lose.
func get_force() -> Vector3:
	if not is_active:
		return Vector3.ZERO
	var ahead := _get_direction()
	return (ahead * _push.x + car.global_basis.y.cross(ahead) * _push.y) * car.mass


## How the car should turn, in rad/s². turning is how fast it turns now, and path_turning
## how fast its direction of travel turns.
func get_yaw_push(turning: float, path_turning: float) -> float:
	var missing := _get_wanted_angle() - _get_angle()
	var wanted := path_turning + missing * _side * response
	return clampf((wanted - turning) * response * 2.0, -MOST_TURN, MOST_TURN)


func _can_start() -> bool:
	return enabled and not car.held and not car.has_finished and not car.handbrake_input \
			and car.get_forward_speed() * 3.6 > min_speed and car.crash.shock < BIGGEST_SHOCK \
			and car.handling.get_steering() * signf(car.steer_input) > min_steering \
			and car.handling.is_on_road()


func _watch_end(delta: float, is_pressed: bool) -> void:
	# 1 = steering into the corner, -1 = out of it.
	var into := car.steer_input * _side
	_straight_time = _straight_time + delta if into < 0.1 else 0.0
	if is_pressed and _is_brake_ready:
		_is_brake_ready = false
		_is_snapping = true
		_ended_drift = true
	_is_leaving = _is_snapping or _straight_time > STRAIGHTEN_WAIT
	if car.get_forward_speed() * 3.6 < min_speed * END_SPEED or car.handbrake_input \
			or car.has_finished or car.crash.shock > BIGGEST_SHOCK or not car.handling.is_on_road() \
			or (_is_leaving and _get_angle() < deg_to_rad(END_ANGLE)):
		is_active = false
		_push = Vector2.ZERO


## Compares how the car moved in the last step with how it should move.
func _find_push() -> void:
	var ahead := _get_direction()
	var felt := car.global_basis * car.dynamics.acceleration
	var now := Vector2(felt.dot(ahead), felt.dot(car.global_basis.y.cross(ahead)))
	var into := clampf(car.steer_input * _side, 0.0, 1.0)
	var grip := car.dynamics.get_corner_grip(car.linear_velocity.length())
	var wanted := Vector2(-loss, grip * cornering * lerpf(0.4, 1.0, into) * _side)
	if car.brake_input > 0.3 and _press_time > TAP_TIME:
		wanted.x = -braking_loss * car.brake_input
	elif car.accelerate_input < 0.1:
		wanted.x = -coasting_loss
	if _is_leaving:
		# The tyres pull the car to where its nose points.
		wanted.y = now.y - _push.y
	_push = (_push + (wanted - now) * 0.3).limit_length(MOST_PUSH)


func _get_wanted_angle() -> float:
	if _is_leaving:
		return 0.0
	var into := clampf(car.steer_input * _side, 0.0, 1.0)
	return deg_to_rad(angle) * lerpf(0.5, 1.0, into)


## How far the nose points into the corner now, in radians.
func _get_angle() -> float:
	return -car.handling.get_slide_angle() * _side


## The direction of travel along the road.
func _get_direction() -> Vector3:
	var up := car.global_basis.y
	return (car.linear_velocity - up * car.linear_velocity.dot(up)).normalized()
