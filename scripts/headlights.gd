class_name Headlights
extends Node3D
## The lamps of a car and their light on the road. The player switches them with the
## "headlights" key. The other cars have them on at night. By day, the lamps of the others
## shine a little too, but without light on the road.

## Light on the road.
@export_range(0.0, 300.0, 5.0) var brightness: float = 24.0
## How far the light reaches.
@export_range(10.0, 200.0, 5.0, "suffix:m") var reach: float = 120.0
## Half of the width of a beam.
@export_range(5.0, 80.0, 1.0, "suffix:°") var width: float = 60.0
## How far the beams point down, and away from each other.
@export_range(0.0, 20.0, 0.5, "suffix:°") var tilt: float = 1.0
@export_range(0.0, 20.0, 0.5, "suffix:°") var spread: float = 6.0

const COLOR := Color(1.0, 0.95, 0.86)
const GLOW_SHADER: Shader = preload("res://shaders/headlight_glow.gdshader")
const GLOW_SIZE: float = 0.55
## Beams of other cars that are further away than this aren't drawn.
const FADE_START: float = 90.0
const FADE_LENGTH: float = 40.0

static var _glow_mesh: QuadMesh

var is_on: bool = false

var _lamps: Array[MeshInstance3D] = []
var _beams: Node3D
var _is_player: bool = false


## place is the middle of the left headlight. front is how far the nose is from the middle.
func set_up(lamps: Array[MeshInstance3D], place: Vector3, front: float, is_player: bool) -> void:
	_lamps = lamps
	_is_player = is_player
	_beams = Node3D.new()
	add_child(_beams)
	for side: float in [1.0, -1.0]:
		_add_glow(Vector3(place.x * side, place.y, place.z))
	# One beam in the middle is enough for the others, and twice as fast.
	if is_player:
		for side: float in [1.0, -1.0]:
			_add_beam(Vector3(place.x * side, place.y, front + 0.05), spread * side, 1.0)
	else:
		_add_beam(Vector3(0.0, place.y, front + 0.05), 0.0, 1.6)
	add_to_group(DayAndNight.GROUP)
	add_to_group("night_lights")
	set_night(DayAndNight.is_night)


## They go on by themselves when it gets dark.
func set_night(is_night: bool) -> void:
	switch(is_night)


func switch(new_state: bool) -> void:
	is_on = new_state
	_beams.visible = is_on
	CarLook.set_lights(_lamps, 1.0 if is_on or not _is_player else 0.0)


## Slow computers draw the beams of the other cars less far away.
func update_reach() -> void:
	for beam: Node in _beams.get_children():
		if beam is SpotLight3D and beam.distance_fade_enabled:
			beam.distance_fade_begin = FADE_START * StreetLamps.reach
			beam.distance_fade_length = FADE_LENGTH * StreetLamps.reach


func _add_beam(place: Vector3, outwards: float, share: float) -> void:
	var beam := SpotLight3D.new()
	beam.light_color = COLOR
	beam.light_energy = brightness * share
	beam.light_specular = 0.4
	beam.spot_range = reach if _is_player else reach * 0.5
	beam.spot_angle = width
	# Brightest in the middle, which is far ahead, and with a soft edge. So the road isn't too
	# bright near the car.
	beam.spot_angle_attenuation = 8.0
	beam.spot_attenuation = 0.4
	beam.position = place
	# A light shines along its -Z, and the car looks along +Z.
	beam.basis = Basis(Vector3.UP, PI + deg_to_rad(outwards)) * Basis(Vector3.RIGHT, -deg_to_rad(tilt))
	if not _is_player:
		beam.light_cull_mask &= ~CarLook.INSIDE_LAYER
		beam.distance_fade_enabled = true
		beam.distance_fade_begin = FADE_START * StreetLamps.reach
		beam.distance_fade_length = FADE_LENGTH * StreetLamps.reach
	_beams.add_child(beam)


func _add_glow(place: Vector3) -> void:
	if _glow_mesh == null:
		var material := ShaderMaterial.new()
		material.shader = GLOW_SHADER
		_glow_mesh = QuadMesh.new()
		_glow_mesh.size = Vector2.ONE * GLOW_SIZE
		_glow_mesh.material = material
	var glow := MeshInstance3D.new()
	glow.mesh = _glow_mesh
	glow.position = place
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.extra_cull_margin = 2.0
	_beams.add_child(glow)
