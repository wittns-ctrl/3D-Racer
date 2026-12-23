extends Node3D
## Makes the wheels of the car model follow the physics wheels.
## This is only for looks. It never changes how the car drives.

## Wheel groups inside the model, and the physics wheel each one follows.
const WHEELS: Dictionary[String, String] = {
	"LOD_A_TYRE_mm_tyre_37": "WheelFrontLeft",
	"LOD_A_TYRE_mm_tyre_003_0": "WheelFrontRight",
	"LOD_A_TYRE_mm_tyre_001_2": "WheelRearLeft",
	"LOD_A_TYRE_mm_tyre_002_1": "WheelRearRight",
}
## Brake calipers. They steer with the wheel but must not spin with it.
const CALIPERS: Array[String] = ["Object_90", "Object_7", "Object_17", "Object_12"]

const RED_PAINT: Material = preload("res://materials/car/paint.tres")


## One wheel: the physics part and the two visible parts that follow it.
class WheelVisual:
	var physics: VehicleWheel3D
	var mount_height: float
	var spinning: Node3D
	var caliper: Node3D


var _wheels: Array[WheelVisual] = []


func _ready() -> void:
	_apply_paint((get_parent() as Car).paint)
	for group_name in WHEELS:
		var group := find_child(group_name, true, false) as Node3D
		var physics := get_parent().get_node(WHEELS[group_name]) as VehicleWheel3D
		if group == null:
			push_error("Wheel '%s' is missing from the car model." % group_name)
			continue

		var wheel := WheelVisual.new()
		wheel.physics = physics
		wheel.mount_height = physics.position.y

		# Put both parts on the wheel's centre, so they turn around the axle.
		var centre := to_local(group.global_position)
		centre.x = physics.position.x
		wheel.spinning = _add_pivot(centre)
		wheel.caliper = _add_pivot(centre)
		for part in group.get_children():
			if String(part.name) in CALIPERS:
				part.reparent(wheel.caliper)
		group.reparent(wheel.spinning)
		_wheels.append(wheel)
	_follow_wheels()


## Swaps the red paint on every part of the body for another colour.
func _apply_paint(paint: Material) -> void:
	if paint == null:
		return
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(surface) == RED_PAINT:
				part.set_surface_override_material(surface, paint)


func _physics_process(_delta: float) -> void:
	_follow_wheels()


func _add_pivot(centre: Vector3) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = centre
	return pivot


func _follow_wheels() -> void:
	for wheel in _wheels:
		var physics := wheel.physics
		var centre := physics.position
		centre.y = wheel.mount_height - _get_true_suspension_length(wheel)
		# Go through global space, because this node is offset from the car.
		var car := get_parent() as Node3D
		var steer := Basis(Vector3.UP, physics.steering)
		# Godot mirrors its wheels front to back. Flip them back, or logos are reversed.
		var spin := physics.basis * Basis.FLIP_Z
		wheel.spinning.global_transform = car.global_transform * Transform3D(spin, centre)
		wheel.caliper.global_transform = car.global_transform * Transform3D(steer, centre)


## Godot measures the suspension from one wheel radius above the mount but
## doesn't allow for it, so its wheels look sunk into the ground. This undoes it.
func _get_true_suspension_length(wheel: WheelVisual) -> float:
	var reported := wheel.mount_height - wheel.physics.position.y
	var radius := wheel.physics.wheel_radius
	var reach := wheel.physics.wheel_rest_length + radius
	return (reported + radius) * (reach + radius) / reach - 2.0 * radius
