class_name CarLook
## Makes the materials of a car model look real: layered paint, matt tyres, brushed
## brake discs, shiny chrome, and lamps that shine. The models come from different
## people, so the lists below say what each material is called.
## It is only for looks. CarModel and TrafficCar use it.

const PAINT_SHADER: Shader = preload("res://shaders/car_paint.gdshader")
const TWO_SIDED_PAINT_SHADER: Shader = preload("res://shaders/car_paint_two_sided.gdshader")
const LAMP_SHADER: Shader = preload("res://shaders/car_lamps.gdshader")

## The painted pictures on the bodies of the racing cars.
const LIVERIES: Array[String] = ["MI_Mercedes_AMG_GT3_Evo_Livery", "mat_607"]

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
	"Material.003", "mat_306", "AR3DMat_PBR_Light_Cool_White", "huracan_headlight", "huracan_tail",
	"supra_headlight",
]
## Materials with a picture of all the lamps, both red and white.
const LAMP_PICTURES: Array[String] = [
	"lights", "LightA", "bBMW_M4CompetitionG82TNR0_2021LightA_Material1", "lMAT_Lights1",
	"MI_Mercedes_AMG_GT3_Evo_Lights", "audi_details", "rally_tail", "rally_headlight", "rally_fog",
	"cutlass_lamps", "kia_tail", "kia_tail_middle", "fxx_lamps", "leaf_lamps",
	"viper_lamps", "rx7_lamps", "db12_lamps", "db12_glow",
	"p1_headlights", "p1_taillights", "supra_tail", "gtr_lamps",
]

## Cars are drawn on this layer.
const CAR_LAYER: int = 2
## The player's car is on this layer instead while you sit in it. The lamps of the other cars
## leave it out, because their light has no shadows and would shine through the body.
const INSIDE_LAYER: int = 16
const SHADOW_SHADER: Shader = preload("res://shaders/car_shadow.gdshader")
## Godot draws distant things with fewer triangles. Cars keep this many times more of them
## than the rest: the player's car always looks whole, the others while they are near.
const PLAYER_DETAIL: float = 6.0
const RIVAL_DETAIL: float = 2.5
## After the rubber on the road, and before the smoke.
const SHADOW_PRIORITY: int = 1
## Further away than this, in metres, the shadow is too small to see.
const SHADOW_DISTANCE: float = 90.0

## The better version of each material, made once and shared by every car.
static var _made: Dictionary[Material, Material] = {}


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
			var place := get_place_in(part, car)
			part.set_instance_shader_parameter(&"forwards", Vector4(
					place.basis.x.z, place.basis.y.z, place.basis.z.z, place.origin.z))
	return lamps


static func set_braking(lamps: Array[MeshInstance3D], amount: float) -> void:
	for part in lamps:
		part.set_instance_shader_parameter(&"braking", amount)


## Switches the lamps on (1) or off (0). The brake lights always work.
static func set_lights(lamps: Array[MeshInstance3D], amount: float) -> void:
	for part in lamps:
		part.set_instance_shader_parameter(&"lit", amount)


## Draws every part of a car with more triangles than Godot would choose. See PLAYER_DETAIL.
static func keep_detail(car: Node3D, times: float) -> void:
	for part: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		part.lod_bias = times


## A soft dark patch on the road under a car, so it doesn't seem to float. front and rear
## are the middles of the left wheels. car can be any node in the middle of the car.
static func add_shadow(car: Node3D, low: Vector3, high: Vector3, front: Vector3,
		rear: Vector3) -> MeshInstance3D:
	var middle := (high.z + low.z) / 2.0
	var box := BoxMesh.new()
	box.size = Vector3(high.x - low.x + 0.9, 0.7, high.z - low.z + 0.9)
	var material := ShaderMaterial.new()
	material.shader = SHADOW_SHADER
	material.render_priority = SHADOW_PRIORITY
	material.set_shader_parameter("half_size", Vector2(high.x - low.x, high.z - low.z) / 2.0)
	material.set_shader_parameter("front_tire", Vector2(absf(front.x), front.z - middle))
	material.set_shader_parameter("rear_tire", Vector2(absf(rear.x), rear.z - middle))
	box.material = material
	var shadow := MeshInstance3D.new()
	shadow.name = "ContactShadow"
	shadow.mesh = box
	shadow.position.z = middle
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.visibility_range_end = SHADOW_DISTANCE
	car.add_child(shadow)
	return shadow


static func _improve_material(old: BaseMaterial3D) -> Material:
	var name := old.resource_name
	if name.begins_with("paint") or name in LIVERIES:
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
	paint.shader = (TWO_SIDED_PAINT_SHADER if old.cull_mode == BaseMaterial3D.CULL_DISABLED
			and old.resource_name in LIVERIES else PAINT_SHADER)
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


## Where a part of the model is, seen from the car or from a wheel.
static func get_place_in(part: Node3D, car: Node3D) -> Transform3D:
	if part == car:
		return Transform3D.IDENTITY
	var place := part.transform
	var parent := part.get_parent() as Node3D
	while parent != null and parent != car:
		place = parent.transform * place
		parent = parent.get_parent() as Node3D
	return place
