@tool
class_name ModelTrack
extends Track
## A circuit made from a downloaded 3D model. The model is already the road, so
## this only knows the route: where the middle of the road is, all the way round.
## `track_import.gd` marks which parts of the model are road when it is imported.

## The parts of the model that are road are in this group.
const ROAD_GROUP: StringName = &"road_surface"


func build() -> void:
	_racing_line = null
	_measure()


## The road can be any width here, so ask what the wheel is standing on.
func is_wheel_on_road(wheel: VehicleWheel3D) -> bool:
	var ground := wheel.get_contact_body()
	return ground != null and ground.is_in_group(ROAD_GROUP)


func _get_step() -> float:
	return 3.0
