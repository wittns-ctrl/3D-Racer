extends Node3D
## Low, Medium and High graphics, and the FPS counter.
## This is part of the Daylight scene, so it works on every map.
## Keys: F1 Low, F2 Medium, F3 High, F4 show or hide the FPS counter.

signal quality_chosen(new_quality: Quality)

enum Quality { LOW, MEDIUM, HIGH }

## Show the FPS counter when the game starts.
@export var show_fps: bool = false

## How long the name of the new quality stays on screen, in seconds.
const NOTICE_TIME: float = 2.0
## Low and Medium never draw the 3D view with more lines than this. Without a
## limit, fullscreen would be much slower than a small window.
const MOST_LINES: float = 720.0
## The same for Low on a phone.
const PHONE_LINES: float = 540.0

var quality: Quality

@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _sun: DirectionalLight3D = $Sun
@onready var _fps_label: Label = $Overlay/FpsLabel
@onready var _notice_label: Label = $Overlay/NoticeLabel
@onready var _notice_timer: Timer = $Overlay/NoticeTimer
@onready var _fps_timer: Timer = $Overlay/FpsTimer


func _ready() -> void:
	add_to_group("graphics")
	_fps_label.visible = show_fps
	_notice_label.hide()
	_notice_timer.timeout.connect(_notice_label.hide)
	_fps_timer.timeout.connect(_update_fps)
	get_viewport().size_changed.connect(_update_resolution)
	# Wait until the whole map is loaded, so the grass exists.
	set_quality.call_deferred(GameSettings.graphics as Quality)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("graphics_low"):
		choose_quality(Quality.LOW)
	elif event.is_action_pressed("graphics_medium"):
		choose_quality(Quality.MEDIUM)
	elif event.is_action_pressed("graphics_high"):
		choose_quality(Quality.HIGH)
	elif event.is_action_pressed("toggle_fps"):
		_fps_label.visible = not _fps_label.visible


func set_quality(new_quality: Quality) -> void:
	quality = new_quality
	# On laptop graphics chips, SSAO, glow and reflections (SSR) are by far the
	# most expensive effects here. Grass and shadows cost much less.
	match quality:
		Quality.LOW:
			_update_resolution()
			_environment.ssao_enabled = false
			_environment.glow_enabled = false
			_environment.ssr_enabled = false
			_set_shadows(2048, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, false)
			_set_grass(0.35, 35.0)
			_set_people(0.45, 110.0, false)
		Quality.MEDIUM:
			_update_resolution()
			_environment.ssao_enabled = _has_all_effects()
			_environment.glow_enabled = false
			_environment.ssr_enabled = false
			_set_shadows(4096, RenderingServer.SHADOW_QUALITY_SOFT_LOW, false)
			_set_grass(0.6, 50.0)
			_set_people(0.75, 170.0, false)
		Quality.HIGH:
			_update_resolution()
			_environment.ssao_enabled = _has_all_effects()
			_environment.glow_enabled = true
			_environment.ssr_enabled = _has_all_effects()
			_set_shadows(4096, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, true)
			_set_grass(1.0, 70.0)
			_set_people(1.0, 260.0, true)
	if not _has_all_effects():
		return
	RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssr_half_size(true)


## Phones use a simpler renderer, without SSAO and SSR.
func _has_all_effects() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Changes the quality and remembers it for next time.
func choose_quality(new_quality: Quality) -> void:
	set_quality(new_quality)
	GameSettings.graphics = new_quality
	GameSettings.save()
	quality_chosen.emit(new_quality)
	_notice_label.text = "Graphics: %s" % _get_quality_name()
	_notice_label.show()
	_notice_timer.start(NOTICE_TIME)
	_update_fps()


## Below 1.0, the 3D view is drawn smaller and stretched back up to size. The
## menus and the race display always stay sharp.
func _update_resolution() -> void:
	var viewport := get_viewport()
	var lines := float(get_window().size.y)
	var most := PHONE_LINES if Phone.is_on and quality == Quality.LOW else MOST_LINES
	viewport.scaling_3d_scale = 1.0 if quality == Quality.HIGH else minf(0.85, most / lines)
	# FXAA is a cheap way to smooth jagged edges.
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


## Detailed shadows use four zones instead of two, so they stay sharp both
## near and far.
func _set_shadows(size: int, filter: RenderingServer.ShadowQuality, detailed: bool) -> void:
	RenderingServer.directional_shadow_atlas_set_size(size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(filter)
	_sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if detailed
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_sun.directional_shadow_blend_splits = detailed
	# A sun with a size gives edges that get softer further away. With few samples that
	# shows a grid of dots, so only High has it.
	_sun.light_angular_distance = 0.5 if detailed else 0.0
	_sun.shadow_blur = 1.0 if detailed else 1.6
	_sun.directional_shadow_max_distance = 120.0 if detailed else 80.0


func _set_grass(amount: float, view_distance: float) -> void:
	get_tree().call_group("tracks", "set_grass_quality", amount, view_distance)


func _set_people(amount: float, view_distance: float, far_shadows: bool) -> void:
	get_tree().call_group("people", "set_quality", amount, view_distance, far_shadows)


func _update_fps() -> void:
	_fps_label.text = "%d FPS  %s" % [Engine.get_frames_per_second(), _get_quality_name()]


func _get_quality_name() -> String:
	return String(Quality.keys()[quality]).capitalize()
