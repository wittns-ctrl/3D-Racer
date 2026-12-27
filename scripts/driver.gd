class_name Driver
extends Node3D
## The driver, as you see yourself from the driver's seat: gloved hands that hold the
## steering wheel, arms that follow them, and the body and legs. Cockpit adds it to the
## player's car. It is only for looks.

const MODEL: PackedScene = preload("res://assets/driver/driver.glb")
## These three are the same in tools/build_driver.py. The wrist is measured from the point
## where the right hand holds the rim.
const WRIST := Vector3(0.0325, -0.0411, 0.0972)
const FOREARM: float = 0.27
const UPPER_ARM: float = 0.31
## The shoulders, from the eyes. Left is +X.
const SHOULDER := Vector3(0.2, -0.24, -0.06)
## An arm never gets straighter than this share of its length.
const LONGEST_REACH: float = 0.93
## Where the elbows point: down, and a little outwards.
const ELBOW_WAY := Vector3(0.55, -1.0, -0.15)
## How far above the middle the hands hold the wheel, in degrees.
const HOLD_ANGLE: float = 8.0
## How far the hands are turned around the rim, so you see their backs, in degrees.
const GRIP_TWIST: float = -35.0
## The hands turn with the wheel up to the first angle. After that they let it slide
## through, and never get further than the second one.
const FIRM_GRIP: float = deg_to_rad(55.0)
const LAST_GRIP: float = deg_to_rad(90.0)
## From the outside of the rim to its middle, in metres.
const RIM_RADIUS: float = 0.0155
## The shape of the rim is measured in this many directions.
const RIM_STEPS: int = 48


class Arm:
	## 1 for the right arm, -1 for the left one.
	var side: float
	var skeleton: Skeleton3D
	var hand: int
	var lower: int
	var upper: int


var car: Car
var spec: CarSpec
var model: CarModel
var steering_wheel: Node3D

var _arms: Array[Arm] = []
## The steering wheel in the car when it isn't turned.
var _wheel_place: Transform3D
## For each direction from the middle of the wheel: how far away the rim is (x), and how
## much closer to the driver (y).
var _rim: PackedVector2Array = []


func set_up(new_car: Car, new_spec: CarSpec, new_wheel: Node3D) -> void:
	name = "Driver"
	car = new_car
	spec = new_spec
	model = car.get_node("Visuals") as CarModel
	steering_wheel = new_wheel


func _ready() -> void:
	var person := MODEL.instantiate()
	add_child(person)
	for part: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
		part.layers = CarLook.INSIDE_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The arms move far from where they were built, so Godot can't know their size.
		part.ignore_occlusion_culling = true
		part.extra_cull_margin = 2.0
	(person.find_child("Body", true, false) as Node3D).position = spec.cockpit_view
	for letter: String in ["R", "L"]:
		var arm := Arm.new()
		arm.side = 1.0 if letter == "R" else -1.0
		arm.skeleton = person.find_child("Arm" + letter, true, false).get_parent() as Skeleton3D
		arm.hand = arm.skeleton.find_bone("Hand" + letter)
		arm.lower = arm.skeleton.find_bone("Lower" + letter)
		arm.upper = arm.skeleton.find_bone("Upper" + letter)
		_arms.append(arm)
	var holder := steering_wheel.get_parent() as Node3D
	_wheel_place = car.global_transform.affine_inverse() * holder.global_transform \
			* Transform3D(model.get_straight(steering_wheel), steering_wheel.position)
	_measure_rim()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var wheel_angle := model.get_wheel_angle()
	var hand_angle := _get_hand_angle(wheel_angle)
	for arm in _arms:
		_move_arm(arm, hand_angle, wheel_angle)


## Follows the wheel, but slides over the rim when the wheel turns very far.
func _get_hand_angle(wheel_angle: float) -> float:
	var far := absf(wheel_angle)
	if far <= FIRM_GRIP:
		return wheel_angle
	var room := LAST_GRIP - FIRM_GRIP
	return signf(wheel_angle) * (FIRM_GRIP + room * (1.0 - exp(-(far - FIRM_GRIP) / room)))


func _move_arm(arm: Arm, hand_angle: float, wheel_angle: float) -> void:
	# In the plane of the wheel, 0 is to the right and the angles go up from there.
	var hold := deg_to_rad(HOLD_ANGLE)
	var angle := (hold if arm.side > 0.0 else PI - hold) + hand_angle
	var rim := _get_rim(angle - wheel_angle)
	var grip := Vector3(cos(angle) * rim.x, sin(angle) * rim.x, rim.y)
	var turned := Basis(Vector3.BACK, angle if arm.side > 0.0 else angle - PI)
	turned *= Basis(Vector3.UP, deg_to_rad(GRIP_TWIST) * arm.side)
	var hand := _wheel_place * Transform3D(turned, grip)
	var wrist_rest := WRIST * Vector3(arm.side, 1.0, 1.0)
	var wrist := hand * wrist_rest

	# The driver's right is the car's -X.
	var mirror := Vector3(-arm.side, 1.0, 1.0)
	var shoulder := spec.cockpit_view + SHOULDER * mirror
	var reach := wrist - shoulder
	var longest := (FOREARM + UPPER_ARM) * LONGEST_REACH
	if reach.length() > longest:
		# Leans forwards when the wheel is far away.
		shoulder = wrist - reach.normalized() * longest
		reach = wrist - shoulder
	var far := reach.length()
	var way := reach / far
	# Two sides and the distance give the triangle of shoulder, elbow and wrist.
	var along := (UPPER_ARM * UPPER_ARM - FOREARM * FOREARM + far * far) / (2.0 * far)
	var out := sqrt(maxf(UPPER_ARM * UPPER_ARM - along * along, 0.0))
	var bend := ELBOW_WAY * mirror
	bend = (bend - way * bend.dot(way)).normalized()
	var elbow := shoulder + way * along + bend * out

	var lower := _aim(elbow - wrist, hand.basis.x)
	var upper := _aim(shoulder - elbow, lower.x)
	var elbow_rest := wrist_rest + Vector3(0.0, 0.0, FOREARM)
	_pose(arm, arm.upper, Transform3D(upper, elbow - upper * elbow_rest))
	_pose(arm, arm.lower, Transform3D(lower, wrist - lower * wrist_rest))
	_pose(arm, arm.hand, hand)


## Z along the arm, and X as close as possible to that of the part before it.
func _aim(way: Vector3, x: Vector3) -> Basis:
	var z := way.normalized()
	var y := z.cross(x).normalized()
	return Basis(y.cross(z), y, z)


## Moves a bone from the place where it was built.
func _pose(arm: Arm, bone: int, move: Transform3D) -> void:
	arm.skeleton.set_bone_global_pose(bone, move * arm.skeleton.get_bone_global_rest(bone))


## Not every steering wheel is round, so this looks at the points of its model.
func _measure_rim() -> void:
	var far := PackedFloat32Array()
	var points: Array[PackedVector3Array] = []
	far.resize(RIM_STEPS)
	for i in RIM_STEPS:
		points.append(PackedVector3Array())
	var parts := steering_wheel.find_children("*", "MeshInstance3D", true, false)
	if steering_wheel is MeshInstance3D:
		parts.append(steering_wheel)
	for part: MeshInstance3D in parts:
		var place := steering_wheel.global_transform.affine_inverse() * part.global_transform
		for surface in part.mesh.get_surface_count():
			for corner: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var point := place * corner
				var step := posmod(roundi(atan2(point.y, point.x) / TAU * RIM_STEPS), RIM_STEPS)
				points[step].append(point)
				far[step] = maxf(far[step], Vector2(point.x, point.y).length())
	for i in RIM_STEPS:
		# Between two corners of a simple model there may be no points at all.
		var size := maxf(far[i], maxf(far[i - 1], far[(i + 1) % RIM_STEPS]) * 0.94)
		# The side that faces the driver, where the thumbs lie. Spokes and the back of the wheel are further away.
		var top := -INF
		for near: int in [i - 1, i, (i + 1) % RIM_STEPS]:
			for point in points[near]:
				if Vector2(point.x, point.y).length() > size - RIM_RADIUS * 2.0:
					top = maxf(top, point.z)
		if top == -INF:
			top = RIM_RADIUS
		_rim.append(Vector2(size - RIM_RADIUS, top - RIM_RADIUS))


func _get_rim(angle: float) -> Vector2:
	var step := fposmod(angle / TAU, 1.0) * RIM_STEPS
	var first := int(step) % RIM_STEPS
	return _rim[first].lerp(_rim[(first + 1) % RIM_STEPS], step - floorf(step))
