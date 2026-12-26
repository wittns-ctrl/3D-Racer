class_name CarDamage
extends Node
## Bends and scratches a car at the spot where it was hit. It is only for looks: a damaged car
## drives like a new one. Each hit is a dent with a place, a size and a direction. The dents
## of all cars are in one small picture, and the shaders of the bodywork
## (car_damage.gdshaderinc) push the metal in. So a crash costs no time. A restart repairs the car.
## Bending materials are slower to draw, so a car only wears them from its first hit on.

@export var car: RigidBody3D
@export_group("Dents")
## A hit that changes the car's speed by less than this in one moment only scratches it.
@export_range(1.0, 30.0, 0.5, "suffix:km/h") var smallest_hit: float = 3.0
## How deep a dent gets for each km/h of a hit, in metres. Higher = softer cars.
@export_range(0.0, 0.02, 0.0005) var softness: float = 0.007
## The deepest dents in the front and the back.
@export_range(0.0, 0.5, 0.01, "suffix:m") var deepest_end: float = 0.36
## The deepest dents in the doors and the roof. The driver sits behind them.
@export_range(0.0, 0.3, 0.01, "suffix:m") var deepest_side: float = 0.15
## How wide the smallest dent is, from its middle to its edge.
@export_range(0.1, 1.0, 0.05, "suffix:m") var smallest_size: float = 0.4

@export_group("Scratches")
## How quickly the paint comes off while the car slides along something. 0 = never.
@export_range(0.0, 0.2, 0.005) var scraping: float = 0.03

const PART_CODE: ShaderInclude = preload("res://shaders/car_part.gdshaderinc")
## Room in the picture. A car that has more dents than this forgets the smallest one.
const MOST_DENTS: int = 12
const MOST_CARS: int = 40
## A hit this close to an old dent makes that one bigger, in metres.
const SAME_PLACE: float = 0.4
## Bumpers are not higher than this, in metres. The crash shapes of the cars are.
const BUMPER_HEIGHT: float = 0.6
## Sliding slower than this doesn't scratch, in m/s.
const SCRAPE_SPEED: float = 3.0


class Dent:
	var place: Vector3
	var push: Vector3
	var size: float
	var scratches: float


static var _picture: Image
static var _texture: ImageTexture
static var _free_rows: Array[int] = []
## The bending version of each kind of shader, made once.
static var _shaders: Dictionary[String, Shader] = {}

## The bending version of each material of this car, and the other way round.
var _bending: Dictionary[Material, Material] = {}
var _normal: Dictionary[Material, Material] = {}
var _parts: Array[MeshInstance3D] = []
var _windows: Array[TintedWindow] = []
var _is_bending: bool = false
## The car wears the bending materials for the first few frames, so the graphics card has them
## ready before a crash.
var _frames_to_prepare: int = 4

var _dents: Array[Dent] = []
var _row: int = -1
var _last_velocity: Vector3
var _last_position: Vector3


func _ready() -> void:
	# A car in the menu is only looked at.
	if car is Car and not car.freeze:
		var model := car.get_node("Visuals") as CarModel
		_windows = model.get_windows()
		add_parts(model.get_body_parts())
		add_to_group("restartable")
	restart()


func _exit_tree() -> void:
	if _row >= 0:
		_dents.clear()
		_draw()
		_free_rows.append(_row)
		_row = -1


## These parts of the car bend from now on.
func add_parts(parts: Array[MeshInstance3D]) -> void:
	if _row < 0:
		_take_row()
	for part in parts:
		_parts.append(part)
		var place := CarLook.get_place_in(part, car)
		var to_car := place.basis.transposed()
		part.set_instance_shader_parameter(&"dent_x", _join(to_car.x, place.origin.x))
		part.set_instance_shader_parameter(&"dent_y", _join(to_car.y, place.origin.y))
		part.set_instance_shader_parameter(&"dent_z", _join(to_car.z, place.origin.z))
		part.set_instance_shader_parameter(&"dent_row", float(_row))
	_wear(true)


## Repairs the car.
func restart() -> void:
	_last_velocity = car.linear_velocity
	_last_position = car.global_position
	if not _dents.is_empty():
		_dents.clear()
		_draw()


## How many dents and scratched places the car has.
func count_dents() -> int:
	return _dents.size()


func _process(_delta: float) -> void:
	_frames_to_prepare -= 1
	if _frames_to_prepare <= 0:
		_wear(not _dents.is_empty())
		set_process(false)


func _physics_process(delta: float) -> void:
	var velocity := car.linear_velocity
	var change := (velocity - _last_velocity).length() * 3.6
	# Putting the car somewhere else also changes its speed, but that is no crash.
	var expected_move := maxf(_last_velocity.length(), velocity.length()) * delta
	var was_moved := car.global_position.distance_to(_last_position) > expected_move + 0.3
	_last_velocity = velocity
	_last_position = car.global_position
	if not GameSettings.damage and not _dents.is_empty():
		# It was switched off in the pause menu.
		restart()
	if not GameSettings.damage or _row < 0 or car.freeze or was_moved or car.get_contact_count() == 0:
		return
	var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
	var to_car := car.global_transform.affine_inverse()
	var is_changed := false
	for i in state.get_contact_count():
		var place := to_car * state.get_contact_local_position(i)
		var push := to_car.basis * state.get_contact_local_normal(i)
		# Always into the car.
		if push.dot(Vector3(0.0, 0.6, clampf(place.z, -1.0, 1.0)) - place) < 0.0:
			push = -push
		if push.y > 0.6:
			# The car stands on this.
			continue
		if absf(push.y) < 0.5:
			place.y = minf(place.y, BUMPER_HEIGHT)
		var sliding := (state.get_contact_local_velocity_at_position(i)
				- state.get_contact_collider_velocity_at_position(i)).length()
		var scratches := scraping * sliding * delta if sliding > SCRAPE_SPEED else 0.0
		var depth := maxf(change - smallest_hit, 0.0) * softness
		if depth + scratches > 0.0:
			_add_dent(place, push, depth, scratches + depth * 2.0)
			is_changed = true
	if is_changed:
		_draw()


func _add_dent(place: Vector3, direction: Vector3, depth: float, scratches: float) -> void:
	var dent := _find_dent(place)
	if dent == null:
		dent = Dent.new()
		dent.place = place
		# Scratches need to know which side was hit.
		dent.push = direction * 0.002
		_dents.append(dent)
	var share := absf(direction.z)
	dent.push = (dent.push + direction * depth).limit_length(lerpf(deepest_side, deepest_end, share))
	dent.scratches = minf(dent.scratches + scratches, 1.0)
	dent.size = smallest_size + dent.push.length() * 1.8


## The old dent at this place, or null if there is none yet.
func _find_dent(place: Vector3) -> Dent:
	var smallest: Dent = null
	for dent in _dents:
		if dent.place.distance_to(place) < SAME_PLACE:
			return dent
		if smallest == null or _get_damage(dent) < _get_damage(smallest):
			smallest = dent
	if _dents.size() >= MOST_DENTS:
		_dents.erase(smallest)
	return null


func _get_damage(dent: Dent) -> float:
	return dent.push.length() * 5.0 + dent.scratches


## Puts the bending materials on the car, or the normal ones.
func _wear(bending: bool) -> void:
	if bending == _is_bending:
		return
	_is_bending = bending
	var change := _get_bending if bending else _get_normal
	for window in _windows:
		window.change_materials(change)
	for part in _parts:
		for surface in part.mesh.get_surface_count():
			var now := part.get_active_material(surface)
			var wanted := change.call(now) as Material
			if wanted != now:
				part.set_surface_override_material(surface, wanted)


## Writes this car's dents into the picture.
func _draw() -> void:
	if _frames_to_prepare <= 0:
		_wear(not _dents.is_empty())
	_picture.set_pixel(0, _row, Color(_dents.size(), 0.0, 0.0, 0.0))
	for i in _dents.size():
		var dent := _dents[i]
		_picture.set_pixel(1 + i * 2, _row, Color(dent.place.x, dent.place.y, dent.place.z, dent.size))
		_picture.set_pixel(2 + i * 2, _row, Color(dent.push.x, dent.push.y, dent.push.z, dent.scratches))
	_texture.update(_picture)


func _take_row() -> void:
	if _picture == null:
		_picture = Image.create_empty(1 + MOST_DENTS * 2, MOST_CARS, false, Image.FORMAT_RGBAF)
		_texture = ImageTexture.create_from_image(_picture)
		for i in MOST_CARS:
			_free_rows.append(i)
	if not _free_rows.is_empty():
		_row = _free_rows.pop_front()


func _join(way: Vector3, last: float) -> Vector4:
	return Vector4(way.x, way.y, way.z, last)


func _get_normal(material: Material) -> Material:
	return _normal.get(material, material)


## The same material, but it can bend.
func _get_bending(old: Material) -> Material:
	if old == null or _normal.has(old):
		return old
	if not _bending.has(old):
		var new := _copy_material(old as BaseMaterial3D) if old is BaseMaterial3D \
				else _copy_shader_material(old as ShaderMaterial)
		new.set_shader_parameter("dents", _texture)
		_bending[old] = new
		_normal[new] = old
		if old.next_pass != null:
			# The light of the lamps.
			new.next_pass = _get_bending(old.next_pass)
	if old is ShaderMaterial and (old as ShaderMaterial).get_shader_parameter("paint_color") != null:
		# Cars in the traffic get a new colour each time.
		(_bending[old] as ShaderMaterial).set_shader_parameter("paint_color",
				(old as ShaderMaterial).get_shader_parameter("paint_color"))
	return _bending[old]


## Paint and lamps have their own shaders, which bend when CAN_BEND is set.
static func _copy_shader_material(old: ShaderMaterial) -> ShaderMaterial:
	var new := old.duplicate() as ShaderMaterial
	var code := old.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define CAN_BEND\n")
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	new.shader = _shaders[code]
	return new


static func _copy_material(old: BaseMaterial3D) -> ShaderMaterial:
	var new := ShaderMaterial.new()
	new.resource_name = old.resource_name
	new.render_priority = old.render_priority
	new.shader = _get_shader(old)
	new.set_shader_parameter("albedo_color", old.albedo_color)
	new.set_shader_parameter("albedo_texture", old.albedo_texture)
	new.set_shader_parameter("metallic", old.metallic)
	new.set_shader_parameter("roughness", old.roughness)
	new.set_shader_parameter("specular", old.metallic_specular)
	new.set_shader_parameter("uv_scale", old.uv1_scale)
	new.set_shader_parameter("uv_offset", old.uv1_offset)
	if old.metallic_texture != null:
		new.set_shader_parameter("metallic_texture", old.metallic_texture)
		new.set_shader_parameter("metallic_channel", _get_channel(old.metallic_texture_channel))
	if old.roughness_texture != null:
		new.set_shader_parameter("roughness_texture", old.roughness_texture)
		new.set_shader_parameter("roughness_channel", _get_channel(old.roughness_texture_channel))
	if old.normal_enabled:
		new.set_shader_parameter("normal_texture", old.normal_texture)
		new.set_shader_parameter("normal_scale", old.normal_scale)
	if old.emission_enabled:
		new.set_shader_parameter("emission", old.emission)
		new.set_shader_parameter("emission_texture", old.emission_texture)
		new.set_shader_parameter("emission_energy", old.emission_energy_multiplier)
		new.set_shader_parameter("emission_multiplies", old.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY)
	if old.clearcoat_enabled:
		new.set_shader_parameter("varnish", old.clearcoat)
		new.set_shader_parameter("varnish_roughness", old.clearcoat_roughness)
	if old.ao_enabled:
		new.set_shader_parameter("ao_texture", old.ao_texture)
		new.set_shader_parameter("ao_channel", _get_channel(old.ao_texture_channel))
		new.set_shader_parameter("ao_light", old.ao_light_affect)
	new.set_shader_parameter("alpha_scissor", old.alpha_scissor_threshold)
	return new


## The shader for this kind of material. Many materials share one.
static func _get_shader(old: BaseMaterial3D) -> Shader:
	var modes: Array[String] = [["cull_back", "cull_front", "cull_disabled"][old.cull_mode]]
	var words: Array[String] = []
	match old.blend_mode:
		BaseMaterial3D.BLEND_MODE_ADD:
			modes.append("blend_add")
		BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA:
			modes.append("blend_premul_alpha")
	match old.transparency:
		BaseMaterial3D.TRANSPARENCY_ALPHA:
			words.append("HAS_ALPHA")
		BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			words.append("HAS_ALPHA")
			modes.append("depth_prepass_alpha")
		BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			words.append("HAS_SCISSOR")
	if old.normal_enabled and old.normal_texture != null:
		words.append("HAS_NORMAL_MAP")
	if old.emission_enabled:
		words.append("HAS_EMISSION")
	if old.clearcoat_enabled:
		words.append("HAS_VARNISH")
	if old.ao_enabled and old.ao_texture != null:
		words.append("HAS_AO")
	if old.vertex_color_use_as_albedo:
		words.append("HAS_VERTEX_COLOR")
	if old.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
		words.append("FILTER filter_linear_mipmap_anisotropic")
	var code := "shader_type spatial;\nrender_mode %s;\n" % ", ".join(modes)
	for word in words:
		code += "#define %s\n" % word
	code += "#include \"%s\"\n" % PART_CODE.resource_path
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	return _shaders[code]


static func _get_channel(channel: BaseMaterial3D.TextureChannel) -> Vector4:
	if channel == BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE:
		return Vector4(0.333333, 0.333333, 0.333333, 0.0)
	var picked := Vector4.ZERO
	picked[channel] = 1.0
	return picked
