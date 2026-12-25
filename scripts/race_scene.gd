extends Node3D
## The race. Before anything else starts, this swaps in the track chosen in the
## menu and puts the cars on its starting grid.

## Hides the buildings in the sky photo, as these tracks have their own scenery.
const HORIZON_LIFT: float = 0.17

## The cars from the front of the grid to the back.
@export var grid: Array[Car] = []


func _enter_tree() -> void:
	if GameSettings.track == 0:
		# The home circuit is already in the scene, with the cars in place.
		return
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
	for place in grid.size():
		grid[place].track = track
		grid[place].transform = track.get_grid_place(place)
	$FollowCamera.far = 2500.0
	_set_horizon_lift(HORIZON_LIFT)


func _exit_tree() -> void:
	# The menu uses the same sky, with the photo's own horizon.
	_set_horizon_lift(0.0)


func _set_horizon_lift(lift: float) -> void:
	var sky: Sky = ($Daylight/WorldEnvironment as WorldEnvironment).environment.sky
	(sky.sky_material as ShaderMaterial).set_shader_parameter("horizon_lift", lift)
