@tool
extends EditorScenePostImport
## Runs when Godot imports one of the cars. Gives the body a layer of shiny
## clear varnish, which the model files can't describe in a way Godot reads. It also cuts
## out the steering wheel, so it can turn.

## Materials that get varnish: plain paint, and the AMG's printed colours. The
## Mustang GT3 can't have it: its faces point inwards, which turns it to chrome.
const VARNISHED: Array[String] = ["paint", "Livery"]


func _post_import(scene: Node) -> Object:
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if material == null:
				continue
			for word in VARNISHED:
				if material.resource_name.contains(word):
					material.clearcoat_enabled = true
					material.clearcoat = 1.0
					material.clearcoat_roughness = 0.03
	SteeringWheelCutter.cut(scene, get_source_file().get_file().get_basename())
	return scene
