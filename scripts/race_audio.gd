class_name RaceAudio
extends Node
## Mixes the sounds of a race while you drive. It reads the car's telemetry and
## - turns the music and the rivals down for a moment when something loud happens,
## - adds echo and muffles the sound inside tunnels,
## - plays the extra layers below, for those that have a sound.
## The engine, tyres and crashes play themselves: see engine_sound.gd, tire_sound.gd
## and crash_sound.gd. The buses are in default_bus_layout.tres:
## Engine, Effects and Rivals -> World -> Master, and Music -> Master.

@export var telemetry: CarTelemetry

@export_group("Extra sounds")
## All of these may stay empty. The loops must have looping on in their import settings.
## Whistle of the turbo. A loop.
@export var turbo_sound: AudioStream
## Hiss when letting go of the accelerator. Not a loop.
@export var blow_off_sound: AudioStream
## A loop.
@export var nitro_sound: AudioStream
## Driving on grass. A loop.
@export var grass_sound: AudioStream
## Rumble of the kerbs. A loop.
@export var kerb_sound: AudioStream
## Loudness of the extra sounds.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var extra_volume: float = -8.0

@export_group("Turning the music down")
## For the hardest crash. Lighter ones count less.
@export_range(0.0, 24.0, 0.5, "suffix:dB") var crash_duck: float = 10.0
## For a full drift.
@export_range(0.0, 24.0, 0.5, "suffix:dB") var drift_duck: float = 5.0
@export_range(0.0, 24.0, 0.5, "suffix:dB") var nitro_duck: float = 6.0
@export_range(0.0, 24.0, 0.5, "suffix:dB") var redline_duck: float = 2.5
## The rivals' cars go down by this much of what the music does.
@export_range(0.0, 1.0, 0.05) var rivals_share: float = 0.5
## A hit this hard counts as the hardest crash.
@export_range(10.0, 150.0, 1.0, "suffix:km/h") var hardest_hit: float = 50.0

@export_group("Tunnels")
## How loud the echo is in a tunnel.
@export_range(0.0, 1.0, 0.05) var tunnel_echo: float = 0.3
## Sounds higher than this are muffled in a tunnel.
@export_range(1000.0, 20000.0, 100.0, "suffix:Hz") var tunnel_cutoff: float = 7000.0

## The music goes down quickly and comes back slowly, in dB per second.
const DUCK_SPEED: float = 90.0
const RETURN_SPEED: float = 9.0
const OPEN_CUTOFF: float = 20000.0
## Drifts and revs above these start turning the music down.
const DRIFT_START: float = 0.3
const REDLINE_START: float = 0.93

## How far the music is turned down now, in dB.
var duck: float = 0.0

## Fades after a crash, from 1 to 0.
var _crash: float = 0.0
var _turbo: AudioStreamPlayer
var _blow_off: AudioStreamPlayer
var _nitro: AudioStreamPlayer
var _grass: AudioStreamPlayer
var _kerb: AudioStreamPlayer

@onready var _music_duck: AudioEffectAmplify = _get_effect(&"Music", 0)
@onready var _rivals_duck: AudioEffectAmplify = _get_effect(&"Rivals", 0)
@onready var _muffle: AudioEffectLowPassFilter = _get_effect(&"World", 0)
@onready var _echo: AudioEffectReverb = _get_effect(&"World", 1)


func _ready() -> void:
	# Keeps running in the pause menu, so the music comes back up there.
	process_mode = PROCESS_MODE_ALWAYS
	telemetry.car.get_node("CrashSound").hit.connect(_on_hit)
	telemetry.blow_off.connect(_on_blow_off)
	_turbo = _add_loop(turbo_sound)
	_nitro = _add_loop(nitro_sound)
	_grass = _add_loop(grass_sound)
	_kerb = _add_loop(kerb_sound)
	if blow_off_sound != null:
		# Never exactly the same twice.
		var varied := AudioStreamRandomizer.new()
		varied.add_stream(-1, blow_off_sound)
		varied.random_pitch = 1.1
		varied.random_volume_offset_db = 2.0
		_blow_off = _add_player(varied)


## The buses are shared by the whole game, so leave them as they were.
func _exit_tree() -> void:
	_apply_duck(0.0)
	_apply_enclosure(0.0)


func _physics_process(delta: float) -> void:
	var paused := get_tree().paused
	_crash = 0.0 if paused else move_toward(_crash, 0.0, delta * 1.6)
	var wanted := 0.0 if paused else _get_wanted_duck()
	duck = move_toward(duck, wanted, delta * (DUCK_SPEED if wanted > duck else RETURN_SPEED))
	_apply_duck(duck)
	_apply_enclosure(telemetry.enclosure)
	_update_layers(delta, paused)


## The loudest event decides. They don't add up, so the music never disappears.
func _get_wanted_duck() -> float:
	var drift := smoothstep(DRIFT_START, 1.0, telemetry.tire_slip) * drift_duck
	var redline := smoothstep(REDLINE_START, 1.0, telemetry.rpm) * redline_duck
	var nitro := nitro_duck if telemetry.nitro_active else 0.0
	return maxf(maxf(_crash * crash_duck, drift), maxf(redline, nitro))


func _apply_duck(amount: float) -> void:
	_music_duck.volume_db = -amount
	_rivals_duck.volume_db = -amount * rivals_share


func _apply_enclosure(amount: float) -> void:
	var bus := AudioServer.get_bus_index(&"World")
	var is_inside := amount > 0.01
	for i in 2:
		if AudioServer.is_bus_effect_enabled(bus, i) != is_inside:
			AudioServer.set_bus_effect_enabled(bus, i, is_inside)
	# We hear pitch in steps of doubling, so blend in powers instead of in Hz.
	_muffle.cutoff_hz = OPEN_CUTOFF * pow(tunnel_cutoff / OPEN_CUTOFF, amount)
	_echo.wet = tunnel_echo * amount


func _update_layers(delta: float, paused: bool) -> void:
	var on_grass := telemetry.surface == CarTelemetry.Surface.GRASS
	var on_kerb := telemetry.surface == CarTelemetry.Surface.KERB
	var moving := 0.0 if paused else sqrt(telemetry.speed)
	_set_layer(_turbo, 0.0 if paused else telemetry.turbo_boost, lerpf(0.7, 1.3, telemetry.rpm), delta)
	_set_layer(_nitro, 1.0 if telemetry.nitro_active and not paused else 0.0, 1.0, delta)
	_set_layer(_grass, moving if on_grass else 0.0, lerpf(0.8, 1.2, telemetry.speed), delta)
	_set_layer(_kerb, moving if on_kerb else 0.0, lerpf(0.6, 1.4, telemetry.speed), delta)


## Moves smoothly to a loudness from 0 to 1, and to a pitch.
func _set_layer(player: AudioStreamPlayer, loudness: float, pitch: float, delta: float) -> void:
	if player == null:
		return
	var smoothly := 1.0 - exp(-12.0 * delta)
	var now := db_to_linear(player.volume_db - extra_volume)
	player.volume_db = extra_volume + linear_to_db(maxf(lerpf(now, loudness, smoothly), 0.0001))
	player.pitch_scale = lerpf(player.pitch_scale, pitch, smoothly)


func _add_loop(stream: AudioStream) -> AudioStreamPlayer:
	if stream == null:
		return null
	var player := _add_player(stream)
	player.volume_db = -80.0
	player.play()
	return player


func _add_player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"Effects"
	player.volume_db = extra_volume
	add_child(player)
	return player


func _get_effect(bus: StringName, number: int) -> AudioEffect:
	return AudioServer.get_bus_effect(AudioServer.get_bus_index(bus), number)


func _on_hit(strength: float) -> void:
	_crash = maxf(_crash, clampf(strength / hardest_hit, 0.0, 1.0))


func _on_blow_off(boost: float) -> void:
	if _blow_off != null:
		_blow_off.volume_db = extra_volume + linear_to_db(boost)
		_blow_off.play()
