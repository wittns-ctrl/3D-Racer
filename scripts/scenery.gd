class_name Scenery
## Makes the surroundings of the big tracks look real when they load. It finds trees and
## grass by the names of their materials, so add the names of a new track here.

const FOLIAGE_SHADER: Shader = preload("res://shaders/foliage.gdshader")
const GRASS_SHADER: Shader = preload("res://shaders/track_grass.gdshader")

## The start of the material names of trees, bushes and hedges.
const FOLIAGE: Array[String] = [
	"Object5121", "Object4821", "Object5521", "Meshespinewall", "TREE", "SHRUB", "trees",
	"Meshespinepine", "Meshessegwide", "mon_sidehills_tga.004_13", "mon_sidehills_tga.004_14",
	"mon_sidehills_tga.004_15", "mon_sidehills_tga.004_31", "SNOW_TREES",
]
const GRASS: Array[String] = [
	"Object6921", "GRASS", "grass.", "Meshesgrassxgrass", "Meshesgrassfldgrass",
	"mon_sidehills_tga.004_5",
]
## Wire fences. Far away, a wire is thinner than a pixel.
const FENCES: Array[String] = [
	"Meshesfncpostsfbxtexturedmaterialfencea", "TIESIWANG01", "fences1", "Object5021", "FENCE_",
]
## Stands of Suzuka that came with the picture of a test sign on them, and walls of Fuji whose
## pictures are tiny.
const CONCRETE: Array[String] = ["NODE.001", "CONCRETE_FUJI"]
## The land around Silverstone is a pale picture from the air. This makes it look like grass.
const LAND: Array[String] = ["top2."]
const LAND_COLOR := Color(0.42, 0.5, 0.27)
## Materials that the game has a better version of, by the start of their names.
const BETTER: Dictionary[String, String] = {
	"SNOW_LAND": "res://materials/track/snow_land.tres",
	"SNOW_BANK": "res://materials/track/snow_bank.tres",
	"mon_sidehills_tga.004_26": "res://materials/scenery/sea.tres",
	"WATER": "res://materials/scenery/harbour.tres",
	"092": "res://materials/scenery/pond.tres",
	"trees_home_linden": "res://materials/scenery/linden_far.tres",
	"trees_home_birch": "res://materials/scenery/birch_far.tres",
	"trees_home_spruce": "res://materials/scenery/spruce_far.tres",
}
## Tree pictures that are bright enough already.
const BRIGHT: Array[String] = ["mon_", "SNOW_TREES"]


static func improve(model: Node) -> void:
	var made: Dictionary[Material, Material] = {}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var old := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if old == null:
				continue
			if not made.has(old):
				made[old] = _improve_material(old)
			if made[old] != null:
				part.set_surface_override_material(surface, made[old])


static func is_grass(material_name: String) -> bool:
	return starts_with_any(material_name, GRASS)


static func starts_with_any(text: String, starts: Array[String]) -> bool:
	return starts.any(func(start: String) -> bool: return text.begins_with(start))


static func _improve_material(old: BaseMaterial3D) -> Material:
	if BETTER.has(old.resource_name):
		return load(BETTER[old.resource_name]) as Material
	if starts_with_any(old.resource_name, FENCES):
		# Fades out with distance, instead of breaking up into dots.
		var fence := old.duplicate() as BaseMaterial3D
		fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		return fence
	if starts_with_any(old.resource_name, LAND):
		var land := old.duplicate() as BaseMaterial3D
		land.albedo_color = LAND_COLOR
		return land
	if starts_with_any(old.resource_name, CONCRETE):
		var concrete := (load("res://materials/scenery/concrete.tres") as StandardMaterial3D).duplicate()
		concrete.uv1_triplanar = true
		concrete.uv1_world_triplanar = true
		concrete.uv1_scale = Vector3.ONE * 0.3
		return concrete
	var better := ShaderMaterial.new()
	if starts_with_any(old.resource_name, FOLIAGE):
		better.shader = FOLIAGE_SHADER
		if starts_with_any(old.resource_name, BRIGHT):
			better.set_shader_parameter("brightness", 1.05)
			better.set_shader_parameter("freshness", 1.05)
	elif is_grass(old.resource_name):
		better.shader = GRASS_SHADER
		better.set_shader_parameter("picture_tint", old.albedo_color)
	else:
		return null
	better.set_shader_parameter("picture", old.albedo_texture)
	return better
