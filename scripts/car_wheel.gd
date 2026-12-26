class_name CarWheel
extends Node3D
## One wheel: it looks for the ground with a ray, and holds everything about its
## suspension and tyre. CarDynamics does the calculations. The car's model, the smoke,
## the tyre marks and the sounds read the results from here.

enum Surface { ASPHALT, WET, KERB, DIRT, AIR }

@export var is_front: bool = false
@export var is_left: bool = false
@export_range(0.2, 0.6, 0.001, "suffix:m") var wheel_radius: float = 0.34

## The ray starts this far above the middle of the wheel.
const ROOM_ABOVE: float = 0.3
## The most a soft tyre can be pressed into the road, in metres.
const DEEPEST: float = 0.16

## The angle of the wheel, in radians. Positive = left.
var steering: float = 0.0
## How fast it turns, in radians per second. Positive = forwards.
var spin_speed: float = 0.0
## How far it has turned, for the model.
var spin_angle: float = 0.0
## How far it is pushed up into the car, in metres. 0 = standing still on a flat road.
var lift: float = 0.0
## Push of the ground on the tyre, in newtons (Fz).
var load_force: float = 0.0
## Forward and sideways grip used now, in newtons.
var forward_force: float = 0.0
var side_force: float = 0.0
## Slip ratio: 0 = rolling, -1 = locked, above 0 = spinning.
var slip_ratio: float = 0.0
## The angle between where the tyre points and where it goes, in radians.
var slip_angle: float = 0.0
## Both together. 1 = the most grip, more = sliding.
var slip: float = 0.0
var surface: Surface = Surface.AIR
## How many times the usual grip this surface gives.
var surface_grip: float = 1.0

## The middle of the wheel when the car stands still.
var home: Vector3
var _touches: bool = false
var _point: Vector3
var _normal: Vector3 = Vector3.UP
var _ground: Object
## Used again and again, because making new ones takes time.
var _ray := PhysicsRayQueryParameters3D.new()


## Call this after moving the wheel or changing its size.
func set_home(middle: Vector3, radius: float) -> void:
	home = middle
	wheel_radius = radius
	position = middle


func is_in_contact() -> bool:
	return _touches


func get_contact_point() -> Vector3:
	return _point


func get_contact_normal() -> Vector3:
	return _normal


func get_contact_body() -> Object:
	return _ground


## Looks for the ground. droop is how far the wheel can hang down.
##
## Track models are made of flat pieces with hard edges. A real tyre is soft and rolls
## over those, so a sudden change of height or slope is only followed bit by bit:
## smoothing is the share that is left out in each step. Hills are not affected, because
## lift already follows the slope of the road.
func find_ground(car: RigidBody3D, droop: float, smoothing: float, biggest_step: float) -> void:
	var was_touching := _touches
	var old_normal := _normal
	var up := car.global_basis.y
	var start := car.global_transform * (home + Vector3.UP * ROOM_ABOVE)
	var reach := ROOM_ABOVE + wheel_radius + droop
	var space := car.get_world_3d().direct_space_state
	var ignored: Array[RID] = [car.get_rid()]
	_ray.from = start
	_ray.to = start - up * reach
	_touches = false
	# Other cars and cones are pushed by the body, not driven over.
	for attempt in 3:
		_ray.exclude = ignored
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			break
		if hit.collider is RigidBody3D:
			ignored.append(hit.rid)
			continue
		_normal = hit.normal
		if _normal.dot(up) < 0.0:
			_normal = -_normal
		if _normal.dot(up) < 0.5:
			# A wall, not ground.
			break
		_touches = true
		_point = hit.position
		_ground = hit.collider
		var measured := wheel_radius + ROOM_ABOVE - start.distance_to(_point)
		if was_touching:
			var change := clampf((measured - lift) * (1.0 - smoothing), -biggest_step, biggest_step)
			# Never let the wheel sink deep into the road.
			lift = maxf(lift + change, measured - DEEPEST)
			_normal = old_normal.lerp(_normal, 1.0 - smoothing).normalized()
		else:
			lift = measured
		return
	lift = -droop
	surface = Surface.AIR


## How far the wheel you see has to move up to stand on the road, when the car is at this
## place. The soft tyre above feels bumps later, so with lift alone the wheel would sink in.
func find_seen_lift(car: RigidBody3D, place: Transform3D) -> float:
	if not _touches:
		return lift
	var start := place * (home + Vector3.UP * ROOM_ABOVE)
	_ray.from = start
	_ray.to = start - place.basis.y * (ROOM_ABOVE * 2.0 + wheel_radius)
	_ray.exclude = [car.get_rid()]
	var hit := car.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or hit.collider is RigidBody3D or absf(hit.normal.dot(place.basis.y)) < 0.5:
		return lift
	return maxf(lift, wheel_radius + ROOM_ABOVE - start.distance_to(hit.position))


func stop() -> void:
	steering = 0.0
	spin_speed = 0.0
	slip = 0.0
	slip_ratio = 0.0
	slip_angle = 0.0
	forward_force = 0.0
	side_force = 0.0
