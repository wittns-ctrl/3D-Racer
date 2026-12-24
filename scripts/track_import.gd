@tool
extends EditorScenePostImport
## Runs when a track model is imported. The start of each part's name says what
## it is: Road, Ground and Solid can be driven on or hit. Decal is paint and tyre
## marks, and Decor is things like trees, which cars go through.


func _post_import(scene: Node) -> Object:
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var is_road := part.name.begins_with("Road")
		var is_ground := part.name.begins_with("Ground")
		if is_road or is_ground or part.name.begins_with("Solid"):
			_make_solid(scene, part, is_road)
		if is_road or is_ground or part.name.begins_with("Decal"):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene


func _make_solid(scene: Node, part: MeshInstance3D, is_road: bool) -> void:
	var shape := part.mesh.create_trimesh_shape()
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.name = "Body"
	if is_road:
		body.add_to_group(ModelTrack.ROAD_GROUP, true)
	part.add_child(body)
	body.add_child(collision)
	body.owner = scene
	collision.owner = scene
