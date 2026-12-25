class_name OpponentCar
extends Car
## A car driven by the computer. It has the same engine, brakes, grip and nitro as
## the player's car, but doesn't drift. It follows the racing line, brakes for corners, and steers
## round other cars.

@export_group("Opponent")
## 0, 1 or 2. Each rival drives a different car.
@export_range(0, 2, 1) var rival_number: int = 0
## How fast this driver is. 1 = very fast, 0.8 = easy to beat. The difficulty
## chosen in the main menu makes everyone a little faster or slower.
@export_range(0.5, 1.0, 0.01) var pace: float = 0.95
## Seconds before this driver reacts at the start.
@export_range(0.0, 2.0, 0.05, "suffix:s") var reaction_time: float = 0.3
## Sideways grip this driver trusts in corners. Too high and they slide off.
@export_range(2.0, 30.0, 0.5, "suffix:m/s²") var corner_grip: float = 19.0
## How hard this driver expects to brake. Lower = brakes earlier.
@export_range(2.0, 15.0, 0.5, "suffix:m/s²") var expected_braking: float = 9.0
## Seconds between boosts. The player gets nitro from drifts instead.
@export_range(2.0, 60.0, 0.5, "suffix:s") var nitro_pause: float = 9.0

const WHEELBASE: float = 2.75
const CAR_LENGTH: float = 4.7
## Cars closer together than this, side to side, would touch.
const TOUCHING_WIDTH: float = 2.2
## Room left between the middles of two cars when passing.
const PASSING_WIDTH: float = 2.9
## Room kept to a car alongside.
const SIDE_ROOM: float = 2.6
## A car this close behind, to one side, counts as alongside.
const BLIND_SPOT: float = 5.0
## Speed for squeezing round a stopped car, in m/s.
const CREEP_SPEED: float = 3.0
## How hard the road may drop away under the car, in m/s². Gravity is 9.8.
const CREST_GRIP: float = 4.5
## How quickly the car moves across the road to pass, in m/s.
const PASSING_SPEED: float = 4.5

var _line: RacingLine
## The fastest sensible speed at each slice of the track, in m/s.
var _speeds: PackedFloat32Array
var _racing: bool = false
var _waited: float = 0.0
## How far from the racing line the car is driving, to pass others.
var _dodge: float = 0.0
var _stuck_time: float = 0.0
var _reverse_left: float = 0.0
var _times_stuck: int = 0
## Counts down to the next boost.
var _nitro_wait: float = 0.0


func _enter_tree() -> void:
	spec = CarList.get_car(GameSettings.get_rival_car(rival_number))
	driver_name = spec.car_name
	super()
	# To be fair, every rival is as fast as the car the player chose.
	var player_spec := CarList.get_car(GameSettings.car)
	engine_power = player_spec.engine_power
	top_speed = player_spec.top_speed
	brake_strength = player_spec.brake_strength
	front_grip = player_spec.front_grip
	rear_grip = player_spec.rear_grip


func _ready() -> void:
	super()
	if track.rival_corner_grip > 0.0:
		corner_grip = track.rival_corner_grip
	if track.rival_braking > 0.0:
		expected_braking = track.rival_braking
	_line = track.get_racing_line()
	_plan_speeds()
	_get_ready()


func restart() -> void:
	super()
	_get_ready()


func _get_ready() -> void:
	_racing = false
	_waited = 0.0
	_stuck_time = 0.0
	_reverse_left = 0.0
	_times_stuck = 0
	_nitro_wait = nitro_pause * randf_range(0.3, 0.8)
	var along := track.get_along(global_position)
	_dodge = track.get_side_offset(global_position, along) - _line.get_offset(along)


## Works out how fast to go everywhere, slowing down in time for each corner.
func _plan_speeds() -> void:
	var count := _line.bends.size()
	var real_pace := pace + GameSettings.PACE_CHANGE[GameSettings.difficulty]
	_speeds.resize(count)
	var fastest := top_speed / 3.6 * handling.nitro_speed[ArcadeHandling.Nitro.NORMAL]
	for i in count:
		var corner_speed := sqrt(corner_grip / maxf(_line.bends[i], 0.0001))
		# Any faster over a hilltop, and the car would take off.
		var crest_speed := sqrt(CREST_GRIP / maxf(_line.crests[i], 0.0001))
		_speeds[i] = minf(minf(corner_speed, crest_speed), fastest) * real_pace
	# Go backwards from each corner. Twice, because the track is a loop.
	for n in range(count * 2 - 1, -1, -1):
		var next := _speeds[(n + 1) % count]
		var can_brake_from := sqrt(next * next + 2.0 * expected_braking * _line.slice_length)
		_speeds[n % count] = minf(_speeds[n % count], can_brake_from)


func _read_controls(delta: float) -> void:
	accelerate_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake_input = not _racing
	nitro_input = false
	if not _racing:
		_wait_for_start(delta)
		return

	var along := track.get_along(global_position)
	var speed := get_forward_speed()
	if _get_unstuck(along, speed, delta):
		return

	var slice := int(along / _line.slice_length) % _speeds.size()
	# Off the racing line the corners are tighter, so take them a little slower.
	var wanted_speed := _speeds[slice] * (1.0 - 0.02 * absf(_dodge))
	wanted_speed = minf(wanted_speed, _avoid_cars(along, speed, delta))

	_steer_towards_line(along, speed)
	if speed < wanted_speed:
		accelerate_input = clampf((wanted_speed - speed) / 1.5, 0.0, 1.0)
	elif speed > wanted_speed + 0.5:
		brake_input = clampf((speed - wanted_speed) / 3.0, 0.0, 1.0)
	_use_nitro(wanted_speed - speed, delta)
	# Holding the brake when stopped would make the car reverse.
	if brake_input > 0.0 and speed < STOPPED_SPEED * 2.0:
		brake_input = 0.0
		handbrake_input = true


## Boosts on straights, where there is speed to gain.
func _use_nitro(speed_to_gain: float, delta: float) -> void:
	_nitro_wait -= delta
	if _nitro_wait <= 0.0 and speed_to_gain > 6.0 and absf(steer_input) < 0.4:
		_nitro_wait = nitro_pause
		handling.nitro = 1.0
		nitro_input = true


func _wait_for_start(delta: float) -> void:
	if not held:
		_waited += delta
		_racing = _waited > reaction_time


## Aims at a point further along the road, like a real driver does.
func _steer_towards_line(along: float, speed: float) -> void:
	var look_ahead := 5.0 + maxf(speed, 0.0) * 0.35
	var offset := _line.get_offset(along + look_ahead) + _dodge
	var target := track.get_spot(along + look_ahead, _keep_on_road(offset))
	var local := to_local(target)
	var angle := atan(2.0 * WHEELBASE * local.x / maxf(local.length_squared(), 1.0))
	if local.z < 0.0:
		# Facing the wrong way: turn round.
		angle = signf(local.x) * PI
	steer_input = clampf(angle / get_max_steering_angle(), -1.0, 1.0)


## Moves aside for other cars. Returns the fastest safe speed behind them.
func _avoid_cars(along: float, speed: float, delta: float) -> float:
	var safe_speed := INF
	var lap := track.get_lap_length()
	var my_offset := track.get_side_offset(global_position, along)
	var wanted_dodge := 0.0
	var nearest := INF
	# How far to the left and right there is room, between cars alongside.
	var left_limit := -INF
	var right_limit := INF
	for other: Car in get_tree().get_nodes_in_group("cars"):
		if other == self or other.global_position.distance_to(global_position) > 100.0:
			continue
		var other_along := track.get_along(other.global_position)
		var ahead := wrapf(other_along - along, -lap / 2.0, lap / 2.0)
		var other_offset := track.get_side_offset(other.global_position, other_along)
		var other_speed := other.linear_velocity.dot(global_basis.z)
		var closing := speed - other_speed
		if ahead < -CAR_LENGTH - BLIND_SPOT or ahead > 9.0 + maxf(closing, 0.0) * 2.4:
			continue

		if ahead < CAR_LENGTH * 1.1:
			# Alongside: never move into it. A car straight behind can look
			# after itself.
			if other_offset - my_offset > TOUCHING_WIDTH * 0.7:
				right_limit = minf(right_limit, other_offset - SIDE_ROOM)
			elif my_offset - other_offset > TOUCHING_WIDTH * 0.7:
				left_limit = maxf(left_limit, other_offset + SIDE_ROOM)

		# In the way: slow down to the other car's speed before reaching it.
		if ahead > CAR_LENGTH * 0.7 and absf(my_offset - other_offset) < TOUCHING_WIDTH:
			var gap := maxf(ahead - CAR_LENGTH - 1.0, 0.0)
			var follow := maxf(other_speed, 0.0)
			var limit := sqrt(follow * follow + expected_braking * gap)
			# If the way round is free, roll slowly instead of stopping behind it.
			var planned := _line.get_offset(other_along) + _dodge
			if absf(planned - other_offset) >= TOUCHING_WIDTH:
				limit = maxf(limit, CREEP_SPEED)
			safe_speed = minf(safe_speed, limit)

		if ahead > CAR_LENGTH * 0.7 and ahead < nearest:
			nearest = ahead
			# Judge the room where the other car is, as the line moves from side to
			# side. Further back, there is still time to choose either side.
			var line_offset := _line.get_offset(other_along)
			var from := my_offset if ahead < CAR_LENGTH * 2.0 else line_offset
			wanted_dodge = _get_passing_offset(line_offset, from, other_offset) - line_offset

	var line_here := _line.get_offset(along + CAR_LENGTH)
	var wanted := line_here + wanted_dodge
	if left_limit > right_limit:
		# A car on both sides: stay in the middle of the gap.
		wanted = (left_limit + right_limit) / 2.0
	else:
		wanted = clampf(wanted, left_limit, right_limit)
	wanted_dodge = wanted - line_here
	_dodge = move_toward(_dodge, wanted_dodge, PASSING_SPEED * delta)
	return safe_speed


## Where to drive so there is room for a car at other_offset.
func _get_passing_offset(line_offset: float, my_offset: float, other_offset: float) -> float:
	if absf(line_offset - other_offset) >= PASSING_WIDTH \
			and signf(line_offset - other_offset) == signf(my_offset - other_offset):
		return line_offset
	var side := signf(my_offset - other_offset)
	if absf(my_offset - other_offset) < 1.0:
		# Straight behind: use the side with more room.
		side = -signf(other_offset) if other_offset != 0.0 else 1.0
	var beside := other_offset + side * PASSING_WIDTH
	if _keep_on_road(beside) != beside and absf(my_offset - other_offset) < TOUCHING_WIDTH:
		beside = other_offset - side * PASSING_WIDTH
	return _keep_on_road(beside)


func _keep_on_road(offset: float) -> float:
	var widest := track.road_width / 2.0 - 1.2
	return clampf(offset, -widest, widest)


## Backs out when the car can't move. If that doesn't help, or the car is on its
## roof, puts it back on the road. Returns true while it is dealing with this.
func _get_unstuck(along: float, speed: float, delta: float) -> bool:
	if _reverse_left > 0.0:
		_reverse_left -= delta
		brake_input = 1.0
		_steer_towards_line(along, speed)
		steer_input = -steer_input
		return true

	if speed > 3.0:
		_times_stuck = 0
	_stuck_time = _stuck_time + delta if absf(speed) < 1.0 else 0.0
	if _stuck_time < 2.0:
		return false

	if global_basis.y.y < 0.5 or _times_stuck >= 2:
		if is_clear(track.get_spot(along, 0.0), 7.0):
			put_on_road(along)
	else:
		_times_stuck += 1
		_reverse_left = 1.3
		_stuck_time = 0.0
	return true


func put_on_road(along: float) -> void:
	super(along)
	_dodge = -_line.get_offset(along)
	_stuck_time = 0.0
	_times_stuck = 0
