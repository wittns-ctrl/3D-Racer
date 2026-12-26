extends Node3D
## Low, Medium and High graphics, and the FPS counter.
## This is part of the Daylight scene, so it works on every map.
## Keys: F1 Low, F2 Medium, F3 High, F4 show or hide the FPS counter.

signal quality_chosen(new_quality: Quality)

enum Quality { LOW, MEDIUM, HIGH }

## Leave out details when this computer is too slow. See SmoothHelper. The menu only uses what
## the races found out.
@export var adjusts_itself: bool = true

## How long the name of the new quality stays on screen, in seconds.
const NOTICE_TIME: float = 2.0
## Low and Medium never draw the 3D view with more lines than this. Without a
## limit, fullscreen would be much slower than a small window.
const MOST_LINES: float = 720.0
## The same for Low on a phone.
const PHONE_LINES: float = 540.0
## How sharp the 3D view stays at each step of savings, compared with none.
const SHARPNESS: Array[float] = [1.0, 0.88, 0.78, 0.7, 0.62]
## The least sharp the picture gets, in lines.
const FEWEST_LINES: float = 330.0
## Up to this many steps of savings, the game still looks good.
const EASY_SAVINGS: int = 2

var quality: Quality

@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _sun: DirectionalLight3D = $Sun
@onready var _fps_label: Label = $Overlay/FpsLabel
@onready var _notice_label: Label = $Overlay/NoticeLabel
@onready var _notice_timer: Timer = $Overlay/NoticeTimer
@onready var _fps_timer: Timer = $Overlay/FpsTimer
@onready var _helper: SmoothHelper = $SmoothHelper


func _ready() -> void:
	add_to_group("graphics")
	if Phone.is_on:
		# Below the buttons.
		_fps_label.position.y = 100.0
	apply_settings()
	_notice_label.hide()
	_notice_timer.timeout.connect(_notice_label.hide)
	_fps_timer.timeout.connect(_update_fps)
	get_viewport().size_changed.connect(_update_resolution)
	_helper.savings_changed.connect(_on_savings_changed)
	if adjusts_itself:
		# Each race tries one step less of the strongest savings, so one slow race doesn't
		# make the game ugly for good.
		if GameSettings.savings > EASY_SAVINGS:
			GameSettings.savings -= 1
		_helper.reset(GameSettings.savings)
	else:
		# The menu shows one parked car from close by, so it hardly saves anything.
		_helper.reset(mini(GameSettings.savings, 1))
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
		GameSettings.show_fps = not _fps_label.visible
		GameSettings.save()
		apply_settings()


## Brightness and the FPS counter.
func apply_settings() -> void:
	($WorldEnvironment as WorldEnvironment).environment.tonemap_exposure = GameSettings.brightness / 100.0
	_fps_label.visible = GameSettings.show_fps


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
			_set_cars(32.0, true)
			_set_ground(true)
			_set_lamps(0.6)
			get_viewport().mesh_lod_threshold = 3.0
		Quality.MEDIUM:
			_update_resolution()
			_environment.ssao_enabled = _has_all_effects()
			_environment.glow_enabled = false
			_environment.ssr_enabled = false
			_set_shadows(4096, RenderingServer.SHADOW_QUALITY_SOFT_LOW, false)
			_set_grass(0.6, 50.0)
			_set_people(0.75, 170.0, false)
			_set_cars(40.0, true)
			_set_ground(false)
			_set_lamps(1.0)
			get_viewport().mesh_lod_threshold = 1.5
		Quality.HIGH:
			_update_resolution()
			_environment.ssao_enabled = _has_all_effects()
			_environment.glow_enabled = true
			_environment.ssr_enabled = _has_all_effects()
			_set_shadows(4096, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, true)
			_set_grass(1.0, 70.0)
			_set_people(1.0, 260.0, true)
			_set_cars(70.0, false)
			_set_ground(false)
			_set_lamps(1.0)
			get_viewport().mesh_lod_threshold = 1.0
			_sun.shadow_enabled = true
	# On High the player wants everything, however slow it is.
	_helper.set_process(adjusts_itself and quality != Quality.HIGH)
	if quality != Quality.HIGH:
		_save_time(_helper.savings)
	if not _has_all_effects():
		return
	RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssr_half_size(true)


func _on_savings_changed(steps: int) -> void:
	GameSettings.savings = steps
	GameSettings.save()
	set_quality(quality)


## Leaves out more with each step, on top of Low or Medium. The first step is only sharpness.
func _save_time(steps: int) -> void:
	if steps >= 1:
		# This costs the most of all.
		_environment.ssao_enabled = false
	if steps >= 2 or (steps == 1 and SmoothHelper.is_processor_slow):
		_set_ground(true)
		_set_lamps(0.45)
		_set_grass(0.15, 22.0)
		_set_people(0.25, 60.0, false)
		_set_cars(26.0, true)
		_set_shadows(1024, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, false)
		_sun.directional_shadow_max_distance = 45.0
		# The sharp zone reaches past the player's car, or its shadow breaks just behind it.
		_sun.directional_shadow_split_1 = 0.22
		get_viewport().mesh_lod_threshold = 5.0
	if steps >= 3:
		_set_grass(0.0, 1.0)
		_set_cars(22.0, true)
	if steps >= 4:
		_set_people(0.0, 1.0, false)
	# The dark patch under each car stays.
	_sun.shadow_enabled = steps < 4


## Phones use a simpler renderer, without SSAO and SSR.
func _has_all_effects() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Changes the quality and remembers it for next time.
func choose_quality(new_quality: Quality) -> void:
	_helper.reset(0)
	GameSettings.savings = 0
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
	# FXAA is a cheap way to smooth jagged edges.
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	var lines := float(get_window().size.y)
	var most := PHONE_LINES if Phone.is_on and quality == Quality.LOW else MOST_LINES
	var scale := 1.0 if quality == Quality.HIGH else minf(0.85, most / lines)
	if quality != Quality.HIGH and not SmoothHelper.is_processor_slow:
		scale = maxf(scale * SHARPNESS[_helper.savings], minf(scale, FEWEST_LINES / lines))
	if is_equal_approx(viewport.scaling_3d_scale, scale):
		return
	viewport.scaling_3d_scale = scale
	# The first picture in a new size can have bright dots, so draw one that nobody sees.
	RenderingServer.force_draw.call_deferred(false)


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
	_sun.directional_shadow_split_1 = 0.1


func _set_grass(amount: float, view_distance: float) -> void:
	get_tree().call_group("tracks", "set_grass_quality", amount, view_distance)


func _set_people(amount: float, view_distance: float, far_shadows: bool) -> void:
	get_tree().call_group("people", "set_quality", amount, view_distance, far_shadows)


## Further away than this, the other cars are simple models. See far_car.gd.
func _set_cars(distance: float, simple_shadows: bool) -> void:
	get_tree().call_group("far_cars", "set_quality", distance, simple_shadows)


## Simple = the road, the snow and the grass without their finest details.
func _set_ground(is_simple: bool) -> void:
	RenderingServer.global_shader_parameter_set(&"simple_ground", 1.0 if is_simple else 0.0)


## The street lamps and headlights that shine at night, up to this share of the usual distance.
func _set_lamps(reach: float) -> void:
	StreetLamps.reach = reach
	get_tree().call_group("night_lights", "update_reach")


## The second line tells why a computer is slow: a photo of it is enough to find out.
func _update_fps() -> void:
	if not _fps_label.visible:
		return
	_fps_label.text = "%d FPS  %s  savings %d\nGraphics %.0f ms  sharpness %d%%  %s  %s" % [
			Engine.get_frames_per_second(), _get_quality_name(), _helper.savings,
			_helper.gpu_time, roundi(get_viewport().scaling_3d_scale * 100.0),
			RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()]


func _get_quality_name() -> String:
	return String(Quality.keys()[quality]).capitalize()
