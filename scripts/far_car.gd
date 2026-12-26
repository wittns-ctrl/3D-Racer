class_name FarCar
extends Node3D
## A simple model of a car, with about 20 times fewer triangles and only two materials. The
## game shows it instead of the real model when the car is far away, and uses it for the
## car's shadow. You can't see the difference there, but drawing is much faster.
## The models are made by tools/build_far_cars.gd. A car without one keeps its real model.

const FOLDER: String = "res://resources/cars/far/%s.res"
const MATERIAL_SHADER: Shader = preload("res://shaders/far_car.gdshader")

static var _material: ShaderMaterial
## The last settings, for cars that arrive later. See set_quality().
static var _distance: float = 40.0
static var _has_simple_shadow: bool = false

## The simple model you see far away.
var _seen := MeshInstance3D.new()
## The same model, but only its shadow.
var _shadow := MeshInstance3D.new()
## The parts of the real model, and those of them that have a shadow.
var _parts: Array[MeshInstance3D] = []
var _casters: Array[MeshInstance3D] = []


## Adds one to a car. visuals holds the real model. Returns null if this car has no simple model.
static func add(visuals: Node3D, model: PackedScene, lamps: Array[MeshInstance3D]) -> FarCar:
	var path := FOLDER % model.resource_path.get_base_dir().get_file()
	if not ResourceLoader.exists(path):
		return null
	var far := FarCar.new()
	far.name = "FarCar"
	for part: MeshInstance3D in visuals.find_children("*", "MeshInstance3D", true, false):
		if part.name != "ContactShadow":
			far._parts.append(part)
			if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				far._casters.append(part)
	CarLook.keep_detail(visuals, CarLook.RIVAL_DETAIL)
	far._build(load(path) as ArrayMesh)
	visuals.add_child(far)
	lamps.append(far._seen)
	for part in far._parts:
		# Shown only while the simple model isn't.
		part.visibility_parent = part.get_path_to(far._seen)
	return far


func _build(mesh: ArrayMesh) -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = MATERIAL_SHADER
	for model: MeshInstance3D in [_seen, _shadow]:
		model.mesh = mesh
		model.layers = CarLook.CAR_LAYER
		for surface in mesh.get_surface_count():
			var paint := _find_paint(mesh.surface_get_name(surface))
			model.set_surface_override_material(surface, paint if paint != null else _material)
		add_child(model)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	# A little smaller, so the car's own shadow doesn't leave spots on its body.
	_shadow.scale = Vector3(0.96, 0.96, 0.98)


## The paint this car really wears.
func _find_paint(its_name: String) -> Material:
	for part in _parts:
		for surface in part.mesh.get_surface_count():
			var old := part.mesh.surface_get_material(surface)
			if old != null and old.resource_name == its_name:
				return part.get_active_material(surface)
	return null


func _ready() -> void:
	add_to_group("far_cars")
	set_quality(_distance, _has_simple_shadow)


## Further away than distance (in metres) you see the simple model.
func set_quality(distance: float, has_simple_shadow: bool) -> void:
	_distance = distance
	_has_simple_shadow = has_simple_shadow
	_seen.visibility_range_begin = distance
	_shadow.visible = has_simple_shadow
	_seen.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if has_simple_shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	for part in _casters:
		part.cast_shadow = _seen.cast_shadow
