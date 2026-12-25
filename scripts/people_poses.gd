class_name PeoplePoses
## How the people beside the road move. It works every movement out once and stores it in a
## small picture, and shaders/people.gdshader reads that. So hundreds of people can move
## without any work for the processor.

## IDLE to PHONE stand, SIT and SIT_CLAP sit on a seat, and WALK is for the pavement.
enum Move { IDLE, CLAP, CHEER, WAVE, PHONE, SIT, SIT_CLAP, WALK }

## Pictures of each movement in one round.
const FRAMES: int = 32
const BONES: int = 14
## Seconds that one round of each movement takes.
const TIMES: Array[float] = [4.2, 0.55, 0.9, 1.1, 5.0, 5.0, 0.6, 1.05]

## The same as in tools/build_people.py. The right side is the mirror image.
const SPINE := Vector3(0, 1.02, -0.01)
const CHEST := Vector3(0, 1.22, -0.02)
const NECK := Vector3(0, 1.47, -0.015)
const SHOULDER := Vector3(0.18, 1.41, -0.02)
const ELBOW := Vector3(0.25, 1.13, -0.03)
const WRIST := Vector3(0.285, 0.885, 0.01)
const HIP := Vector3(0.09, 0.93, 0.0)
const KNEE := Vector3(0.1, 0.5, 0.01)
const ANKLE := Vector3(0.105, 0.09, -0.02)

static var _picture: ImageTexture


## Each row is one movement. A frame has three pixels (a 3 by 4 matrix) for every bone.
static func get_picture() -> ImageTexture:
	if _picture == null:
		var image := Image.create_empty(FRAMES * 3, BONES * Move.size(), false, Image.FORMAT_RGBAF)
		for move: int in Move.values():
			for frame in FRAMES:
				var bones := _pose(move, frame * TAU / FRAMES)
				for bone in BONES:
					var b := bones[bone]
					var row := move * BONES + bone
					image.set_pixel(frame * 3, row, Color(b.basis.x.x, b.basis.y.x, b.basis.z.x, b.origin.x))
					image.set_pixel(frame * 3 + 1, row, Color(b.basis.x.y, b.basis.y.y, b.basis.z.y, b.origin.y))
					image.set_pixel(frame * 3 + 2, row, Color(b.basis.x.z, b.basis.y.z, b.basis.z.z, b.origin.z))
		_picture = ImageTexture.create_from_image(image)
	return _picture


## Turns around a joint.
static func _turn(joint: Vector3, turn: Basis) -> Transform3D:
	return Transform3D(turn, joint - turn * joint)


static func _pitch(angle: float) -> Basis:
	return Basis(Vector3.RIGHT, angle)


## Where every bone is at this moment. t runs from 0 to TAU. In the order of build_people.py.
static func _pose(move: Move, t: float) -> Array[Transform3D]:
	var s := sin(t)
	var c := cos(t)
	var breath := sin(t) * 0.012
	var hips := Transform3D.IDENTITY
	var spine := _pitch(0.02 + breath)
	var chest := _pitch(breath)
	var head := Basis(Vector3.UP, 0.28 * s) * _pitch(0.05 * cos(t * 2.0))
	# Where the hands go. Left is +X. No target = the arm hangs down.
	var hands: Array[Vector3] = [Vector3(0.27, 0.87, 0.05), Vector3(-0.27, 0.87, 0.05)]
	var thighs: Array[float] = [0.0, 0.0]
	var shins: Array[float] = [0.0, 0.0]
	var sits := move == Move.SIT or move == Move.SIT_CLAP
	match move:
		Move.IDLE:
			hips = Transform3D(Basis(Vector3.BACK, 0.025 * s), Vector3(0.018 * s, 0, 0))
			# Arms folded in front.
			hands = [Vector3(-0.1, 1.17, 0.155), Vector3(0.09, 1.13, 0.175)]
		Move.CLAP, Move.SIT_CLAP:
			var gap := 0.035 + 0.075 * (0.5 + 0.5 * c)
			hands = [Vector3(gap, 1.27, 0.34), Vector3(-gap, 1.25, 0.34)]
			head = _pitch(0.03 * s)
		Move.CHEER:
			var jump := maxf(s, 0.0)
			hips = Transform3D(Basis.IDENTITY, Vector3(0, jump * 0.1 - maxf(-s, 0.0) * 0.05, 0))
			hands = [Vector3(0.3 + 0.05 * c, 1.86 + 0.07 * s, 0.1), Vector3(-0.3 - 0.05 * c, 1.88 + 0.07 * s, 0.1)]
			var bend := maxf(-s, 0.0) * 0.45
			thighs = [bend, bend]
			shins = [bend * 2.0, bend * 2.0]
			head = _pitch(-0.12)
		Move.WAVE:
			hands[0] = Vector3(0.33 + 0.17 * s, 1.86, 0.08)
			hips = Transform3D(Basis(Vector3.BACK, 0.03 * s), Vector3.ZERO)
			head = Basis(Vector3.UP, 0.1)
		Move.PHONE:
			var sway := Vector3(0.015 * s, 0.01 * c, 0)
			hands = [Vector3(0.05, 1.4, 0.36) + sway, Vector3(-0.05, 1.4, 0.36) + sway]
			head = Basis(Vector3.UP, 0.06 * s)
		Move.SIT:
			hands = [Vector3(0.11, 1.0, 0.31), Vector3(-0.11, 1.0, 0.32)]
		Move.WALK:
			thighs = [-0.42 * s + 0.08, 0.42 * s + 0.08]
			shins = [0.12 + 0.62 * maxf(c, 0.0) ** 1.5, 0.12 + 0.62 * maxf(-c, 0.0) ** 1.5]
			hips = Transform3D(Basis(Vector3.UP, 0.09 * s), Vector3(0, 0.022 * cos(t * 2.0) - 0.028, 0))
			spine = Basis(Vector3.UP, -0.16 * s) * _pitch(0.05)
			head = Basis(Vector3.UP, 0.07 * s)
			hands = [Vector3(0.26, 0.92, 0.04 + 0.2 * s), Vector3(-0.26, 0.92, 0.04 - 0.2 * s)]
	if sits:
		# The hips go down to a seat, 0.45 m above the feet.
		hips = Transform3D(_pitch(0.06), Vector3(0, -0.4, 0))
		thighs = [1.5, 1.5]
		shins = [1.5, 1.5]

	var bones: Array[Transform3D] = []
	bones.resize(BONES)
	bones[0] = _turn(HIP * Vector3(0, 1, 1), hips.basis)
	bones[0].origin += hips.origin
	bones[1] = bones[0] * _turn(SPINE, spine)
	bones[2] = bones[1] * _turn(CHEST, chest)
	bones[3] = bones[2] * _turn(NECK, head)
	for side in 2:
		var mirror := Vector3(1.0 if side == 0 else -1.0, 1, 1)
		var arm := _reach(bones[2], SHOULDER * mirror, ELBOW * mirror, WRIST * mirror, hands[side]
				+ (bones[2] * CHEST - CHEST if sits or move == Move.CHEER else Vector3.ZERO), mirror.x)
		bones[4 + side * 2] = arm[0]
		bones[5 + side * 2] = arm[1]
		var thigh := bones[0] * _turn(HIP * mirror, _pitch(-thighs[side]))
		var shin := thigh * _turn(KNEE * mirror, _pitch(shins[side]))
		bones[8 + side * 2] = thigh
		bones[9 + side * 2] = shin
		# The soles stay flat, except when the leg swings back.
		var tilt := thighs[side] - shins[side] + (0.35 * maxf(-thighs[side], 0.0) if move == Move.WALK else 0.0)
		bones[12 + side] = shin * _turn(ANKLE * mirror, _pitch(tilt))
	return bones


## Bends an arm so that the wrist gets to the target. Returns the upper and the lower arm.
static func _reach(chest: Transform3D, shoulder: Vector3, elbow: Vector3, wrist: Vector3,
		target: Vector3, side: float) -> Array[Transform3D]:
	var start := chest * shoulder
	var upper := shoulder.distance_to(elbow)
	var lower := elbow.distance_to(wrist)
	var way := target - start
	var far := clampf(way.length(), 0.15, (upper + lower) * 0.995)
	way = way.normalized()
	var along := (upper * upper + far * far - lower * lower) / (2.0 * far)
	var aside := sqrt(maxf(upper * upper - along * along, 0.0))
	# Elbows point down and outwards.
	var pole := Vector3(side * 0.6, -1.0, -0.3)
	pole = (pole - way * pole.dot(way)).normalized()
	var new_elbow := start + way * along + pole * aside
	var new_wrist := start + way * far
	return [
		_bone_to(shoulder, elbow, start, new_elbow),
		_bone_to(elbow, wrist, new_elbow, new_wrist),
	]


## Moves a bone from its place in the model to a new place.
static func _bone_to(a: Vector3, b: Vector3, new_a: Vector3, new_b: Vector3) -> Transform3D:
	var turn := Basis(Quaternion((b - a).normalized(), (new_b - new_a).normalized()))
	return Transform3D(turn, new_a - turn * a)
