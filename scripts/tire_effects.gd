class_name TireEffects
extends Node3D
## Works out how much each tyre slides, and shows it as smoke and black marks on
## the road. The tyre sound and the gamepad vibration use the same numbers. This
## is only for looks: it doesn't change how the car drives.

@export var car: Car

@export_group("Sliding")
## Tyres show and sound nothing below this slip. 1 is the most grip, so normal corners
## stay quiet. See TireCurve.
@export_range(1.0, 5.0, 0.1) var slide_start: float = 2.3
## This much slip gives the most sound, smoke and marks.
@export_range(1.5, 15.0, 0.5) var slide_full: float = 5.0
## The front tyres scrub when you steer too far, so they start later.
@export_range(1.0, 5.0, 0.1) var front_start: float = 2.8

@export_group("Marks")
## The oldest marks disappear when there are more pieces than this.
@export_range(50, 2000, 50) var most_marks: int = 500
@export_range(0.05, 0.5, 0.01, "suffix:m") var mark_width: float = 0.22
@export_range(0.0, 1.0, 0.05) var mark_darkness: float = 0.5

## Slower than this, the tyres are quiet, in m/s.
const SLOWEST: float = 1.0
## A sudden swing from left to right, or from right to left.
const FLICK_SLIDE: float = 0.45
## Wet tyres squeal and smoke less.
const WET_SLIDE: float = 0.4
## Marks are made of pieces this long, in metres.
const PIECE_LENGTH: float = 0.45
## A bigger gap than this means the car was moved, not driven.
const LONGEST_PIECE: float = 3.0
## Height of the marks above the road, so they don't flicker.
const MARK_HEIGHT: float = 0.02

## The most any tyre slides on the road, from 0 to 1.
var slide: float = 0.0
## How much of the car is on grass, from 0 to 1.
var on_grass: float = 0.0

var _wheels: Array[CarWheel] = []
var _marks: MultiMesh
var _next_mark: int = 0
## Where each wheel's last piece of mark ended. Empty when it isn't sliding.
var _last_spots: Array[PackedVector3Array] = [[], [], [], []]

@onready var _smoke: Array[GPUParticles3D] = [$SmokeLeft, $SmokeRight]
@onready var _marks_node: MultiMeshInstance3D = $Marks


func _ready() -> void:
	add_to_group("restartable")
	_wheels = [car.get_node("WheelFrontLeft"), car.get_node("WheelFrontRight"),
			car.get_node("WheelRearLeft"), car.get_node("WheelRearRight")]
	# Every car needs its own marks.
	_marks = _marks_node.multimesh.duplicate()
	_marks.instance_count = most_marks
	_marks_node.multimesh = _marks
	_marks_node.global_transform = Transform3D.IDENTITY
	restart()


func get_wheels() -> Array[CarWheel]:
	return _wheels


## Cleans the road.
func restart() -> void:
	for i in most_marks:
		_marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_next_mark = 0
	_last_spots = [[], [], [], []]
	for smoke in _smoke:
		smoke.emitting = false


func _physics_process(_delta: float) -> void:
	slide = 0.0
	on_grass = 0.0
	for i in _wheels.size():
		var wheel := _wheels[i]
		var amount := 0.0
		if wheel.is_in_contact():
			if car.track == null or car.track.is_wheel_on_road(wheel):
				amount = _get_slide(i)
			else:
				on_grass += 0.25
		slide = maxf(slide, amount)
		_leave_mark(i, amount)
		if i >= 2:
			var smoke := _smoke[i - 2]
			smoke.emitting = amount > 0.15
			if smoke.emitting:
				smoke.global_position = wheel.get_contact_point() + Vector3.UP * 0.1
				smoke.amount_ratio = amount


## How much a wheel slides, from 0 to 1.
func _get_slide(i: int) -> float:
	var wheel := _wheels[i]
	var moves := maxf(absf(car.get_forward_speed()), absf(wheel.spin_speed * wheel.wheel_radius))
	if moves < SLOWEST or car.held:
		return 0.0
	var is_rear := i >= 2
	var start := slide_start if is_rear else front_start
	var amount := clampf(inverse_lerp(start, slide_full, wheel.slip), 0.0, 1.0)
	if is_rear:
		amount = maxf(amount, car.handling.flick * FLICK_SLIDE)
	if wheel.surface == CarWheel.Surface.WET:
		amount *= WET_SLIDE
	return amount


func _leave_mark(i: int, amount: float) -> void:
	if amount <= 0.0:
		_last_spots[i] = []
		return
	var normal := _wheels[i].get_contact_normal()
	var spot := _wheels[i].get_contact_point() + normal * MARK_HEIGHT
	if _last_spots[i].is_empty():
		_last_spots[i] = [spot]
		return
	var piece := spot - _last_spots[i][0]
	var length := piece.length()
	if length < PIECE_LENGTH:
		return
	_last_spots[i] = [spot]
	if length > LONGEST_PIECE:
		return
	var along := piece / length
	var basis_here := Basis(normal.cross(along).normalized() * mark_width, normal, piece)
	_marks.set_instance_transform(_next_mark, Transform3D(basis_here, spot - piece / 2.0))
	_marks.set_instance_color(_next_mark, Color(0.0, 0.0, 0.0, amount * mark_darkness))
	_next_mark = (_next_mark + 1) % most_marks
