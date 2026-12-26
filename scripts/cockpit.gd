class_name Cockpit
extends Node3D
## Brings the view from the driver's seat to life: working instruments, a soft light so the
## dashboard isn't black against the bright road, the driver with hands on the wheel, and a complete interior for the cars whose
## model has none. FollowCamera adds it to the player's car and shows it only in that view,
## so it costs nothing in the others.

const LIGHT_ENERGY: float = 0.35
const LIGHT_RANGE: float = 1.9
const LIGHT_COLOR := Color(0.86, 0.92, 1.0)
## Where the light is, from the driver's eyes. It is on the other side in a car with the wheel
## on the right.
const LIGHT_PLACE := Vector3(-0.3, 0.12, -0.05)
## The picture of the instruments is this wide, in pixels.
const SCREEN_PIXELS: int = 640
## A bent screen is made of this many flat strips.
const SCREEN_STRIPS: int = 12

var car: Car
var spec: CarSpec

var _screen := SubViewport.new()
var _invisible := StandardMaterial3D.new()
## The parts of the model that are hidden in this view, and their material.
var _hidden_parts: Array[MeshInstance3D] = []
var _hidden_surfaces: Array[int] = []
var _shown_materials: Array[Material] = []
## The steering wheel of the model, when the interior brings a better one.
var _plain_wheel: Node3D
## The steering wheel you see.
var _wheel: Node3D


func set_up(new_car: Car) -> void:
	name = "Cockpit"
	car = new_car
	spec = car.spec if car.spec != null else CarList.get_car(0)
	_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_invisible.albedo_color = Color.TRANSPARENT
	_wheel = car.get_node("Visuals").find_child("SteeringWheel", true, false) as Node3D
	_add_light()
	if spec.interior != null and not spec.is_interior_always_shown:
		_add_interior()
	_add_instruments()
	_add_driver()
	_find_hidden_parts()
	hide()


## Drawing the instruments and hiding the driver are only needed in this view.
func turn_on(is_on: bool) -> void:
	visible = is_on
	(car.get_node("Visuals") as CarModel).show_tint(not is_on)
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_on else SubViewport.UPDATE_DISABLED
	if _plain_wheel != null:
		_plain_wheel.visible = not is_on
	_move_to_layer(CarLook.INSIDE_LAYER if is_on else CarLook.CAR_LAYER)
	for i in _hidden_parts.size():
		var part := _hidden_parts[i]
		var surface := _hidden_surfaces[i]
		var now := part.get_surface_override_material(surface)
		if is_on and now != _invisible:
			_shown_materials[i] = now
			part.set_surface_override_material(surface, _invisible)
		elif not is_on and now == _invisible:
			part.set_surface_override_material(surface, _shown_materials[i])


## The whole car, with everything in it.
func _move_to_layer(layer: int) -> void:
	var both := CarLook.CAR_LAYER | CarLook.INSIDE_LAYER
	# This node may not be in the car yet.
	for half: Node in [car.get_node("Visuals"), self]:
		for part: MeshInstance3D in half.find_children("*", "MeshInstance3D", true, false):
			if part.layers & both:
				part.layers = part.layers & ~both | layer


func _add_light() -> void:
	var light := OmniLight3D.new()
	light.light_color = LIGHT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	light.light_specular = 0.2
	light.light_cull_mask = CarLook.CAR_LAYER | CarLook.INSIDE_LAYER
	light.position = spec.cockpit_view + LIGHT_PLACE * Vector3(signf(spec.cockpit_view.x), 1.0, 1.0)
	add_child(light)


func _add_interior() -> void:
	var interior := spec.interior.instantiate() as Node3D
	add_child(interior)
	CarLook.improve(interior, self)
	for part: MeshInstance3D in interior.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var model := car.get_node("Visuals") as CarModel
	_plain_wheel = _wheel
	_wheel = interior.find_child("SteeringWheel", true, false) as Node3D
	model.add_steering_wheel(_wheel)


func _add_driver() -> void:
	var driver := Driver.new()
	driver.set_up(car, spec, _wheel)
	add_child(driver)


func _add_instruments() -> void:
	var shape := spec.gauges_size
	_screen.size = Vector2i(SCREEN_PIXELS, roundi(SCREEN_PIXELS * shape.y / shape.x))
	_screen.disable_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_screen)
	var gauges := Gauges.new()
	gauges.set_up(car, spec.gauges_style, spec.gauges_color)
	gauges.size = _screen.size
	_screen.add_child(gauges)

	var glass := MeshInstance3D.new()
	glass.mesh = _make_screen(shape, spec.gauges_bend)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _screen.get_texture()
	glass.material_override = material
	glass.layers = CarLook.CAR_LAYER
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = spec.gauges_place
	glass.rotation.x = deg_to_rad(spec.gauges_tilt)
	add_child(glass)


## A sheet that faces the driver. bend brings its sides closer, in metres.
func _make_screen(shape: Vector2, bend: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SCREEN_STRIPS + 1:
		var across := float(i) / SCREEN_STRIPS
		var from_middle := across * 2.0 - 1.0
		for up: float in [1.0, 0.0]:
			tool.set_uv(Vector2(across, 1.0 - up))
			# Left is +X, so the picture starts there.
			tool.add_vertex(Vector3(-from_middle * shape.x / 2.0, (up - 0.5) * shape.y,
					-bend * from_middle * from_middle))
	for i in SCREEN_STRIPS:
		for corner: int in [0, 2, 1, 1, 2, 3]:
			tool.add_index(i * 2 + corner)
	return tool.commit()


func _find_hidden_parts() -> void:
	for part: MeshInstance3D in car.get_node("Visuals").find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface)
			if material != null and material.resource_name in spec.hidden_from_seat:
				_hidden_parts.append(part)
				_hidden_surfaces.append(surface)
				_shown_materials.append(null)
