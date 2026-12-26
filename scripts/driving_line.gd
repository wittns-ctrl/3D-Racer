class_name DrivingLine
extends Node3D
## Dashes on the road that show the best way round and where to brake, like the ones in
## Formula 1 games. Green = go, yellow = lift off, red = brake. The colours follow the
## speed of the player's car, so red turns green again once the car is slow enough.
## The player chooses in the settings: off, only at corners, or everywhere.

enum Mode { OFF, CORNERS, FULL }

@export var track: Track
@export var car: Car

@export_group("Shape")
@export_range(0.1, 2.0, 0.05, "suffix:m") var dash_width: float = 0.75
@export_range(0.2, 5.0, 0.1, "suffix:m") var dash_length: float = 1.2
## From the start of one dash to the start of the next.
@export_range(1.0, 20.0, 0.5, "suffix:m") var spacing: float = 4.0
## Height above the road.
@export_range(0.005, 0.1, 0.005, "suffix:m") var height: float = 0.02

@export_group("Braking")
## Sideways grip the line trusts in corners, on tracks without their own value.
@export_range(2.0, 30.0, 0.5, "suffix:m/s²") var corner_grip: float = 17.5
## Corners can be taken with more than real grip (see CarDynamics.corner_help). This is how
## much more the line counts on.
@export_range(1.0, 2.0, 0.05) var corner_trust: float = 1.2
## How hard the line expects you to brake when slow. Lower = it turns red earlier.
@export_range(2.0, 15.0, 0.5, "suffix:m/s²") var braking: float = 11.0
## 1 = the very limit. A bit less leaves room for mistakes.
@export_range(0.5, 1.0, 0.01) var pace: float = 0.92

const SHADER: Shader = preload("res://shaders/driving_line.gdshader")
## With "only at corners", the dashes show where the car must be at least this much below
## its top speed.
const CORNER_SPEED: float = 0.9
## They start this far before that place, in metres.
const CORNER_WARNING: float = 60.0

## Green, yellow and red, and the colours everyone can tell apart.
const COLORS: Array[Color] = [Color(0.42, 0.86, 0.38), Color(1.0, 0.8, 0.12), Color(0.95, 0.1, 0.06)]
const CLEAR_COLORS: Array[Color] = [Color(0.1, 0.45, 1.0), Color(1.0, 0.95, 0.6), Color(1.0, 0.42, 0.0)]

var _material := ShaderMaterial.new()
var _mesh: MeshInstance3D


func _ready() -> void:
	# After the cars, so the dashes don't run behind.
	process_priority = 1
	# The height of the road can be measured only when the physics has started.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_build()


func _process(_delta: float) -> void:
	if _mesh == null:
		return
	_mesh.visible = GameSettings.driving_line != Mode.OFF and not car.has_finished
	if not _mesh.visible:
		return
	var spot := car.get_global_transform_interpolated().origin
	_material.set_shader_parameter("car_along", track.get_along(spot))
	_material.set_shader_parameter("car_speed", maxf(car.get_forward_speed(), 0.0))
	var colors := CLEAR_COLORS if GameSettings.clear_colors else COLORS
	_material.set_shader_parameter("go_color", colors[0])
	_material.set_shader_parameter("lift_color", colors[1])
	_material.set_shader_parameter("brake_color", colors[2])
	_material.set_shader_parameter("only_corners", GameSettings.driving_line == Mode.CORNERS)


func _build() -> void:
	var line := track.get_racing_line()
	var fastest := car.top_speed / 3.6
	var speeds := line.get_speeds(
			(track.rival_corner_grip if track.rival_corner_grip > 0.0 else corner_grip) * corner_trust,
			track.rival_braking if track.rival_braking > 0.0 else braking, fastest, pace, car.dynamics)
	var corners := _find_corners(speeds, fastest * pace, line.slice_length)
	var lap := track.get_lap_length()
	var count := int(lap / spacing)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		# A whole number of dashes fits into the lap.
		var along := i * lap / count
		var slice := int(along / line.slice_length) % speeds.size()
		_add_dash(tool, line, along, speeds[slice], corners[slice])
	_mesh = MeshInstance3D.new()
	_mesh.mesh = tool.commit()
	_material.shader = SHADER
	_material.set_shader_parameter("lap_length", lap)
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Not in the reflections, which are pictures taken once.
	_mesh.layers = CarLook.CAR_LAYER
	add_child(_mesh)


## 1 at and just before every place where the car must slow down, and 0 elsewhere.
func _find_corners(speeds: PackedFloat32Array, fastest: float, step: float) -> PackedFloat32Array:
	var count := speeds.size()
	var corners := PackedFloat32Array()
	corners.resize(count)
	for i in count:
		corners[i] = 1.0 if speeds[i] < fastest * CORNER_SPEED else 0.0
	# Twice round, because the track is a loop.
	for n in range(count * 2 - 1, -1, -1):
		corners[n % count] = maxf(corners[n % count], corners[(n + 1) % count] - step / CORNER_WARNING)
	return corners


func _add_dash(tool: SurfaceTool, line: RacingLine, along: float, speed: float, corner: float) -> void:
	var corner_spots: Array[Vector3] = []
	for forward: float in [0.0, dash_length]:
		for side: float in [-0.5, 0.5]:
			var place := along + forward
			var spot := track.get_spot(place, line.get_offset(place) + side * dash_width)
			spot.y = _find_height(spot) + height
			corner_spots.append(spot)
	for n: int in [0, 2, 3, 0, 3, 1]:
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(n % 2, floorf(n / 2.0)))
		tool.set_uv2(Vector2(along, speed))
		tool.set_color(Color(corner, 0.0, 0.0))
		tool.add_vertex(corner_spots[n])


func _find_height(spot: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 1.5)
	var exclude: Array[RID] = []
	for body: PhysicsBody3D in get_tree().get_nodes_in_group("cars") + get_tree().get_nodes_in_group("traffic"):
		exclude.append(body.get_rid())
	ray.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return spot.y if hit.is_empty() else (hit.position as Vector3).y
