class_name DayAndNight
extends Node
## Turns the day of the Daylight scene into night, with a moon, stars and dark blue air.
## Everything in the group "night" gets a call to set_night(), such as the street lamps.

@export var world: WorldEnvironment
@export var sun: DirectionalLight3D

@export_group("Night")
## Brightness of the sky, which also lights everything a little.
@export_range(0.0, 1.0, 0.01) var sky_brightness: float = 0.6
@export var moon_color: Color = Color(0.6, 0.72, 1.0)
@export_range(0.0, 2.0, 0.01) var moon_energy: float = 0.5
## How high the moon stands, and in which direction.
@export_range(5.0, 90.0, 1.0, "suffix:°") var moon_height: float = 38.0
@export_range(-180.0, 180.0, 1.0, "suffix:°") var moon_direction: float = 150.0
@export var fog_color: Color = Color(0.1, 0.14, 0.24)
@export_range(0.0, 1.0, 0.01) var fog_energy: float = 0.35
## Smoke isn't lit by lamps, so at night it has to be darker.
@export var smoke_color: Color = Color(0.2, 0.21, 0.24)

const GROUP: StringName = &"night"

## True while it is night on the screen.
static var is_night: bool = false

var _smoke: StandardMaterial3D = preload("res://materials/car/smoke.tres")
var _day: Dictionary[String, Variant] = {}


## This runs before anything in the scene is ready, so everything starts in the right light.
func _enter_tree() -> void:
	var environment := world.environment
	_day = {
		"basis": sun.basis, "color": sun.light_color, "energy": sun.light_energy,
		"fog_color": environment.fog_light_color, "fog_energy": environment.fog_light_energy,
		"scatter": environment.fog_sun_scatter,
	}
	is_night = GameSettings.is_night()
	_apply()


## For the menu, where the time changes while you look at it.
func set_night(night: bool) -> void:
	if night == is_night:
		return
	is_night = night
	_apply()
	get_tree().call_group(GROUP, "set_night", night)


func _apply() -> void:
	var environment := world.environment
	var sky := environment.sky.sky_material as ShaderMaterial
	sky.set_shader_parameter("night", sky_brightness if is_night else 0.0)
	RenderingServer.global_shader_parameter_set(&"night", 1.0 if is_night else 0.0)
	_smoke.albedo_color = smoke_color if is_night else Color.WHITE
	if is_night:
		sun.basis = Basis.from_euler(Vector3(deg_to_rad(-moon_height), deg_to_rad(moon_direction), 0.0))
		sun.light_color = moon_color
		sun.light_energy = moon_energy
		environment.fog_light_color = fog_color
		environment.fog_light_energy = fog_energy
		environment.fog_sun_scatter = 0.0
	else:
		sun.basis = _day.basis
		sun.light_color = _day.color
		sun.light_energy = _day.energy
		environment.fog_light_color = _day.fog_color
		environment.fog_light_energy = _day.fog_energy
		environment.fog_sun_scatter = _day.scatter
