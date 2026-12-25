class_name ArcadeHandling
extends Node
## Makes the player's car drive like an arcade racer: quick steering, lots of grip,
## easy drifts, nitro and smooth landings. Car calls it every physics step.
##
## Drift: brake (or handbrake) while steering. Steer into the corner for more, and
## the other way for less. Straighten up to leave the drift, or press nitro or the
## brake again to snap out of it. Drifting fills the nitro.
##
## Nitro: press once for a normal boost. Press again while the bar is lit for a
## Perfect Nitro. Press twice quickly with a full bar for a Shockwave.

signal drift_started
signal drift_ended
signal nitro_started(kind: Nitro)

enum Nitro { OFF, NORMAL, PERFECT, SHOCKWAVE }

@export var car: Car

@export_group("Steering")
## Higher = the car turns more, and reacts sooner.
@export_range(0.5, 2.0, 0.05) var steering_sensitivity: float = 1.0
## Sideways push in corners. Higher = tighter corners at the same speed.
@export_range(10.0, 50.0, 0.5, "suffix:m/s²") var corner_force: float = 25.0
## How much of that is left at 300 km/h. Lower = calmer at high speed.
@export_range(0.2, 1.0, 0.05) var high_speed_steering: float = 0.7
## Seconds from straight to full steering.
@export_range(0.02, 1.0, 0.01, "suffix:s") var turn_in_time: float = 0.14
## Seconds for the wheels to straighten when you let go.
@export_range(0.02, 1.0, 0.01, "suffix:s") var straighten_time: float = 0.09
## How firmly the car keeps to the direction you steer. This stops spins.
@export_range(0.0, 20.0, 0.5) var stability: float = 14.0

@export_group("Grip and speed")
## Tyre grip compared with the car's own.
@export_range(1.0, 3.0, 0.05) var extra_grip: float = 1.5
## Push towards the road at top speed. 1 = as much as the car's own weight.
@export_range(0.0, 2.0, 0.05) var downforce: float = 0.6
## Extra engine power when setting off. It fades away by half the top speed.
@export_range(1.0, 3.0, 0.05) var launch_power: float = 1.6

@export_group("Drift")
## Off for the rivals, who only brake when they brake.
@export var can_drift: bool = true
## No drifts below this speed.
@export_range(10.0, 150.0, 1.0, "suffix:km/h") var drift_min_speed: float = 50.0
## The most the car points into the corner while drifting.
@export_range(10.0, 70.0, 1.0, "suffix:°") var drift_angle: float = 38.0
## Makes every drift angle bigger or smaller.
@export_range(0.3, 1.7, 0.05) var drift_slip_factor: float = 1.0
## How quickly the car swings into and out of the drift.
@export_range(1.0, 15.0, 0.5) var drift_response: float = 6.0
## Sideways push while drifting with full steering. Higher = tighter drifts.
@export_range(10.0, 60.0, 0.5, "suffix:m/s²") var drift_corner_force: float = 30.0
## Speed lost each second when drifting without the accelerator.
@export_range(0.0, 20.0, 0.5, "suffix:m/s²") var drift_drag: float = 4.0
## Speed lost each second when holding the brake in a drift. A short tap costs nothing.
@export_range(0.0, 20.0, 0.5, "suffix:m/s²") var drift_braking: float = 9.0
## How much nitro a full drift fills each second. 1 = the whole bar.
@export_range(0.0, 1.0, 0.01) var drift_charge_rate: float = 0.24
## Push forwards when leaving a drift.
@export_range(0.0, 30.0, 0.5, "suffix:m/s²") var exit_push: float = 8.0

@export_group("Nitro")
## In the bar at the start of a race.
@export_range(0.0, 1.0, 0.05) var starting_nitro: float = 0.34
## Fills by itself each second, without drifting.
@export_range(0.0, 0.2, 0.005) var slow_charge_rate: float = 0.015
## The part of the bar that one boost uses.
@export_range(0.1, 1.0, 0.01) var segment: float = 1.0 / 3.0
## The bar used each second.
@export_range(0.05, 1.0, 0.01) var burn_rate: float = 0.18
## When the second press counts as perfect, in seconds after the first.
@export var perfect_window: Vector2 = Vector2(0.5, 1.0)
## Two presses within this time make a Shockwave, if the bar is full.
@export_range(0.1, 0.5, 0.01, "suffix:s") var double_press_time: float = 0.3
## Extra push for each kind of nitro.
@export var nitro_push: Dictionary[Nitro, float] = {
	Nitro.NORMAL: 9.0, Nitro.PERFECT: 13.0, Nitro.SHOCKWAVE: 18.0,
}
## Top speed for each kind of nitro, compared with the normal top speed.
@export var nitro_speed: Dictionary[Nitro, float] = {
	Nitro.NORMAL: 1.22, Nitro.PERFECT: 1.3, Nitro.SHOCKWAVE: 1.38,
}

@export_group("In the air")
## How firmly the car levels itself in the air, for smooth landings.
@export_range(0.0, 20.0, 0.5) var air_levelling: float = 5.0

## Distance between the front and rear wheels, for working out how it turns.
const WHEELBASE: float = 2.75
## Leaning further than this, the car pushes itself upright. 1 = level, 0 = on its side.
const MOST_LEAN: float = 0.88
const GRAVITY: float = 9.8
## The grip that corner_force was chosen for. Cars with more grip turn better.
const USUAL_GRIP: float = 2.2
## Tyre grip in a drift. The script steers the car, so the tyres mustn't fight it.
const DRIFT_TIRE_GRIP: float = 0.05
## Letting go of the steering for this long ends the drift.
const STRAIGHTEN_WAIT: float = 0.15
## The drift is over when the car points this close to where it is going.
const DRIFT_END_ANGLE: float = 5.0
## Holding the brake longer than this in a drift slows the car down.
const TAP_TIME: float = 0.35
## From one side to the other. 1 is from straight to full steering.
const SUDDEN_TURN: float = 1.2
const FASTEST_TURN: float = 2.2
## A drift survives small bumps, but not hits harder than this, in km/h.
const DRIFT_BREAKING_HIT: float = 14.0
## How quickly the car slows down to its normal top speed after nitro, in m/s².
const OVERSPEED_DRAG: float = 5.0

## How suddenly the driver throws the car from one side to the other, from 0 to 1. It
## fades within half a second. For the tyre sound: the car itself doesn't slide.
var flick: float = 0.0
var is_drifting: bool = false
## Angle between where the car points and where it goes, from 0 to 1.
var drift_amount: float = 0.0
## The nitro in the bar, from 0 to 1.
var nitro: float = 0.0
var nitro_kind: Nitro = Nitro.OFF

## 1 = drifting to the left, -1 = to the right.
var _side: float = 0.0
var _drift_time: float = 0.0
var _straight_time: float = 0.0
var _air_time: float = 0.0
## Steering from -1 to 1, after smoothing.
var _steer: float = 0.0
## The brake must be let go before it can start or stop another drift.
var _brake_ready: bool = true
var _nitro_time: float = 0.0
## What is left to burn in this boost.
var _to_burn: float = 0.0
var _push_left: float = 0.0
var _wheels: Array[VehicleWheel3D] = []


func _ready() -> void:
	add_to_group("restartable")
	for wheel in car.get_children():
		if wheel is VehicleWheel3D:
			_wheels.append(wheel)
	car.get_node("CrashSound").hit.connect(_on_hit)
	restart()


func restart() -> void:
	nitro = starting_nitro
	stop_moves()


## Ends the drift and the boost, for when the car is put somewhere else.
func stop_moves() -> void:
	is_drifting = false
	drift_amount = 0.0
	nitro_kind = Nitro.OFF
	_steer = 0.0
	flick = 0.0
	_push_left = 0.0
	_air_time = 0.0


## Everything except the engine, brakes and wheels, which Car does afterwards.
func update(delta: float) -> void:
	var on_ground := 0
	for wheel in _wheels:
		on_ground += int(wheel.is_in_contact())
	_air_time = 0.0 if on_ground >= 2 else _air_time + delta
	var can_play := not car.held and not car.has_finished

	_smooth_steering(delta)
	_update_nitro(delta, can_play)
	_watch_drift_button(can_play)
	if is_drifting:
		_drift(delta)
	elif _air_time == 0.0:
		_keep_stable(delta)
	if _air_time > 0.0 or car.global_basis.y.y < MOST_LEAN:
		_level(delta)
	if _air_time == 0.0:
		_press_down()
		_push_forwards(delta)


## The top speed now, in km/h, with nitro.
func get_top_speed() -> float:
	return car.top_speed * nitro_speed.get(nitro_kind, 1.0)


## True just after a drift. The brake may still be held from the drift, but the
## player doesn't want to slow down now.
func is_leaving_drift() -> bool:
	return _push_left > 0.0 and not _brake_ready


func is_boosting() -> bool:
	return nitro_kind != Nitro.OFF


## True while a second press gives a Perfect Nitro.
func is_perfect_time() -> bool:
	return nitro_kind == Nitro.NORMAL \
			and _nitro_time >= perfect_window.x and _nitro_time <= perfect_window.y


## Stronger when setting off, for a quick start.
func get_engine_boost(speed: float) -> float:
	var ratio := clampf(absf(speed) * 3.6 / (car.top_speed * 0.5), 0.0, 1.0)
	return lerpf(launch_power, 1.0, ratio)


func get_grip() -> float:
	return DRIFT_TIRE_GRIP if is_drifting else extra_grip


## The angle of the front wheels now, in radians.
func get_steering() -> float:
	if is_drifting:
		# The front wheels point where the car is going.
		return -_side * deg_to_rad(drift_angle) * drift_amount * 0.7
	return _steer * get_max_steering_angle()


## The angle that uses all the grip at this speed. So it is large at low speed and
## tiny at 300 km/h, and the front tyres never slide.
func get_max_steering_angle() -> float:
	var speed := absf(car.get_forward_speed())
	var force := corner_force * steering_sensitivity * car.front_grip / USUAL_GRIP
	force *= lerpf(1.0, high_speed_steering, clampf(speed * 3.6 / 300.0, 0.0, 1.0))
	var angle := atan(WHEELBASE * force / maxf(speed * speed, 1.0))
	return minf(angle, deg_to_rad(car.low_speed_angle))


func _smooth_steering(delta: float) -> void:
	var wanted := car.steer_input
	# Going back to the middle is quicker than turning in.
	var is_returning := absf(wanted) < absf(_steer) or wanted * _steer < 0.0
	var time := straighten_time if is_returning else turn_in_time / steering_sensitivity
	flick = move_toward(flick, 0.0, delta * 2.0)
	var is_fast := car.get_forward_speed() * 3.6 > drift_min_speed
	if is_fast and _air_time == 0.0 and absf(wanted - _steer) > SUDDEN_TURN:
		flick = 1.0
	_steer = move_toward(_steer, wanted, delta / time)


## Turns the car exactly as fast as the front wheels ask for, so it can't spin.
func _keep_stable(delta: float) -> void:
	var speed := car.get_forward_speed()
	if absf(speed) < 4.0 or stability == 0.0:
		return
	var up := car.global_basis.y
	var turning := car.angular_velocity.dot(up)
	var wanted := speed * tan(get_steering()) / WHEELBASE
	_change_turning(up * (wanted - turning) * (1.0 - exp(-stability * delta)))


func _press_down() -> void:
	var ratio := clampf(car.linear_velocity.length() * 3.6 / car.top_speed, 0.0, 1.0)
	car.apply_central_force(-car.global_basis.y * car.mass * GRAVITY * downforce * ratio * ratio)


## Levels the nose and the roll, for smooth landings and so that it can't roll over.
func _level(delta: float) -> void:
	var up := car.global_basis.y
	var tilt := up.cross(Vector3.UP)
	var wanted := tilt * air_levelling
	var smoothing := 1.0 - exp(-air_levelling * 2.0 * delta)
	_change_turning((wanted - car.angular_velocity) * smoothing)


## These two add a push. Setting the car's velocity instead would undo the work of
## the suspension, and the car would sink into the road.
func _change_speed(change: Vector3) -> void:
	car.apply_central_impulse(change * car.mass)


func _change_turning(change: Vector3) -> void:
	var axes := car.global_basis
	car.apply_torque_impulse(axes * (axes.inverse() * change * car.inertia))


# --- Drift ---

func _watch_drift_button(can_play: bool) -> void:
	var is_pressed := car.brake_input > 0.3 or car.handbrake_input
	if not is_pressed:
		_brake_ready = true
		return
	if not can_drift or not _brake_ready or not can_play or _air_time > 0.0:
		return
	if is_drifting:
		_brake_ready = false
		_snap_out()
		return
	var is_fast := car.get_forward_speed() * 3.6 > drift_min_speed
	# Braking in a straight line is only braking.
	if is_fast and absf(car.steer_input) > 0.3 and not _is_on_grass():
		_brake_ready = false
		_side = signf(car.steer_input)
		is_drifting = true
		_drift_time = 0.0
		_straight_time = 0.0
		drift_started.emit()


func _drift(delta: float) -> void:
	var up := car.global_basis.y
	var climb := up * car.linear_velocity.dot(up)
	var moving := car.linear_velocity - climb
	var speed := moving.length()
	if speed * 3.6 < drift_min_speed * 0.6 or _air_time > 0.25 or _is_on_grass():
		_end_drift()
		return
	_drift_time += delta

	# How far the car points into the corner, compared with where it is going.
	var angle := moving.signed_angle_to(car.global_basis.z, up) * _side
	var most := deg_to_rad(drift_angle * drift_slip_factor)
	# 1 = steering into the corner, -1 = out of it.
	var into := car.steer_input * _side
	_straight_time = _straight_time + delta if into < 0.1 else 0.0
	var is_leaving := _straight_time > STRAIGHTEN_WAIT
	if is_leaving and angle < deg_to_rad(DRIFT_END_ANGLE):
		_end_drift()
		_push_left = _get_exit_time()
		return
	drift_amount = clampf(angle / most, 0.0, 1.0)

	# The way the car goes round the corner.
	var grip_share := car.front_grip / USUAL_GRIP
	var turn := drift_corner_force * grip_share / speed * lerpf(0.3, 1.0, clampf(into, 0.0, 1.0))
	if is_leaving:
		# Slide back towards where the car points.
		turn = maxf(angle, 0.0) * 1.5
	turn = minf(turn, FASTEST_TURN)
	# The way it points: that, plus swinging towards the wanted angle.
	var wanted := 0.0 if is_leaving else most * lerpf(0.45, 1.0, clampf(into, 0.0, 1.0))
	var swing := clampf((wanted - angle) * drift_response, -4.0, 4.0)
	_change_turning(up * ((turn + swing) * _side - car.angular_velocity.dot(up)))

	if car.accelerate_input > 0.0 or is_boosting():
		var limit := get_top_speed() / 3.6
		if speed < limit:
			speed = minf(speed + car.accelerate_input * 2.0 * delta, limit)
	else:
		speed -= drift_drag * delta
	var is_holding_brake := car.brake_input > 0.3 or car.handbrake_input
	if is_holding_brake and _drift_time > TAP_TIME:
		speed -= drift_braking * delta
	_change_speed(moving.normalized().rotated(up.normalized(), turn * _side * delta) * speed - moving)
	nitro = minf(nitro + drift_charge_rate * drift_amount * delta, 1.0)


## Stops the slide at once: the car goes exactly where it points, with a push.
func _snap_out() -> void:
	var up := car.global_basis.y
	var climb := up * car.linear_velocity.dot(up)
	var moving := car.linear_velocity - climb
	_change_speed(car.global_basis.z * moving.length() - moving)
	_change_turning(-up * car.angular_velocity.dot(up))
	_push_left = _get_exit_time()
	_end_drift()


func _end_drift() -> void:
	is_drifting = false
	drift_amount = 0.0
	drift_ended.emit()


## A longer drift gives a longer push.
func _get_exit_time() -> float:
	return clampf(_drift_time * 0.5, 0.2, 0.9)


func _is_on_grass() -> bool:
	if car.track == null:
		return false
	var on_road := 0
	for wheel in _wheels:
		on_road += int(car.track.is_wheel_on_road(wheel))
	return on_road <= 1


func _on_hit(strength: float) -> void:
	if is_drifting and strength > DRIFT_BREAKING_HIT:
		_end_drift()


# --- Nitro ---

func _update_nitro(delta: float, can_play: bool) -> void:
	if can_play and car.nitro_input:
		_press_nitro()
	if not is_boosting():
		if can_play:
			nitro = minf(nitro + slow_charge_rate * delta, 1.0)
		return
	_nitro_time += delta
	var burned := burn_rate * (2.0 if nitro_kind == Nitro.SHOCKWAVE else 1.0) * delta
	nitro = maxf(nitro - burned, 0.0)
	_to_burn -= burned
	# Braking stops it, except that a press may only be the start of a drift.
	var is_braking := car.brake_input > 0.3 and not is_drifting and absf(car.steer_input) < 0.3
	if _to_burn <= 0.0 or nitro <= 0.0 or is_braking or not can_play:
		nitro_kind = Nitro.OFF


func _press_nitro() -> void:
	if is_drifting:
		_snap_out()
	if nitro_kind == Nitro.NORMAL:
		if _nitro_time <= double_press_time and nitro > 0.9:
			_start_nitro(Nitro.SHOCKWAVE, nitro)
		elif is_perfect_time():
			_start_nitro(Nitro.PERFECT, _to_burn)
	elif nitro_kind == Nitro.OFF and nitro > 0.05:
		_nitro_time = 0.0
		_start_nitro(Nitro.NORMAL, minf(segment, nitro))


func _start_nitro(kind: Nitro, amount: float) -> void:
	nitro_kind = kind
	_to_burn = amount
	nitro_started.emit(kind)


func _push_forwards(delta: float) -> void:
	_push_left = maxf(_push_left - delta, 0.0)
	var speed := car.get_forward_speed() * 3.6
	var push: float = nitro_push.get(nitro_kind, 0.0)
	var limit := get_top_speed()
	if _push_left > 0.0 and not is_boosting():
		push = exit_push
		limit *= 1.05
	if speed > limit:
		push = -OVERSPEED_DRAG
	elif speed < 0.0:
		return
	else:
		push *= clampf((1.0 - speed / limit) / 0.05, 0.0, 1.0)
	car.apply_central_force(car.global_basis.z * car.mass * push)
