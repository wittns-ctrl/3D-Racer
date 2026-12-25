class_name StartLights
extends Node
## The red lights above the start line. They shine while the cars wait, and go out at GO.
## Add this below the gantry's model.

const LAMP: String = "lamp_red"

var _on: Material
var _off: StandardMaterial3D
var _surface: int = -1
var _is_red: bool = true

@onready var _gantry: MeshInstance3D = get_parent()


func _ready() -> void:
	for surface in _gantry.mesh.get_surface_count():
		if _gantry.mesh.surface_get_material(surface).resource_name == LAMP:
			_surface = surface
	_on = _gantry.mesh.surface_get_material(_surface)
	_off = _on.duplicate() as StandardMaterial3D
	_off.emission_enabled = false


func _physics_process(_delta: float) -> void:
	var is_red := get_tree().get_nodes_in_group("cars").any(func(car: Car) -> bool: return car.held)
	if is_red != _is_red:
		_is_red = is_red
		_gantry.set_surface_override_material(_surface, _on if is_red else _off)
