extends Node3D
## The race. Before anything else starts, this swaps in the track chosen in the
## menu, keeps as many rivals as the player wants, and puts everyone on the starting grid.

## The cars from the front of the grid to the back.
@export var grid: Array[Car] = []


## This happens before the scene is on screen, so nothing has started yet.
func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_set_up()


func _set_up() -> void:
	if GameSettings.track != 0:
		_swap_track()
	_set_rival_count(GameSettings.get_opponent_count())
	var track: Track = $Track
	for place in grid.size():
		grid[place].track = track
		grid[place].transform = track.get_grid_place(place)


func _swap_track() -> void:
	# The home circuit is already in the scene.
	var old := $Track
	remove_child(old)
	old.queue_free()
	var track := TrackList.make_track(GameSettings.track)
	track.name = "Track"
	add_child(track)
	move_child(track, 0)
	$LapTimer.track = track
	$RoadReflections.track = track
	$Traffic.track = track
	$Race.track = track
	$DrivingLine.track = track
	$FollowCamera.far = 2500.0


## Takes away the rivals the player doesn't want. The player is always last on the grid.
func _set_rival_count(count: int) -> void:
	var player: Car = grid.pop_back()
	while grid.size() > count:
		var rival: Car = grid.pop_back()
		remove_child(rival)
		rival.queue_free()
	grid.append(player)
