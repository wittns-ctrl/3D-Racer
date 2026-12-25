class_name TintedWindow
extends RefCounted
## One piece of a car's glass, clear and with the tint the player chose.

var _part: MeshInstance3D
var _surface: int
var _clear: Material
var _tinted: Material


func _init(part: MeshInstance3D, surface: int, tinted: Material) -> void:
	_part = part
	_surface = surface
	_clear = part.get_active_material(surface)
	_tinted = tinted
	show_tint(true)


func show_tint(is_tinted: bool) -> void:
	_part.set_surface_override_material(_surface, _tinted if is_tinted else _clear)
