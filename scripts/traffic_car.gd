class_name TrafficCar
extends RigidBody3D
## An ordinary car in the traffic. It is very light to run: instead of real driving
## physics, it glides along its lane. Just before another car hits it, it becomes a
## real, heavy object that can be pushed away. Traffic makes these and uses them again.

## Sideways push (m/s²) that ordinary drivers find comfortable in corners.
const CORNER_COMFORT: float = 5.0
const ACCELERATION: float = 2.2
const BRAKING: float = 6.0
## Slowing down harder than this turns on the brake lights, in m/s².
const LAMP_BRAKING: float = 1.2
## Room to the car in front when standing still, and seconds of room when driving.
const STANDING_ROOM: float = 4.0
const FOLLOW_TIME: float = 1.3
## How much the body leans, in radians for each m/s².
const LEAN: float = 0.009
const DIVE: float = 0.006
const MOST_TILT: float = 0.07
const WHEELBASE: float = 2.8
## Cars are also on this physics layer, so the look ahead sees only cars.
const CARS_LAYER: int = 2
## A car that would touch this one within this time makes it real, in seconds.
const WARNING_TIME: float = 0.08
## Seconds until it drives on, if the other car missed it after all.
const MISSED_TIME: float = 0.5

var track: Track
var along: float = 0.0
## Speed in m/s.
var speed: float = 0.0
## True after a crash. It then stays where it ended up until Traffic uses it again.
var is_wrecked: bool = false

var _target_speed: float = 0.0
var _side: float = 0.0
## How far from its place in the lane it is after a near miss. It steers back slowly.
var _off_lane: float = 0.0
var _wander_phase: float = 0.0
var _half_length: float = 2.4
var _loose_time: float = 0.0
var _brake_glow: float = 0.0
var _smooth_push: Vector2 = Vector2.ZERO
var _spin: float = 0.0
var _crash := CrashForces.new(self)
var _damage := CarDamage.new()
var _headlights := Headlights.new()
var _body := Node3D.new()
var _lamps: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
## The visible wheels, with their middle and radius.
var _wheels: Array[Node3D] = []
var _middles: Array[Vector3] = []
var _radii: Array[float] = []


## Builds the car once. After that, start() is enough.
func set_up(spec: CarSpec, new_track: Track) -> void:
	track = new_track
	mass = 1400.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 1 | CARS_LAYER
	contact_monitor = true
	max_contacts_reported = 8
	angular_damp = 1.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.35, 0.0)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.45
	body_entered.connect(_on_body_entered)
	add_to_group("traffic")

	var model := spec.model.instantiate() as Node3D
	add_child(_body)
	_body.add_child(model)
	_lamps = CarLook.improve(model, self)
	CarLook.add_shadow(self, spec.body_low, spec.body_high, spec.front_wheel, spec.rear_wheel)
	_own_paint(model)
	FarCar.add(_body, spec.model, _lamps)
	_damage.car = self
	add_child(_damage)
	_half_length = (spec.body_high.z - spec.body_low.z) / 2.0
	for corner: String in CarModel.CORNERS:
		var side := 1.0 if corner.ends_with("L") else -1.0
		var is_front := corner.begins_with("F")
		var middle := spec.front_wheel if is_front else spec.rear_wheel
		var radius := spec.front_radius if is_front else spec.rear_radius
		_wheels.append(model.find_child("Wheel" + corner, true, false) as Node3D)
		_middles.append(Vector3(middle.x * side, radius, middle.z))
		_radii.append(radius)
		var ball := SphereShape3D.new()
		ball.radius = radius
		_add_shape(ball, Vector3(middle.x * side * 0.85, radius, middle.z))
	var parts: Array[MeshInstance3D] = []
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not _wheels.any(func(wheel: Node3D) -> bool: return wheel == part or wheel.is_ancestor_of(part)):
			parts.append(part)
	_damage.add_parts(parts)
	add_child(_headlights)
	_headlights.set_up(_lamps, spec.headlight, spec.body_high.z, false)
	var box := BoxShape3D.new()
	box.size = Vector3(spec.body_high.x - spec.body_low.x, 0.75, _half_length * 2.0)
	_add_shape(box, Vector3(0.0, 0.7, (spec.body_high.z + spec.body_low.z) / 2.0))


## Puts the car on the road and lets it drive.
func start(new_along: float, side: float, target_speed: float, color: Color) -> void:
	along = new_along
	_side = side
	_target_speed = target_speed
	_wander_phase = randf() * TAU
	speed = minf(target_speed, _get_corner_speed(along))
	is_wrecked = false
	_loose_time = 0.0
	_off_lane = 0.0
	_smooth_push = Vector2.ZERO
	for paint in _paints:
		paint.set_shader_parameter("paint_color", color)
	_damage.restart()
	show()
	# A frozen car is swept to its new place, and would hit everything on the way with
	# enormous speed. A car that isn't frozen is simply put there.
	freeze = false
	_glide(0.0)
	# Tell the physics now, not later when the car is frozen again.
	force_update_transform()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not visible:
		return
	var old_speed := speed
	if not freeze:
		_crash.update(delta, Vector3.UP)
	if is_wrecked:
		speed = linear_velocity.dot(global_basis.z)
	elif not freeze:
		_wait_for_hit(delta)
	else:
		_choose_speed(delta)
		_glide(delta)
		if _is_about_to_be_hit():
			_let_go()
	_animate((speed - old_speed) / delta, delta)


## Follows the lane, with the road's height and slope under it.
func _glide(delta: float) -> void:
	along = fposmod(along + speed * delta, track.get_lap_length())
	_off_lane = move_toward(_off_lane, 0.0, 0.8 * delta)
	var side := _get_lane_side() + _off_lane
	var spot := track.get_spot(along, side)
	var forward := (track.get_spot(along + 3.0, side) - spot).normalized()
	var up := Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 2.0)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.8 and not hit.collider is RigidBody3D:
		spot = hit.position
		up = hit.normal
	# Slopes in the model have edges. Pass over them smoothly.
	up = global_basis.y.lerp(up, 0.2).normalized() if delta > 0.0 else up
	var left := up.cross(forward).normalized()
	global_transform = Transform3D(Basis(left, up, left.cross(up)), spot)


## Nobody drives exactly in the middle of the lane.
func _get_lane_side() -> float:
	return _side + sin(along * 0.021 + _wander_phase) * 0.22


## Slows down in time for corners and for whatever is in front.
func _choose_speed(delta: float) -> void:
	var wanted := _target_speed
	for ahead: float in [0.0, 12.0, 25.0]:
		var there := _get_corner_speed(along + ahead)
		wanted = minf(wanted, sqrt(there * there + BRAKING * ahead))
	var reach := STANDING_ROOM + speed * FOLLOW_TIME * 1.6
	var nose := global_transform * Vector3(0.0, 0.6, _half_length)
	var ray := PhysicsRayQueryParameters3D.create(nose, nose + global_basis.z * reach, CARS_LAYER)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var gap := nose.distance_to(hit.position)
		var other := hit.collider as RigidBody3D
		var their_speed := maxf(Traffic.get_velocity(other).dot(global_basis.z), 0.0)
		var room := STANDING_ROOM + their_speed * FOLLOW_TIME
		wanted = minf(wanted, maxf(their_speed + (gap - room) * 0.6, 0.0))
	var limit := ACCELERATION if wanted > speed else BRAKING
	# Eases towards the wanted speed, so it doesn't jerk.
	var change := clampf((wanted - speed) * 1.8, -limit, limit)
	speed = maxf(speed + change * delta, 0.0)


func _get_corner_speed(place: float) -> float:
	return sqrt(CORNER_COMFORT / maxf(track.get_bend(place), 0.0005))


## True when a racing car will touch this one in a moment.
func _is_about_to_be_hit() -> bool:
	for car: Car in get_tree().get_nodes_in_group("cars"):
		var offset := car.global_position - global_position
		if offset.length_squared() > 200.0:
			continue
		var place := global_basis.inverse() * offset
		var moving := global_basis.inverse() * (car.linear_velocity - get_glide_velocity())
		var soon := place + moving * WARNING_TIME
		if absf(soon.x) < 2.15 and absf(soon.z) < _half_length + 2.6 and absf(place.y) < 2.0:
			return true
	return false


func get_glide_velocity() -> Vector3:
	return global_basis.z * speed if freeze else linear_velocity


func _let_go() -> void:
	var velocity := global_basis.z * speed
	freeze = false
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_loose_time = 0.0
	_crash.reset()
	_crash.start_at(velocity)


## Real for a moment. If nothing hits it, it goes back to its lane.
func _wait_for_hit(delta: float) -> void:
	_loose_time += delta
	speed = linear_velocity.dot(global_basis.z)
	along = track.get_along(global_position)
	if _loose_time > MISSED_TIME and not _is_about_to_be_hit():
		_off_lane = track.get_side_offset(global_position, along) - _get_lane_side()
		freeze = true


func _on_body_entered(other: Node) -> void:
	if not freeze and other is RigidBody3D:
		is_wrecked = true


## Turns the wheels, leans the body and works the brake lights.
func _animate(acceleration: float, delta: float) -> void:
	var is_gliding := freeze
	var bend := track.get_signed_bend(along) if is_gliding else 0.0
	var push := Vector2(speed * speed * bend, acceleration) if is_gliding else Vector2.ZERO
	_smooth_push = _smooth_push.lerp(push, 1.0 - exp(-5.0 * delta))
	# Leans out of the corner, dives when braking and squats when speeding up.
	var roll := clampf(-_smooth_push.x * LEAN, -MOST_TILT, MOST_TILT)
	var dive := clampf(-_smooth_push.y * DIVE, -MOST_TILT, MOST_TILT)
	_body.rotation = Vector3(dive, 0.0, -roll)

	_spin = fposmod(_spin + speed / _radii[0] * delta, TAU)
	for i in _wheels.size():
		if _wheels[i] == null:
			continue
		var steer := atan(WHEELBASE * bend) if i < 2 else 0.0
		var turn := Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, _spin * _radii[0] / _radii[i])
		# The body leans, but the wheels stay on the road.
		_wheels[i].global_transform = global_transform * Transform3D(turn, _middles[i])

	var wanted := 1.0 if is_wrecked or acceleration < -LAMP_BRAKING else 0.0
	if wanted != _brake_glow:
		_brake_glow = move_toward(_brake_glow, wanted, delta / 0.1)
		CarLook.set_braking(_lamps, _brake_glow)


## Its own copy of the paint, so every car can have a different colour.
func _own_paint(model: Node3D) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var paint := part.get_active_material(surface) as ShaderMaterial
			if paint != null and paint.shader == CarLook.PAINT_SHADER:
				var own := paint.duplicate() as ShaderMaterial
				part.set_surface_override_material(surface, own)
				_paints.append(own)


func _add_shape(shape: Shape3D, place: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = place
	add_child(collision)
