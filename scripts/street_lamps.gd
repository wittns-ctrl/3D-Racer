@tool
class_name StreetLamps
extends Node3D
## A row of street lamps beside a track. At night they shine on the road. Each place is the
## foot of a lamp, with its arm along -X, towards the road.

const POST_MATERIAL: Material = preload("res://materials/track/lamp_post.tres")
const LIGHT_MATERIAL: StandardMaterial3D = preload("res://materials/track/lamp_light.tres")
const ARM: float = 2.4
## The light of one lamp.
const COLOR := Color(1.0, 0.8, 0.55)
const ENERGY: float = 42.0
const CEILING_ENERGY: float = 26.0
const ANGLE: float = 72.0
## Lamps further away than this don't light the road, which keeps the game fast.
const FADE_START: float = 130.0
const FADE_LENGTH: float = 60.0

## Only the lamps up to this share of the usual distance are lit. Lower on slow computers.
static var reach: float = 1.0

var _places: Array[Transform3D] = []
var _height: float = 8.0
# How strong the light is, and where each lamp points. Without places it is just past its foot.
var _strength: float = 1.0
var _aims: Array[Vector3] = []
var _lights: Array[SpotLight3D] = []


## Lamps on posts. Give a height of 0 for lamps on a ceiling, with places at the ceiling.
static func make(places: Array[Transform3D], height: float, post_material: Material = POST_MATERIAL,
		light_material: Material = LIGHT_MATERIAL) -> StreetLamps:
	var lamps := StreetLamps.new()
	lamps.name = "StreetLamps"
	lamps._places = places
	lamps._height = height
	if height > 0.0:
		var post := CylinderMesh.new()
		post.top_radius = 0.06
		post.bottom_radius = 0.11
		post.height = height
		post.radial_segments = 8
		post.rings = 1
		lamps._add_copies(post, post_material, Vector3(0.0, height / 2.0, 0.0))
		lamps._add_bodies(post)
		lamps._add_copies(_make_box(2.4, 0.08, 0.08), post_material, Vector3(-1.15, height, 0.0))
	lamps._add_copies(_make_box(0.75, 0.12, 0.28), post_material, lamps._get_head(0.02))
	lamps._add_copies(_make_box(0.62, 0.04, 0.2), light_material, lamps._get_head(-0.055))
	return lamps


## Points each lamp at a place on the road, and makes it stronger or weaker.
func aim(aims: Array[Vector3], strength: float) -> void:
	_aims = aims
	_strength = strength


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(DayAndNight.GROUP)
		add_to_group("night_lights")
		set_night(DayAndNight.is_night)


func set_night(is_night: bool) -> void:
	if is_night and _lights.is_empty():
		for i in _places.size():
			_add_light(i)
	for light in _lights:
		light.visible = is_night


func update_reach() -> void:
	for light in _lights:
		light.distance_fade_begin = FADE_START * reach
		light.distance_fade_length = FADE_LENGTH * reach


func _add_light(index: int) -> void:
	var place := _places[index]
	var light := SpotLight3D.new()
	light.light_color = COLOR
	light.light_energy = (ENERGY if _height > 0.0 else CEILING_ENERGY) * _strength
	light.light_specular = 0.6
	light.spot_range = maxf(_height, 7.0) * 3.6
	light.spot_angle = ANGLE
	light.spot_angle_attenuation = 0.7
	light.distance_fade_enabled = true
	light.distance_fade_begin = FADE_START * reach
	light.distance_fade_length = FADE_LENGTH * reach
	add_child(light)
	# Down, and a little towards the middle of the road.
	var head := place * _get_head(-0.15)
	var down := Vector3.DOWN if _height <= 0.0 else (-place.basis.x * 0.35 + Vector3.DOWN).normalized()
	if not _aims.is_empty():
		# Halfway between straight down and the middle of the road, so the near side is lit too.
		down = (head.direction_to(_aims[index]) + Vector3.DOWN * 0.4).normalized()
	light.transform = Transform3D(Basis.looking_at(down, place.basis.z), head)
	_lights.append(light)


## A car stops at a lamp post, it doesn't drive through it.
func _add_bodies(post: CylinderMesh) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = post.bottom_radius
	shape.height = _height
	var body := StaticBody3D.new()
	add_child(body)
	for place in _places:
		var part := CollisionShape3D.new()
		part.shape = shape
		part.transform = place.translated_local(Vector3(0.0, _height / 2.0, 0.0))
		body.add_child(part)


func _get_head(drop: float) -> Vector3:
	return Vector3(-ARM if _height > 0.0 else 0.0, _height + drop, 0.0)


static func _make_box(wide: float, high: float, deep: float) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3(wide, high, deep)
	return box


func _add_copies(mesh: PrimitiveMesh, material: Material, offset: Vector3) -> void:
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = _places.size()
	for i in _places.size():
		multimesh.set_instance_transform(i, _places[i].translated_local(offset))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	add_child(instance)
