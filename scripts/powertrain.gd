class_name Powertrain
extends Node
## The engine, clutch, gearbox, differential and nitrous. Each car has its own (see set_up). It gives each driven wheel
## its turning force. The engine sound and the rev counter read the revs from here.

signal shifted(new_gear: int)

enum Drive { REAR, FRONT, ALL }
## Where in its revs an engine is strong.
enum Torque {
	## An ordinary sports car engine.
	USUAL,
	## A big engine that pulls hard from low revs, like an American V8.
	LOW,
	## A racing engine that only wakes up at high revs.
	HIGH,
	## Weak at first. Then the turbo pushes.
	TURBO,
	## An electric motor: all its force at once, and less the faster it turns.
	ELECTRIC,
}

@export var car: Car

@export_group("Engine")
@export_range(500.0, 2000.0, 50.0, "suffix:rpm") var idle_rpm: float = 1000.0
@export_range(4000.0, 12000.0, 100.0, "suffix:rpm") var redline_rpm: float = 8000.0
@export var torque: Torque = Torque.USUAL
## The engine's power comes from the car's engine_power, which is its push at this speed.
@export_range(40.0, 250.0, 1.0, "suffix:km/h") var power_speed: float = 165.0
## How strongly the engine slows the car when you let go, compared with its peak torque.
@export_range(0.0, 0.5, 0.01) var engine_braking: float = 0.16
## Weight of the engine's turning parts. Higher = slower revs and softer wheelspin.
@export_range(0.02, 0.5, 0.01) var engine_inertia: float = 0.08

@export_group("Gearbox")
@export var gear_ratios: Array[float] = [3.1, 2.2, 1.68, 1.35, 1.13, 0.97]
## 0 = chosen so that the car reaches its top speed at the redline in top gear.
@export_range(0.0, 10.0, 0.05) var final_drive: float = 0.0
@export_range(0.0, 0.6, 0.01, "suffix:s") var shift_time: float = 0.11
## Automatic changes: up at this share of the redline, and down when the lower gear
## would be below the second one.
@export_range(0.5, 1.0, 0.01) var shift_up_at: float = 0.95
@export_range(0.3, 0.9, 0.01) var shift_down_at: float = 0.74

@export_group("Drive")
@export var drive: Drive = Drive.REAR
## With all-wheel drive, the share that goes to the front.
@export_range(0.0, 1.0, 0.05) var front_share: float = 0.35
## Limited-slip differential: how much of the torque can move to the slower wheel.
## 0 = open, 1 = nearly locked.
@export_range(0.0, 1.0, 0.05) var differential_lock: float = 0.45

@export_group("Nitrous")
## Off: the owner had nitro removed from the game. Tick this to bring it back (N, or B
## on a gamepad).
@export var has_nitrous: bool = false
@export_range(1.0, 2.0, 0.05) var nitrous_torque: float = 1.35
## Seconds in a full bottle, and seconds to fill it again.
@export_range(0.5, 20.0, 0.5, "suffix:s") var nitrous_time: float = 4.0
@export_range(1.0, 120.0, 1.0, "suffix:s") var nitrous_refill: float = 25.0

const RPM_TO_RADIANS: float = TAU / 60.0
## The clutch slips below these revs, so the car can set off.
const LAUNCH_REVS: float = 0.42
## Torque at a share of the way from idle to the redline. 1 = the peak of an ordinary engine.
## All are about 1 at 0.8, where an engine gives its engine_power.
const CURVES: Dictionary[Torque, Array] = {
	Torque.USUAL: [Vector2(0.0, 0.55), Vector2(0.25, 0.8), Vector2(0.55, 1.0), Vector2(0.8, 0.98), Vector2(1.0, 0.82)],
	Torque.LOW: [Vector2(0.0, 0.85), Vector2(0.2, 1.02), Vector2(0.45, 1.1), Vector2(0.8, 0.98), Vector2(1.0, 0.7)],
	Torque.HIGH: [Vector2(0.0, 0.42), Vector2(0.25, 0.65), Vector2(0.55, 0.9), Vector2(0.8, 0.98), Vector2(1.0, 0.92)],
	Torque.TURBO: [Vector2(0.0, 0.4), Vector2(0.2, 0.6), Vector2(0.38, 1.06), Vector2(0.8, 0.98), Vector2(1.0, 0.76)],
	Torque.ELECTRIC: [Vector2(0.0, 2.9), Vector2(0.3, 2.7), Vector2(0.5, 1.65), Vector2(0.8, 0.98), Vector2(1.0, 0.8)],
}
const MOST_TORQUE: float = 3.0
## From the first gear to the last, the gears of a car with six reach this many times as far.
## Each gear more or less changes that by GEAR_SPREAD_STEP.
const GEAR_SPREAD: float = 3.2
const GEAR_SPREAD_STEP: float = 0.08
const TOP_GEAR: float = 0.97
## Higher = the low gears are further apart than the high ones.
const GEAR_BEND: float = 1.4
## The engine_inertia was chosen for an engine with this redline.
const USUAL_REDLINE: float = 8000.0
## How far above the top speed top gear reaches.
const TOP_GEAR_ROOM: float = 1.03
## The limited-slip differential's push for each rad/s of difference.
const LOCK_STIFFNESS: float = 45.0
const LOCK_PRELOAD: float = 40.0

var rpm: float = 1000.0
## -1 = reverse, 0 = neutral, 1 = first gear.
var gear: int = 1
## 0 to 1: how far the accelerator is really open.
var throttle: float = 0.0
var is_shifting: bool = false
## True when the player changes gear. See GameSettings.manual_gears.
var is_manual: bool = false
var nitrous: float = 1.0
var nitrous_active: bool = false

var _shift_left: float = 0.0
var _peak_torque: float = 0.0
var _curve := Curve.new()


func _ready() -> void:
	_make_curve()


## Puts the engine and the gearbox of this car in.
func set_up(spec: CarSpec) -> void:
	drive = spec.drive
	idle_rpm = spec.idle_rpm
	redline_rpm = spec.redline_rpm
	torque = spec.torque
	shift_time = spec.shift_time
	if spec.gears != gear_ratios.size():
		gear_ratios = _make_gears(spec.gears)
	_make_curve()
	restart()


func is_electric() -> bool:
	return torque == Torque.ELECTRIC


func _make_curve() -> void:
	_curve.clear_points()
	_curve.max_value = MOST_TORQUE
	for point: Vector2 in CURVES[torque]:
		_curve.add_point(point)


## Ratios for a gearbox with this many gears.
func _make_gears(count: int) -> Array[float]:
	var ratios: Array[float] = []
	var spread := GEAR_SPREAD * (1.0 + (count - 6) * GEAR_SPREAD_STEP)
	for i in count:
		var left := 1.0 - i / (count - 1.0) if count > 1 else 0.0
		ratios.append(TOP_GEAR * pow(spread, pow(left, GEAR_BEND)))
	return ratios


## The clutch keeps the revs up here while the car sets off. An electric car has no clutch.
func _get_launch_revs() -> float:
	return 0.0 if is_electric() else LAUNCH_REVS


func restart() -> void:
	gear = 1
	rpm = idle_rpm
	_shift_left = 0.0
	is_shifting = false
	nitrous = 1.0
	nitrous_active = false


## What the instruments show. An electric car only has D, for driving.
func get_gear_name() -> String:
	if gear < 0:
		return "R"
	if car.held or gear == 0:
		return "N"
	return "D" if is_electric() else str(gear)


## From 0 at idle to 1 at the redline.
func get_revs() -> float:
	return clampf(inverse_lerp(idle_rpm, redline_rpm, rpm), 0.0, 1.0)


## Turns of the engine for one turn of a wheel. Negative in reverse.
func get_ratio(number: int = gear) -> float:
	if number == 0:
		return 0.0
	if number < 0:
		return -gear_ratios[0] * _get_final_drive()
	return gear_ratios[number - 1] * _get_final_drive()


func _get_final_drive() -> float:
	if final_drive > 0.0:
		return final_drive
	var wheel_speed := car.top_speed / 3.6 * TOP_GEAR_ROOM / _get_driven_radius()
	return redline_rpm * RPM_TO_RADIANS / wheel_speed / gear_ratios[-1]


func _get_driven_radius() -> float:
	return car.wheels[0].wheel_radius if drive == Drive.FRONT else car.wheels[2].wheel_radius


## Once each physics step: chooses the gear and works out the revs.
func update(delta: float, wanted_throttle: float, wants_reverse: bool) -> void:
	_peak_torque = car.engine_power * 2.0 * power_speed / 3.6 / (redline_rpm * 0.8 * RPM_TO_RADIANS)
	throttle = wanted_throttle
	var speed := car.get_forward_speed()
	_choose_gear(speed, wants_reverse)
	_shift_left = maxf(_shift_left - delta, 0.0)
	is_shifting = _shift_left > 0.0
	_update_nitrous(delta)

	# The revs follow the driven wheels. When setting off, the clutch slips.
	var wheels_rpm := absf(_get_driven_speed() * get_ratio()) / RPM_TO_RADIANS
	var launch := lerpf(idle_rpm, maxf(redline_rpm * _get_launch_revs(), idle_rpm), throttle)
	var wanted := clampf(maxf(wheels_rpm, launch), idle_rpm, redline_rpm)
	# While changing gear, the engine is already brought to the revs of the new gear.
	rpm = lerpf(rpm, wanted, 1.0 - exp(-delta * (32.0 if is_shifting else 22.0)))


## Torque at the wheels, before the differential shares it out. wheel_speed is in
## radians per second.
func get_wheel_torque(wheel_speed: float) -> float:
	if is_shifting or gear == 0 or car.held:
		return 0.0
	var ratio := get_ratio()
	var revs := absf(wheel_speed * ratio) / RPM_TO_RADIANS
	var share := clampf(inverse_lerp(idle_rpm, redline_rpm, revs), 0.0, 1.0)
	var launch := _get_launch_revs() * throttle
	var push := _curve.sample_baked(maxf(share, launch)) * throttle
	# The rev limiter.
	push *= clampf((1.0 - revs / redline_rpm) / 0.02, 0.0, 1.0)
	if gear < 0:
		push *= clampf((1.0 - absf(wheel_speed) * _get_driven_radius() * 3.6 / car.top_reverse_speed) / 0.1, 0.0, 1.0) * 0.6
	if nitrous_active:
		push *= nitrous_torque
	# Engine braking fades away as the car stops.
	var drag := engine_braking * (1.0 - throttle) * lerpf(0.4, 1.0, share) * clampf(revs / idle_rpm, 0.0, 1.0)
	var turning := signf(wheel_speed * ratio)
	return (push - drag * turning) * _peak_torque * ratio


## How heavy the engine feels to the driven wheels together.
func get_inertia() -> float:
	if is_shifting or gear == 0:
		return 0.0
	var ratio := get_ratio() * USUAL_REDLINE / redline_rpm
	return minf(engine_inertia * ratio * ratio, 12.0)


## The share of the torque that goes to the front wheels.
func get_front_share() -> float:
	match drive:
		Drive.FRONT:
			return 1.0
		Drive.ALL:
			return front_share
	return 0.0


## Torque that moves from the faster wheel of an axle to the slower one.
func get_lock_torque(difference: float, axle_torque: float) -> float:
	var most := LOCK_PRELOAD + absf(axle_torque) * differential_lock * 0.5
	return clampf(difference * LOCK_STIFFNESS, -most, most)


func shift_up() -> void:
	if gear >= 1 and gear < gear_ratios.size() and not is_shifting:
		_shift_to(gear + 1)


## Refuses when the lower gear would push the revs past the redline.
func shift_down() -> void:
	if gear > 1 and not is_shifting and _get_revs_in(gear - 1, car.get_forward_speed()) < 1.02:
		_shift_to(gear - 1)


func _shift_to(number: int) -> void:
	gear = number
	_shift_left = shift_time
	is_shifting = true
	shifted.emit(number)


func _choose_gear(speed: float, wants_reverse: bool) -> void:
	if wants_reverse:
		gear = -1
		return
	if gear < 1:
		gear = 1
	if is_shifting or car.held:
		return
	if is_manual:
		return
	# Speed over the ground, not of the wheels, so wheelspin doesn't change the gear.
	if gear < gear_ratios.size() and _get_revs_in(gear, speed) > shift_up_at:
		# In a drift the engine stays in its gear and holds the slide.
		if not car.handling.is_drifting:
			_shift_to(gear + 1)
	elif gear > 1 and _get_revs_in(gear - 1, speed) < shift_down_at:
		_shift_to(gear - 1)


## Share of the redline in this gear at this speed.
func _get_revs_in(number: int, speed: float) -> float:
	return absf(speed) / _get_driven_radius() * get_ratio(number) / RPM_TO_RADIANS / redline_rpm


func _get_driven_speed() -> float:
	var front := (car.wheels[0].spin_speed + car.wheels[1].spin_speed) / 2.0
	var rear := (car.wheels[2].spin_speed + car.wheels[3].spin_speed) / 2.0
	return lerpf(rear, front, get_front_share())


func _update_nitrous(delta: float) -> void:
	nitrous_active = has_nitrous and car.nitrous_input and throttle > 0.5 and nitrous > 0.0 \
			and not car.held and not car.has_finished
	if nitrous_active:
		nitrous = maxf(nitrous - delta / nitrous_time, 0.0)
	elif not car.nitrous_input:
		nitrous = minf(nitrous + delta / nitrous_refill, 1.0)
