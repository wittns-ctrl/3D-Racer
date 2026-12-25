class_name Traffic
extends Node3D
## Keeps ordinary cars on the road round the player. A few cars are made at the start
## and used again and again: when one is far behind the player, it goes back on the road
## far ahead. So the cost stays the same, however long the race is.

@export var track: Track
@export var player: Car
@export var race: Race

@export_group("Cars")
## Cars in the traffic. Short tracks use fewer.
@export_range(0, 20, 1) var amount: int = 6
## The cars to choose from. Simple models keep the game fast.
@export var models: Array[CarSpec] = []
@export var colors: Array[Color] = [
	Color(0.75, 0.76, 0.78), Color(0.03, 0.03, 0.035), Color(0.2, 0.21, 0.23),
	Color(0.02, 0.06, 0.2), Color(0.28, 0.02, 0.02), Color(0.42, 0.4, 0.36),
]
@export_range(20.0, 200.0, 5.0, "suffix:km/h") var slowest: float = 70.0
@export_range(20.0, 200.0, 5.0, "suffix:km/h") var fastest: float = 100.0

@export_group("Distances")
## New cars appear between these distances ahead of the player.
@export_range(50.0, 1000.0, 10.0, "suffix:m") var nearest_start: float = 200.0
@export_range(50.0, 1000.0, 10.0, "suffix:m") var furthest_start: float = 700.0
## Cars this far behind the player are used again.
@export_range(20.0, 500.0, 5.0, "suffix:m") var behind: float = 70.0
## Room between two cars when they appear.
@export_range(10.0, 200.0, 5.0, "suffix:m") var room: float = 80.0

## A track needs this much length for each car in the traffic, in metres.
const TRACK_PER_CAR: float = 160.0

var _cars: Array[TrafficCar] = []
var _next_check: int = 0


## How fast a car really moves. Cars in the traffic glide, so they have their own way.
static func get_velocity(car: RigidBody3D) -> Vector3:
	return (car as TrafficCar).get_glide_velocity() if car is TrafficCar else car.linear_velocity


func _ready() -> void:
	# The championship is a real race, without traffic.
	if not GameSettings.traffic or Championship.is_racing or models.is_empty():
		set_physics_process(false)
		return
	add_to_group("restartable")
	for i in mini(amount, int(track.get_lap_length() / TRACK_PER_CAR)):
		var car := TrafficCar.new()
		car.name = "Traffic%d" % (i + 1)
		add_child(car)
		car.set_up(models[i % models.size()], track)
		_cars.append(car)
	restart()


## Takes every car off the road. They come back after GO.
func restart() -> void:
	for car in _cars:
		_put_away(car)


func _physics_process(_delta: float) -> void:
	if not race.has_started() or _cars.is_empty():
		return
	# One car each step is enough.
	_next_check = (_next_check + 1) % _cars.size()
	var car := _cars[_next_check]
	var player_along := track.get_along(player.global_position)
	if car.visible:
		var ahead := _get_ahead(track.get_along(car.global_position), player_along)
		if ahead > -behind and ahead < furthest_start + 60.0:
			return
		_put_away(car)
	_try_to_start(car, player_along)


## Looks for a free place in one of the two lanes. If there is none, it tries again soon.
func _try_to_start(car: TrafficCar, player_along: float) -> void:
	var lap := track.get_lap_length()
	# On a short track, "far ahead" must not be right behind the player.
	var furthest := minf(furthest_start, lap * 0.5 - 20.0)
	var along := fposmod(player_along + randf_range(minf(nearest_start, furthest - 60.0), furthest), lap)
	var side := track.road_width * 0.25 * (1.0 if randf() < 0.5 else -1.0)
	for other: RigidBody3D in get_tree().get_nodes_in_group("cars") + _get_active():
		if absf(_get_ahead(track.get_along(other.global_position), along)) < room:
			return
	var speed := randf_range(slowest, fastest) / 3.6 * sqrt(track.speed_boost)
	# Move it first and switch it on afterwards. A car that jumps while it is switched on
	# would hit others with enormous speed.
	car.start(along, side, speed, colors.pick_random())
	car.process_mode = Node.PROCESS_MODE_INHERIT


func _get_active() -> Array:
	return _cars.filter(func(car: TrafficCar) -> bool: return car.visible)


func _get_ahead(along: float, from: float) -> float:
	var lap := track.get_lap_length()
	return wrapf(along - from, -lap / 2.0, lap / 2.0)


## Switched off where it is: it isn't drawn, and nothing can hit it.
func _put_away(car: TrafficCar) -> void:
	car.hide()
	car.process_mode = Node.PROCESS_MODE_DISABLED
