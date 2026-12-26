class_name CarDynamics
extends Node
## The physics of the car: suspension, weight moving about, tyres, brakes and air. Car
## calls it once every physics step (60 times a second). It then calculates several
## smaller steps, because tyres react faster than that, and gives the car the total push.
## It always uses the same step sizes, so the same driving gives the same result.

@export var car: Car

@export_group("Suspension")
## Stiffness of each spring. Higher = less lean, but bumpier.
@export_range(10000.0, 200000.0, 1000.0, "suffix:N/m") var front_spring: float = 44000.0
@export_range(10000.0, 200000.0, 1000.0, "suffix:N/m") var rear_spring: float = 48000.0
## Dampers stop the car from bouncing. The first is for the wheel moving up, and the
## second for it moving down again.
@export_range(500.0, 15000.0, 100.0, "suffix:N·s/m") var damper_up: float = 3000.0
@export_range(500.0, 15000.0, 100.0, "suffix:N·s/m") var damper_down: float = 4600.0
## Bars that connect the left and right wheels, so the car leans less in corners.
@export_range(0.0, 100000.0, 1000.0, "suffix:N/m") var front_roll_bar: float = 15000.0
@export_range(0.0, 100000.0, 1000.0, "suffix:N/m") var rear_roll_bar: float = 9000.0
## How far a wheel can move up before it reaches the bump stop.
@export_range(0.03, 0.3, 0.01, "suffix:m") var bump_travel: float = 0.09

@export_group("Tyres")
## How softly the tyres roll over edges and joins in the road. 0 = hard as steel.
@export_range(0.0, 0.95, 0.05) var tyre_softness: float = 0.7
## The most an edge can push a wheel up in one physics step.
@export_range(0.002, 0.1, 0.001, "suffix:m") var biggest_step: float = 0.012
## Peak grip = the car's front_grip and rear_grip times this. 1.5 is a racing tyre.
@export_range(0.2, 1.5, 0.01) var grip_scale: float = 0.8
## The slip ratio with the most grip when speeding up and braking.
@export_range(0.03, 0.4, 0.01) var peak_slip_ratio: float = 0.11
## The angle with the most grip in corners.
@export_range(2.0, 20.0, 0.5, "suffix:°") var peak_slip_angle: float = 7.0
## How suddenly a sliding tyre loses grip. 1 = not at all.
@export_range(1.0, 1.9, 0.05) var grip_falloff: float = 1.3
## How much grip a tyre loses when it carries twice its usual load.
@export_range(0.0, 0.4, 0.01) var load_sensitivity: float = 0.08
@export_range(0.3, 5.0, 0.1) var wheel_inertia: float = 1.3
@export_range(0.0, 0.1, 0.001) var rolling_resistance: float = 0.013

@export_group("Cornering")
## Makes corners tighter than real tyres can, like in arcade racing games. 1 = real.
@export_range(1.0, 2.5, 0.05) var corner_help: float = 1.8
## The same at 300 km/h. Lower = calmer when very fast.
@export_range(1.0, 2.5, 0.05) var corner_help_fast: float = 1.35

@export_group("Surfaces")
@export_range(0.1, 1.2, 0.05) var wet_grip: float = 0.78
@export_range(0.1, 1.2, 0.05) var kerb_grip: float = 0.92
## Height of the ripples on kerbs, and of the bumps on grass and gravel.
@export_range(0.0, 0.05, 0.001, "suffix:m") var kerb_bump: float = 0.007
@export_range(0.0, 0.05, 0.001, "suffix:m") var dirt_bump: float = 0.012

@export_group("Brakes")
## Turning force on each front wheel = the car's brake_strength times this.
@export_range(5.0, 150.0, 1.0) var brake_torque: float = 80.0
## Brakes like those of a Formula 1 car, which the air presses onto the road: this many times
## stronger than the tyres alone, when almost standing. 1 = an ordinary car.
@export_range(1.0, 4.0, 0.05) var brake_help: float = 1.2
## The same from 250 km/h. So the brakes bite hardest when fast, and ease off as the car slows.
@export_range(1.0, 4.0, 0.05) var brake_help_fast: float = 1.75
## The share of the braking that the front wheels do.
@export_range(0.3, 0.9, 0.01) var brake_balance: float = 0.6
## The same with full steering. Higher = the back of the car stays calmer when braking in
## a corner.
@export_range(0.3, 0.95, 0.01) var corner_brake_balance: float = 0.87
@export_range(0.0, 10000.0, 100.0, "suffix:N·m") var handbrake_torque: float = 3500.0
## Stops the wheels from locking.
@export var has_abs: bool = true
## How much ABS lets the tyres slip. 1 = where they grip the most. Lower = the car steers
## better while braking.
@export_range(0.4, 1.2, 0.05) var abs_slip: float = 0.85

@export_group("Air")
## Air resistance: newtons for each (m/s)².
@export_range(0.0, 3.0, 0.01) var drag: float = 0.46
## Push towards the road: newtons for each (m/s)².
@export_range(0.0, 5.0, 0.05) var front_downforce: float = 0.55
@export_range(0.0, 5.0, 0.05) var rear_downforce: float = 0.8

## Calculations in each physics step.
const STEPS: int = 3
const GRAVITY: float = 9.8
## Below this speed (m/s), slip is measured as if the car went this fast. Otherwise a
## parked car would have endless slip.
const SLOWEST: float = 3.0
## From this speed, in km/h, the brakes are at their strongest.
const BRAKE_HELP_SPEED: float = 250.0
## The brake_strength of an ordinary car.
const USUAL_BRAKES: float = 60.0
## Bump stops are this many times stiffer than the springs.
const BUMP_STOP: float = 4.0
## The furthest a wheel you see moves up into the car, in metres.
const MOST_SEEN_LIFT: float = 0.25
## Closer to the camera than this, the wheels you see follow the road exactly, in metres.
const CLOSE: float = 35.0
## The most one wheel can carry, compared with the weight of the car.
const MOST_LOAD: float = 1.6

## Speeding up and cornering in m/s², for anything that wants to show it.
var acceleration: Vector3 = Vector3.ZERO
## True while ABS or traction control is working.
var abs_active: bool = false
var traction_active: bool = false

var _droop: PackedFloat32Array = [0.0, 0.0]
var _static_load: PackedFloat32Array = [3000.0, 3000.0]
var _middle: Vector3
var _is_ready: bool = false


## Works out how the weight is shared, which decides how far the springs are pressed in.
func _set_up() -> void:
	_middle = car.center_of_mass
	var front := car.wheels[0].home.z
	var rear := car.wheels[2].home.z
	var front_part := (_middle.z - rear) / (front - rear)
	_static_load[0] = car.mass * GRAVITY * front_part / 2.0
	_static_load[1] = car.mass * GRAVITY * (1.0 - front_part) / 2.0
	_droop[0] = _static_load[0] / front_spring
	_droop[1] = _static_load[1] / rear_spring
	_is_ready = true


## The sideways push the tyres can give at this speed, in m/s².
func get_corner_grip(speed: float) -> float:
	var push := GRAVITY + (front_downforce + rear_downforce) * speed * speed / car.mass
	return car.front_grip * grip_scale * push * 0.95 * get_corner_help(speed)


## How much more the tyres push sideways than real ones.
func get_corner_help(speed: float) -> float:
	var fast := clampf(speed * 3.6 / 300.0, 0.0, 1.0)
	# Not at walking speed, so a parked car stands still.
	return lerpf(1.0, lerpf(corner_help, corner_help_fast, fast), smoothstep(2.0, 8.0, speed))


## How much harder the car brakes than its tyres alone could, at this speed in m/s.
func get_brake_help(speed: float) -> float:
	var help := lerpf(brake_help, brake_help_fast, clampf(speed * 3.6 / BRAKE_HELP_SPEED, 0.0, 1.0))
	return 1.0 + (help - 1.0) * car.brake_strength / USUAL_BRAKES


func update(delta: float) -> void:
	if not _is_ready:
		_set_up()
	var wheels := car.wheels
	var basis := car.global_basis
	var up := basis.y
	var com := car.global_transform * _middle
	var assists := car.handling
	var engine := car.powertrain

	for wheel in wheels:
		wheel.find_ground(car, _droop[0 if wheel.is_front else 1], tyre_softness, biggest_step)
	car.find_surfaces()
	for wheel in wheels:
		_feel_surface(wheel)

	# Everything that stays the same during the small steps.
	var arms: Array[Vector3] = []
	var forwards: Array[Vector3] = []
	var lefts: Array[Vector3] = []
	for wheel in wheels:
		var normal := wheel.get_contact_normal()
		var forward := basis.z.rotated(up, wheel.steering)
		forward = (forward - normal * forward.dot(normal)).normalized()
		arms.append((wheel.get_contact_point() if wheel.is_in_contact()
				else car.global_transform * (wheel.home + Vector3.DOWN * wheel.wheel_radius)) - com)
		forwards.append(forward)
		lefts.append(normal.cross(forward))
	var brake := _get_brake_torques()
	var slip_limit := assists.get_wheelspin_limit()
	var inertia := car.inertia
	var velocity := car.linear_velocity
	var turning := car.angular_velocity
	var assist_torque := assists.get_torque(delta)
	var drift_push := car.easy_drift.get_force()
	var total := Vector3.ZERO
	var total_torque := Vector3.ZERO
	var step := delta / STEPS
	var tan_peak := tan(deg_to_rad(peak_slip_angle))
	abs_active = false
	traction_active = false
	var front_share := engine.get_front_share()
	var engine_inertia := engine.get_inertia()
	# Worked out once here, because the loop below runs twelve times for every car.
	var touches: Array[bool] = []
	var normals: Array[Vector3] = []
	var grips: PackedFloat32Array = []
	for i in 4:
		var wheel := wheels[i]
		touches.append(wheel.is_in_contact())
		normals.append(wheel.get_contact_normal())
		grips.append((car.front_grip if i < 2 else car.rear_grip) * grip_scale * wheel.surface_grip)
	# The B of the tyre curve. See TireCurve.
	var bend := tan(PI / (2.0 * grip_falloff))
	var to_body := basis.inverse()
	var mass := car.mass
	var slides_rear := car.is_handbrake_on()
	var extra_side := get_corner_help(velocity.length()) - 1.0
	var extra_brake := (get_brake_help(velocity.length()) - 1.0) * car.get_braking()
	var abs_limit := peak_slip_ratio * abs_slip
	var axles := basis.z * (wheels[0].home.z - _middle.z)
	var rear_axles := basis.z * (wheels[2].home.z - _middle.z)
	var air_turn := axles.cross(-up * front_downforce) + rear_axles.cross(-up * rear_downforce)

	for n in STEPS:
		var speed := velocity.dot(basis.z)
		var pressure := speed * speed
		var force := drift_push - velocity * velocity.length() * drag \
				- up * (front_downforce + rear_downforce) * pressure
		# Downforce pushes on each axle, so it also tilts the car a little.
		var torque := assist_torque + air_turn * pressure
		var loads := _get_loads(velocity, turning, arms, normals, touches, step)
		var front_speed := (wheels[0].spin_speed + wheels[1].spin_speed) / 2.0
		var rear_speed := (wheels[2].spin_speed + wheels[3].spin_speed) / 2.0
		var drive := engine.get_wheel_torque(lerpf(rear_speed, front_speed, front_share))

		for i in 4:
			var wheel := wheels[i]
			var share := (front_share if i < 2 else 1.0 - front_share) / 2.0
			var axle_drive := drive * share * 2.0
			var other := wheels[i ^ 1]
			var push := drive * share
			if share > 0.0:
				push += engine.get_lock_torque(other.spin_speed - wheel.spin_speed, axle_drive)
			var heavy := wheel_inertia + engine_inertia * share
			var radius := wheel.wheel_radius
			var stiffness := 0.0
			var brakes := brake[i]
			wheel.load_force = loads[i]
			if loads[i] > 0.0:
				var moving := velocity + turning.cross(arms[i])
				var ahead := moving.dot(forwards[i])
				var aside := moving.dot(lefts[i])
				var least := maxf(absf(ahead), SLOWEST)
				var ratio := (wheel.spin_speed * radius - ahead) / least
				# The friction circle: forward and sideways slip share the same grip.
				var x := ratio / peak_slip_ratio
				var y := -aside / least / tan_peak
				var slip := sqrt(x * x + y * y)
				var usual := _static_load[0 if i < 2 else 1]
				var peak := grips[i] * loads[i] \
						* TireCurve.get_load_factor(loads[i], usual, load_sensitivity)
				# Grip for each unit of slip. It is highest for a tyre that only rolls.
				var per_slip := peak * grip_falloff * bend
				if slip > 0.001:
					per_slip = peak * sin(grip_falloff * atan(bend * slip)) / slip
				wheel.forward_force = x * per_slip
				wheel.side_force = y * per_slip
				var tire_force := forwards[i] * wheel.forward_force + lefts[i] * wheel.side_force
				tire_force += normals[i] * loads[i]
				# The help pushes at the middle of the car, so it doesn't make it lean.
				force += tire_force + lefts[i] * wheel.side_force * extra_side
				if wheel.forward_force * ahead < 0.0:
					force += forwards[i] * wheel.forward_force * extra_brake
				torque += arms[i].cross(tire_force)
				stiffness = per_slip / (peak_slip_ratio * least) * radius * radius

				if has_abs and brakes > 0.0 and not (i >= 2 and slides_rear) \
						and ratio * signf(ahead) < -abs_limit and absf(ahead) > 2.0:
					brakes *= clampf(2.0 - absf(ratio) / abs_limit, 0.0, 1.0)
					abs_active = true
				if push * ahead > 0.0 and absf(ratio) > slip_limit:
					push *= clampf(2.0 - absf(ratio) / slip_limit, 0.0, 1.0)
					traction_active = true
				brakes += loads[i] * rolling_resistance * radius
				if n == STEPS - 1:
					# For the sounds, the smoke and the wheels you see.
					wheel.slip_ratio = ratio
					wheel.slip_angle = atan2(-aside, least)
					wheel.slip = slip
			else:
				# A wheel that lifts in a corner mustn't spin up, or it squeals when it lands.
				if touches.count(true) >= 2 and push * speed > 0.0 and absf(wheel.spin_speed * radius) \
						> absf(speed) + slip_limit * maxf(absf(speed), SLOWEST):
					push = 0.0
				wheel.slip = 0.0
				wheel.forward_force = 0.0
				wheel.side_force = 0.0

			# The tyre's push changes with the wheel's own speed. Including that keeps the
			# calculation steady, even though the tyre is very stiff.
			var weight := heavy + step * stiffness
			wheel.spin_speed += step * (push - wheel.forward_force * radius) / weight
			wheel.spin_speed = move_toward(wheel.spin_speed, 0.0, step * brakes / weight)

		total += force * step
		total_torque += torque * step
		velocity += (force / mass + Vector3.DOWN * GRAVITY) * step
		turning += basis * (to_body * torque / inertia) * step

	acceleration = to_body * total / mass / delta
	car.apply_central_impulse(total)
	car.apply_torque_impulse(total_torque)
	# Where the car will be at the end of this step.
	var next := Transform3D(basis, com + velocity * delta - basis * _middle)
	if turning.length() > 0.001:
		next.basis = basis.rotated(turning.normalized(), turning.length() * delta)
		next.origin = com + velocity * delta - next.basis * _middle
	_move_wheels(delta, next)


## Springs, dampers, roll bars and bump stops: the push of the ground on each tyre.
func _get_loads(velocity: Vector3, turning: Vector3, arms: Array[Vector3],
		normals: Array[Vector3], touches: Array[bool], step: float) -> PackedFloat32Array:
	var wheels := car.wheels
	var loads: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
	for i in 4:
		if not touches[i]:
			continue
		var wheel := wheels[i]
		var rising := -(velocity + turning.cross(arms[i])).dot(normals[i])
		wheel.lift += rising * step
		var spring := front_spring if i < 2 else rear_spring
		var bar := front_roll_bar if i < 2 else rear_roll_bar
		var push := spring * (wheel.lift + _droop[0 if i < 2 else 1])
		push += rising * (damper_up if rising > 0.0 else damper_down)
		push += bar * (wheel.lift - wheels[i ^ 1].lift)
		push += spring * BUMP_STOP * maxf(wheel.lift - bump_travel, 0.0)
		loads[i] = clampf(push, 0.0, car.mass * GRAVITY * MOST_LOAD)
	return loads


func _get_brake_torques() -> PackedFloat32Array:
	var pedal := car.get_braking() * car.brake_strength * brake_torque
	var balance := lerpf(brake_balance, corner_brake_balance, absf(car.handling.get_steering()))
	var front := pedal * balance / 0.6
	var rear := pedal * (1.0 - balance) / 0.6
	if car.is_handbrake_on():
		rear = maxf(rear, handbrake_torque)
		if car.held:
			front = handbrake_torque
	return [front, front, rear, rear]


## Grip and bumps of what is under a wheel.
func _feel_surface(wheel: CarWheel) -> void:
	if not wheel.is_in_contact():
		return
	var spot := wheel.get_contact_point()
	var moving := clampf(car.linear_velocity.length() / 10.0, 0.0, 1.0)
	match wheel.surface:
		CarWheel.Surface.WET:
			wheel.surface_grip = wet_grip * car.puddle_grip
		CarWheel.Surface.KERB:
			wheel.surface_grip = kerb_grip
			wheel.lift += sin((spot.x + spot.z) * 7.0) * kerb_bump * moving
		CarWheel.Surface.DIRT:
			wheel.surface_grip = car.grass_grip
			wheel.lift += sin(spot.x * 2.3 + sin(spot.z * 1.7) * 2.0) * dirt_bump * moving
		_:
			wheel.surface_grip = 1.0


## Shows the wheels where the suspension holds them.
func _move_wheels(delta: float, next: Transform3D) -> void:
	var camera := get_viewport().get_camera_3d()
	# Further away nobody can see whether a wheel stands exactly on the road.
	var is_close := camera == null or camera.global_position.distance_to(next.origin) < CLOSE
	for wheel in car.wheels:
		var droop := _droop[0 if wheel.is_front else 1]
		var height := clampf(wheel.find_seen_lift(car, next) if is_close else wheel.lift, -droop, MOST_SEEN_LIFT)
		# A wheel in the air drops down in a moment, not at once.
		var now := wheel.position.y - wheel.home.y
		wheel.position.y = wheel.home.y + (height if height > now else move_toward(now, height, delta * 2.0))
		wheel.spin_angle = fposmod(wheel.spin_angle + wheel.spin_speed * delta, TAU)
