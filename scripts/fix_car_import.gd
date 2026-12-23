@tool
extends EditorScenePostImport
## Runs when Godot imports the car model. In the downloaded file, the faces of
## the right-hand wheels point inwards, so those wheels look hollow. The left
## and right wheels have the same shape, so the right ones reuse the left meshes.

## Right-hand part, and the left-hand part it copies: tyre, disc, rim, calipers.
const COPIES: Dictionary[String, String] = {
	"Object_4": "Object_87", "Object_5": "Object_88",
	"Object_6": "Object_89", "Object_7": "Object_90",
	"Object_9": "Object_14", "Object_10": "Object_15",
	"Object_11": "Object_16", "Object_12": "Object_17",
}


func _post_import(scene: Node) -> Object:
	for right_name in COPIES:
		var right := scene.find_child(right_name, true, false) as MeshInstance3D
		var left := scene.find_child(COPIES[right_name], true, false) as MeshInstance3D
		if right == null or left == null:
			push_error("Wheel part '%s' is missing from the car model." % right_name)
			continue
		right.mesh = left.mesh
	return scene
