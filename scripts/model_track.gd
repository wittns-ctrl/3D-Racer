@tool
class_name ModelTrack
extends Track
## A circuit made from a downloaded 3D model. The model is already the road, so
## this only knows the route: where the middle of the road is, all the way round.
## `track_import.gd` marks which parts of the model are road when it is imported.

## The parts of the model that are road are in this group.
const ROAD_GROUP: StringName = &"road_surface"
## Those that are kerbs are in this one too.
const KERB_GROUP: StringName = &"kerb_surface"
## The start of the names of gravel materials. Gravel is no road, so it has no puddles.
const GRAVEL: Array[String] = ["Object821", "Meshesblyatcatimport2grvl", "GRVL_MOTEGI"]
## The start of the names of pavements. They feel like a road, but keep their own look.
const PAVEMENTS: Array[String] = ["PAVE_"]
## Ground where grass blades grow.
const GRASS_GROUP: StringName = &"grass_surface"
const ROAD_SHADER: Shader = preload("res://shaders/track_road.gdshader")
const STONES: Dictionary[String, Texture2D] = {
	"color_map": preload("res://assets/textures/asphalt_track/asphalt_track_diff_4k.jpg"),
	"normal_map": preload("res://assets/textures/asphalt_track/asphalt_track_nor_gl_4k.png"),
	"roughness_map": preload("res://assets/textures/asphalt_track/asphalt_track_rough_4k.png"),
}

## Where people stand and sit. Made by tools/place_people.gd.
@export var people: CrowdPlan

@export_group("Road surface")
## 0 = dry, 1 = flooded. Tyres grip less in puddles.
@export_range(0.0, 1.0, 0.05) var wetness: float = 0.15
## Cracks sealed with tar.
@export_range(0.0, 1.0, 0.05) var cracks: float = 0.6

var _blades: TrackGrass


func build() -> void:
	_racing_line = null
	_measure()
	if not Engine.is_editor_hint():
		Scenery.improve(self)
		_improve_road()
		_blades = TrackGrass.new(self)
		add_child(_blades)
		if people != null:
			var crowd := People.new()
			add_child(crowd)
			crowd.add_plan(people)
		_add_rubber()


## Swaps the plain road materials for ones with stones, tar and puddles.
func _improve_road() -> void:
	var made: Dictionary[Material, ShaderMaterial] = {}
	for part: MeshInstance3D in find_children("Road*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var old := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if old == null or old.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
					or part.get_surface_override_material(surface) != null \
					or Scenery.starts_with_any(old.resource_name, GRAVEL + PAVEMENTS):
				continue
			if not made.has(old):
				made[old] = _make_road(old)
			part.set_surface_override_material(surface, made[old])


func set_grass_quality(amount: float, view_distance: float) -> void:
	TrackGrass.MATERIAL.set_shader_parameter("fade_start", view_distance * 0.5)
	TrackGrass.MATERIAL.set_shader_parameter("fade_end", view_distance)
	_blades.set_quality(amount, view_distance)


## The height of the road can be measured only when the physics has started.
func _add_rubber() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	add_child(RubberLine.make(self, _find_height))


func _find_height(spot: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 1.5)
	var exclude: Array[RID] = []
	for car: PhysicsBody3D in get_tree().get_nodes_in_group("cars"):
		exclude.append(car.get_rid())
	ray.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return spot.y if hit.is_empty() else (hit.position as Vector3).y


func _make_road(old: BaseMaterial3D) -> ShaderMaterial:
	var road := ShaderMaterial.new()
	road.shader = ROAD_SHADER
	road.set_shader_parameter("picture", old.albedo_texture)
	road.set_shader_parameter("picture_tint", old.albedo_color)
	for map in STONES:
		road.set_shader_parameter(map, STONES[map])
	road.set_shader_parameter("wetness", wetness)
	road.set_shader_parameter("cracks", cracks)
	return road


## The road can be any width here, so ask what the wheel is standing on.
func get_surface(wheel: CarWheel) -> CarWheel.Surface:
	var ground := wheel.get_contact_body() as Node
	if ground == null or not ground.is_in_group(ROAD_GROUP):
		return CarWheel.Surface.DIRT
	if ground.is_in_group(KERB_GROUP):
		return CarWheel.Surface.KERB
	# Water runs off slopes. The road's shader does the same.
	if wheel.get_contact_normal().y > 0.994 and Puddles.is_water(wheel.get_contact_point(), wetness):
		return CarWheel.Surface.WET
	return CarWheel.Surface.ASPHALT


## The route is a bit smoother than the road, so leave more room.
func _get_grid_height() -> float:
	return 0.35


func _get_step() -> float:
	return 3.0
