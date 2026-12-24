class_name Vibration
extends Node
## Shakes the gamepad when the car crashes, slides or drives on grass. It does
## nothing while the player is using the keyboard.

@export var car: Car
@export_range(0.0, 1.0, 0.05) var slide_strength: float = 0.35
@export_range(0.0, 1.0, 0.05) var grass_strength: float = 0.4
## A hit this hard shakes as strongly as possible.
@export_range(10.0, 150.0, 1.0, "suffix:km/h") var hardest_hit: float = 50.0

## Each shake is this long, and is renewed while it is needed. So it stops by
## itself when the game is paused.
const SHAKE_TIME: float = 0.15
## How quickly a crash fades away, per second.
const CRASH_FADE: float = 2.5

## The two motors, from 0 to 1. The light one buzzes and the heavy one thumps.
var light: float = 0.0
var heavy: float = 0.0

var _crash: float = 0.0
var _wait: float = 0.0
## The gamepad in use, or -1 for the keyboard.
var _gamepad: int = -1

@onready var _effects: TireEffects = car.get_node("TireEffects")


func _ready() -> void:
	car.get_node("CrashSound").hit.connect(_on_hit)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_gamepad = -1
	elif event is InputEventJoypadButton \
			or event is InputEventJoypadMotion and absf(event.axis_value) > 0.3:
		_gamepad = event.device


func _physics_process(delta: float) -> void:
	var speed := clampf(absf(car.get_forward_speed()) / 20.0, 0.0, 1.0)
	light = maxf(_effects.slide * slide_strength, _effects.on_grass * grass_strength * speed)
	heavy = _crash
	_crash = move_toward(_crash, 0.0, CRASH_FADE * delta)
	_wait -= delta
	if _wait > 0.0 or _gamepad < 0 or not GameSettings.vibration:
		return
	_wait = SHAKE_TIME * 0.6
	if maxf(light, heavy) > 0.03:
		Input.start_joy_vibration(_gamepad, light, heavy, SHAKE_TIME)


func _on_hit(strength: float) -> void:
	_crash = maxf(_crash, clampf(strength / hardest_hit, 0.25, 1.0))
	_wait = 0.0
