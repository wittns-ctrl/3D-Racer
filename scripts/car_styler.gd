class_name CarStyler
## Puts a CarStyle on the model of a car. Which materials are the rims, the calipers and the
## paint is in the Style group of each CarSpec.

const WHEEL_SHADER: Shader = preload("res://shaders/car_wheel.gdshader")
const GLASS: String = "glass"
## Metallic, roughness, varnish, roughness of the varnish, and flakes of every finish.
const FINISHES: Array[Array] = [
	[0.5, 0.36, 1.0, 0.03, 0.025], [0.75, 0.32, 1.0, 0.03, 0.07], [0.45, 0.38, 1.0, 0.03, 0.045],
	[0.45, 0.46, 0.3, 0.38, 0.015], [0.05, 0.72, 0.0, 0.5, 0.0]]
const PEARL: int = 2


## Changes the model. wheels are the visible wheels with their physics parts. Returns the
## tinted windows, which have to be clear when you sit inside.
static func apply(style: CarStyle, spec: CarSpec, model: CarModel, wheels: Array) -> Array[TintedWindow]:
	var windows: Array[TintedWindow] = []
	if style.is_original():
		return windows
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface)
			if old == null:
				continue
			if old.resource_name.begins_with("paint") or old.resource_name in CarLook.LIVERIES:
				part.set_surface_override_material(surface, _make_paint(old as ShaderMaterial, style, spec, part, model))
			elif old.resource_name == GLASS and style.choices[CarStyle.Part.WINDOWS] > 0:
				windows.append(_tint(part, surface, old as BaseMaterial3D, style))
	for wheel: CarModel.WheelVisual in wheels:
		_style_wheel(wheel, style, spec)
		if wheel.caliper != null:
			_style_caliper(wheel.caliper, style, spec)
	return windows


static func _make_paint(old: ShaderMaterial, style: CarStyle, spec: CarSpec, part: Node3D,
		model: Node3D) -> ShaderMaterial:
	var paint := old.duplicate() as ShaderMaterial
	var color := style.get_color(CarStyle.Part.PAINT)
	if color.a > 0.0:
		if spec.paint_key.a > 0.0:
			# Only the main colour of the picture changes, so the logos stay.
			paint.set_shader_parameter("key_color", spec.paint_key)
			paint.set_shader_parameter("new_color", color)
		else:
			paint.set_shader_parameter("paint_color", color)
	var finish := style.choices[CarStyle.Part.FINISH]
	var names: Array[String] = ["metallic", "roughness", "varnish", "varnish_roughness", "flake_strength"]
	for i in names.size():
		paint.set_shader_parameter(names[i], FINISHES[finish][i])
	paint.set_shader_parameter("pearl", 1.0 if finish == PEARL else 0.0)
	paint.set_shader_parameter("stripes", style.choices[CarStyle.Part.STRIPES])
	paint.set_shader_parameter("stripe_color", style.get_color(CarStyle.Part.STRIPE_COLOR))
	paint.set_shader_parameter("to_car", Projection(CarLook.get_place_in(part, model)))
	return paint


static func _tint(part: MeshInstance3D, surface: int, old: BaseMaterial3D, style: CarStyle) -> TintedWindow:
	var tinted := old.duplicate() as BaseMaterial3D
	var strength := CarStyle.WINDOWS[style.choices[CarStyle.Part.WINDOWS]]
	tinted.albedo_texture = null
	tinted.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tinted.albedo_color = Color(0.012, 0.013, 0.015, strength)
	return TintedWindow.new(part, surface, tinted)


## Colours the rim, and draws the line on the side of the tyre.
static func _style_wheel(wheel: CarModel.WheelVisual, style: CarStyle, spec: CarSpec) -> void:
	var rim := style.get_color(CarStyle.Part.RIMS)
	var line := style.get_color(CarStyle.Part.TYRE_LINE)
	if rim.a == 0.0 and line.a == 0.0:
		return
	var radius := wheel.physics.wheel_radius
	var edge := spec.rim_edge * radius
	if edge == 0.0:
		edge = _find_rim_edge(wheel.spinning, spec, radius)
	for part: MeshInstance3D in get_parts(wheel.spinning):
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface) as BaseMaterial3D
			if old == null or old.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var is_rim := old.resource_name in spec.rims
			if is_rim and rim.a == 0.0 and spec.rim_edge == 0.0:
				continue
			if not is_rim and line.a == 0.0:
				continue
			var new := _make_wheel_material(old)
			new.set_shader_parameter("to_wheel", Projection(CarLook.get_place_in(part, wheel.spinning)))
			new.set_shader_parameter("outside", signf(wheel.physics.position.x))
			new.set_shader_parameter("edge", edge)
			new.set_shader_parameter("tyre", radius)
			new.set_shader_parameter("line_color", line)
			if is_rim:
				new.set_shader_parameter("new_color", rim)
				# A picture with the whole wheel: only the front of the rim gets paint.
				new.set_shader_parameter("rim_depth", spec.rim_depth if spec.rim_edge > 0.0 else -1.0)
			part.set_surface_override_material(surface, new)


static func _style_caliper(caliper: Node3D, style: CarStyle, spec: CarSpec) -> void:
	var color := style.get_color(CarStyle.Part.CALIPERS)
	if color.a == 0.0:
		return
	for part: MeshInstance3D in get_parts(caliper):
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface) as BaseMaterial3D
			if old == null or old.resource_name not in spec.calipers:
				continue
			var new := _make_wheel_material(old)
			new.set_shader_parameter("new_color", color)
			new.set_shader_parameter("key_color", spec.caliper_key)
			new.set_shader_parameter("is_caliper", true)
			part.set_surface_override_material(surface, new)


## In some models the wheel itself is a part, and in others it holds the parts.
static func get_parts(node: Node3D) -> Array[Node]:
	var parts := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		parts.append(node)
	return parts


## The same material, in the shader that can change its colours.
static func _make_wheel_material(old: BaseMaterial3D) -> ShaderMaterial:
	var new := ShaderMaterial.new()
	new.resource_name = old.resource_name
	new.shader = WHEEL_SHADER
	new.set_shader_parameter("old_color", old.albedo_color)
	new.set_shader_parameter("metallic", old.metallic)
	new.set_shader_parameter("roughness", old.roughness)
	if old.albedo_texture != null:
		new.set_shader_parameter("picture", old.albedo_texture)
	if old.normal_enabled and old.normal_texture != null:
		new.set_shader_parameter("normal_picture", old.normal_texture)
	return new


## How far the rim reaches from the middle of the wheel.
static func _find_rim_edge(wheel: Node3D, spec: CarSpec, radius: float) -> float:
	var edge := 0.0
	for part: MeshInstance3D in get_parts(wheel):
		var place := CarLook.get_place_in(part, wheel)
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if material == null or material.resource_name not in spec.rims:
				continue
			for point: Vector3 in part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var spot := place * point
				edge = maxf(edge, Vector2(spot.y, spot.z).length())
	return clampf(edge, radius * 0.6, radius * 0.9)
