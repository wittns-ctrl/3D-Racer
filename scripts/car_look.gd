class_name CarLook
## Makes the materials of a car model look real: layered paint, matt tyres, brushed
## brake discs, shiny chrome, and lamps that shine. The models come from different
## people, so the lists below say what each material is called.
## It is only for looks. CarModel and TrafficCar use it.

const PAINT_SHADER: Shader = preload("res://shaders/car_paint.gdshader")
const LAMP_SHADER: Shader = preload("res://shaders/car_lamps.gdshader")

## Roughness of rubber and metal parts, by the name of their material.
const TIRE_ROUGHNESS: float = 0.8
const TIRES: Array[String] = ["rubber", "TireMaterial", "sidetyre", "tire", "Tire"]
const DISC_ROUGHNESS: float = 0.34
const DISCS: Array[String] = ["brake_disc", "Brake_Disc", "disk.001", "lMAT_Disk1"]
const CHROME_ROUGHNESS: float = 0.08
const CHROME: Array[String] = ["Chrome", "Chrom"]

## Materials that are one lamp from edge to edge.
const WHOLE_LAMPS: Array[String] = [
	"GlassRed", "Tail_Lights_Red_Cover", "Tail_Lights_Red_Cover_2", "Main_Headlight_Lens",
	"red_glass", "wmit_red", "emit", "rearlight", "light", "Material.006", "Light_RED",
	"Material.003", "mat_306", "AR3DMat_PBR_Light_Cool_White",
]
## Materials with a picture of all the lamps, both red and white.
const LAMP_PICTURES: Array[String] = [
	"lights", "LightA", "bBMW_M4CompetitionG82TNR0_2021LightA_Material1", "lMAT_Lights1",
	"MI_Mercedes_AMG_GT3_Evo_Lights",
]

## Cars are drawn on this layer, so the shadow under a car doesn't darken the car.
const CAR_LAYER: int = 2
const SHADOW_DARKNESS: float = 0.8

## The better version of each material, made once and shared by every car.
static var _made: Dictionary[Material, Material] = {}
static var _shadow_picture: ImageTexture
static var _shade: ImageTexture


## Improves every material of a model. Returns the parts that have lamps.
static func improve(model: Node3D, car: Node3D) -> Array[MeshInstance3D]:
	var lamps: Array[MeshInstance3D] = []
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.layers = CAR_LAYER
		var has_lamp := false
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface) as BaseMaterial3D
			if old == null:
				continue
			if not _made.has(old):
				_made[old] = _improve_material(old)
			if _made[old] != old:
				part.set_surface_override_material(surface, _made[old])
				has_lamp = has_lamp or _is_lamp(old)
		if has_lamp:
			lamps.append(part)
			var place := _get_place_in(part, car)
			part.set_instance_shader_parameter(&"forwards", Vector4(
					place.basis.x.z, place.basis.y.z, place.basis.z.z, place.origin.z))
	return lamps


static func set_braking(lamps: Array[MeshInstance3D], amount: float) -> void:
	for part in lamps:
		part.set_instance_shader_parameter(&"braking", amount)


## A soft dark patch on the road under a car, so it doesn't seem to float.
static func add_shadow(car: Node3D, low: Vector3, high: Vector3) -> Decal:
	var shadow := Decal.new()
	shadow.name = "ContactShadow"
	shadow.texture_albedo = _get_shadow_picture()
	shadow.texture_orm = _shade
	shadow.modulate = Color(0.0, 0.0, 0.0, SHADOW_DARKNESS)
	# It fades with height, so it disappears when the car jumps.
	shadow.size = Vector3((high.x - low.x) * 1.35, 0.8, (high.z - low.z) * 1.16)
	shadow.position = Vector3(0.0, 0.15, (high.z + low.z) / 2.0)
	shadow.upper_fade = 0.0001
	shadow.lower_fade = 1.5
	shadow.cull_mask = 1
	shadow.distance_fade_enabled = true
	shadow.distance_fade_begin = 70.0
	shadow.distance_fade_length = 20.0
	# The car may still be busy adding its own parts.
	car.add_child.call_deferred(shadow)
	return shadow


static func _improve_material(old: BaseMaterial3D) -> Material:
	var name := old.resource_name
	if name.begins_with("paint"):
		return _make_paint(old)
	var new := old.duplicate() as BaseMaterial3D
	if name in TIRES:
		new.metallic = 0.0
		new.roughness = TIRE_ROUGHNESS
	elif name in DISCS:
		new.roughness = DISC_ROUGHNESS
		new.metallic = 1.0
	elif name in CHROME:
		new.metallic = 1.0
		new.roughness = CHROME_ROUGHNESS
	elif _is_lamp(old):
		new.next_pass = _make_lamp(old)
	else:
		return old
	return new


static func _make_paint(old: BaseMaterial3D) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.resource_name = old.resource_name
	paint.shader = PAINT_SHADER
	paint.set_shader_parameter("paint_color", old.albedo_color)
	if old.albedo_texture != null:
		paint.set_shader_parameter("picture", old.albedo_texture)
	return paint


static func _make_lamp(old: BaseMaterial3D) -> ShaderMaterial:
	var lamp := ShaderMaterial.new()
	lamp.shader = LAMP_SHADER
	var is_whole := old.resource_name in WHOLE_LAMPS
	lamp.set_shader_parameter("is_all_lamp", is_whole)
	if not is_whole and old.albedo_texture != null:
		lamp.set_shader_parameter("picture", old.albedo_texture)
	return lamp


static func _is_lamp(material: Material) -> bool:
	return material.resource_name in WHOLE_LAMPS or material.resource_name in LAMP_PICTURES


static func _get_place_in(part: Node3D, car: Node3D) -> Transform3D:
	var place := part.transform
	var parent := part.get_parent() as Node3D
	while parent != null and parent != car:
		place = parent.transform * place
		parent = parent.get_parent() as Node3D
	return place


## A dark rectangle with soft edges.
static func _get_shadow_picture() -> ImageTexture:
	if _shadow_picture == null:
		var image := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var side := (Vector2(x + 0.5, y + 0.5) / 32.0 - Vector2.ONE).abs()
				var outside := (side - Vector2(0.55, 0.72)).max(Vector2.ZERO) / Vector2(0.45, 0.28)
				var dark := 1.0 - smoothstep(0.0, 1.0, outside.length())
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, dark))
		image.generate_mipmaps()
		_shadow_picture = ImageTexture.create_from_image(image)
		# No light from the sky (red) and rough (green), so puddles don't shine under a car.
		var shade := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		shade.fill(Color(0.0, 1.0, 0.0, 1.0))
		_shade = ImageTexture.create_from_image(shade)
	return _shadow_picture
