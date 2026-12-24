class_name Race
extends Node
## Runs the race: holds the cars for the countdown, works out who is ahead, and
## notes when each car finishes. The HUD and the results screen show what it says.

signal player_finished

@export var track: Track
@export var player: Car
## The countdown starts from this number.
@export_range(1, 10, 1) var countdown_from: int = 3
## Quiet moment before the countdown, so nobody is surprised.
@export_range(0.0, 5.0, 0.1, "suffix:s") var countdown_delay: float = 1.0


## A bigger jump along the track than this means the car took a shortcut.
const LONGEST_JUMP: float = 150.0
## Seconds before a car that took a shortcut is put back where it left the track.
const SHORTCUT_TIME: float = 2.0
## Seconds of driving the wrong way before the warning, so a spin doesn't show it.
const WRONG_WAY_TIME: float = 0.8
## Slower than this (m/s) doesn't count as driving the wrong way.
const WRONG_WAY_SPEED: float = 3.0

## The time of every car is noted each time it has driven this many metres.
const MARK_SPACING: float = 10.0
## Metres behind the start line where the notes begin. The grid is in front of it.
const MARKS_START: float = -60.0


## What the race knows about one car.
class Racer:
	var car: Car
	## Metres driven past the start line. Negative on the grid. Driving
	## backwards takes metres away, so it can't be used to cheat.
	var distance: float = 0.0
	var last_along: float = 0.0
	## Seconds spent on a part of the track it should not have reached yet.
	var shortcut_time: float = 0.0
	## Race time at the finish, or 0.0 while still racing.
	var finish_time: float = 0.0
	## Race time at every mark this car has passed.
	var marks: PackedFloat32Array = []


## Number of laps to win, chosen in the main menu.
var laps: int = GameSettings.laps
## Every car, with the leader first.
var standings: Array[Racer] = []
## Seconds until GO. Zero or less once the race is on.
var time_to_start: float = 0.0
## Seconds since GO.
var race_time: float = 0.0
## True while the player should turn round.
var is_wrong_way: bool = false

var _wrong_way_time: float = 0.0
var _player_racer: Racer


func _ready() -> void:
	add_to_group("restartable")
	for car: Car in get_tree().get_nodes_in_group("cars"):
		var racer := Racer.new()
		racer.car = car
		standings.append(racer)
		if car == player:
			_player_racer = racer
	# Every car starts on the grid, so this works out the first standings too.
	restart()


func restart() -> void:
	time_to_start = countdown_from + countdown_delay
	race_time = 0.0
	is_wrong_way = false
	_wrong_way_time = 0.0
	for racer in standings:
		racer.car.held = true
		racer.car.has_finished = false
		racer.finish_time = 0.0
		racer.shortcut_time = 0.0
		racer.marks.clear()
		# Read where it starts from, as the car may not have been put back yet.
		racer.last_along = track.get_along(racer.car.get_start_position())
		var lap := track.get_lap_length()
		racer.distance = wrapf(racer.last_along - track.start_line, -lap / 2.0, lap / 2.0)
	_sort()


func _physics_process(delta: float) -> void:
	if time_to_start > 0.0:
		time_to_start -= delta
		if time_to_start <= 0.0:
			for racer in standings:
				racer.car.held = false
		return

	race_time += delta
	for racer in standings:
		_follow(racer, delta)
	_sort()
	_check_direction(delta)


func has_started() -> bool:
	return time_to_start <= 0.0


## 1 for the leader.
func get_player_place() -> int:
	return standings.find(_player_racer) + 1


## Seconds between the player and the car this many places behind them, or ahead
## if it is negative. Returns -1.0 if there is no such car.
func get_gap(places_behind: int) -> float:
	var player_place := standings.find(_player_racer)
	var other := player_place + places_behind
	if other < 0 or other >= standings.size() or not has_started():
		return -1.0
	var leader := standings[mini(player_place, other)]
	var chaser := standings[maxi(player_place, other)]
	# How long ago was the leader where the chaser is now?
	var place := maxf((chaser.distance - MARKS_START) / MARK_SPACING, 0.0)
	var mark := int(place)
	if mark >= leader.marks.size():
		return 0.0
	var after := leader.marks[mark + 1] if mark + 1 < leader.marks.size() else race_time
	return maxf(race_time - lerpf(leader.marks[mark], after, place - mark), 0.0)


## The player's time since GO. It stops at the finish.
func get_player_time() -> float:
	return _player_racer.finish_time if player.has_finished else race_time


## The lap the player is on, from 1 to the number of laps.
func get_player_lap() -> int:
	return clampi(floori(_player_racer.distance / track.get_lap_length()) + 1, 1, laps)


func _follow(racer: Racer, delta: float) -> void:
	var lap := track.get_lap_length()
	var along := track.get_along(racer.car.global_position)
	var step := wrapf(along - racer.last_along, -lap / 2.0, lap / 2.0)
	if absf(step) > LONGEST_JUMP:
		racer.shortcut_time += delta
		if racer.shortcut_time > SHORTCUT_TIME:
			racer.shortcut_time = 0.0
			racer.car.put_on_road(racer.last_along)
		return
	racer.shortcut_time = 0.0
	racer.last_along = along
	racer.distance += step
	while racer.distance >= MARKS_START + racer.marks.size() * MARK_SPACING:
		racer.marks.append(race_time)

	var past_finish := racer.distance - laps * lap
	if racer.finish_time == 0.0 and past_finish >= 0.0:
		# The line was crossed part-way through this step. Work out when.
		var late := clampf(past_finish / step, 0.0, 1.0) * delta if step > 0.0 else 0.0
		racer.finish_time = race_time - late
		if racer == _player_racer:
			player.has_finished = true
			_sort()
			player_finished.emit()


## Reversing with the nose pointing the right way is fine, and gives no warning.
func _check_direction(delta: float) -> void:
	var along := track.get_along(player.global_position)
	var road := (track.get_spot(along + 2.0, 0.0) - track.get_spot(along, 0.0)).normalized()
	var facing := player.global_basis.z.dot(road)
	if player.has_finished or facing > 0.0:
		is_wrong_way = false
		_wrong_way_time = 0.0
	elif facing < -0.3 and player.linear_velocity.dot(road) < -WRONG_WAY_SPEED:
		_wrong_way_time += delta
		if _wrong_way_time > WRONG_WAY_TIME:
			is_wrong_way = true


func _sort() -> void:
	standings.sort_custom(_is_ahead)


func _is_ahead(a: Racer, b: Racer) -> bool:
	if a.finish_time > 0.0 and b.finish_time > 0.0:
		return a.finish_time < b.finish_time
	if a.finish_time > 0.0 or b.finish_time > 0.0:
		return a.finish_time > 0.0
	return a.distance > b.distance
