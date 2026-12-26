class_name SmoothHelper
extends Node
## Keeps the game smooth on slow computers and phones. It watches how long the frames take.
## When the game stays slow, it asks for one more step of savings (less sharp, fewer details),
## and when there is plenty of time left, for one step less. GraphicsQuality does the rest.

signal savings_changed(steps: int)

## Slower than this many frames per second counts as slow.
@export_range(20.0, 60.0, 1.0, "suffix:FPS") var slowest: float = 50.0
## It has to be slow this long before anything changes.
@export_range(0.5, 10.0, 0.5, "suffix:s") var patience: float = 2.0
## With this much time to spare, details come back.
@export_range(5.0, 120.0, 1.0, "suffix:s") var spare_time: float = 20.0

const MOST_SAVINGS: int = 4
## The frames of this long are judged together, in seconds.
const WINDOW: float = 1.0
## After loading or a change, the first frames are always slow.
const REST: float = 2.5
## The graphics chip is hardly busy below this part of a frame. Then fewer pixels don't help.
const IDLE_SHARE: float = 0.55
## Details come back when the chip is busy for less than this part of the slowest frame.
const SPARE_SHARE: float = 0.6
## A frame longer than this is a hiccup, such as loading, in seconds.
const HICCUP: float = 0.5

var savings: int = 0
## Milliseconds the graphics chip needs for a frame. 0 when it can't tell.
var gpu_time: float = 0.0
## True when the processor is the slow part, and not the graphics chip. The next race knows it too.
static var is_processor_slow: bool = false

var _frames: Array[float] = []
var _gpu_sum: float = 0.0
var _time: float = 0.0
var _slow_time: float = 0.0
var _good_time: float = 0.0
var _rest: float = REST
## Fewer savings than this were tried, and were too slow.
var _least: int = 0
var _is_trying_less: bool = false


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


## Starts again with this many steps.
func reset(steps: int) -> void:
	savings = clampi(steps, 0, MOST_SAVINGS)
	if steps == 0:
		is_processor_slow = false
	_least = 0
	_is_trying_less = false
	_start_again()


func _start_again() -> void:
	_rest = REST
	_slow_time = 0.0
	_good_time = 0.0
	_clear()


func _clear() -> void:
	_frames.clear()
	_gpu_sum = 0.0
	_time = 0.0


func _process(delta: float) -> void:
	if _rest > 0.0:
		_rest -= minf(delta, 0.1)
		return
	if delta > HICCUP:
		return
	_frames.append(delta)
	_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_time += delta
	if _time >= WINDOW and _frames.size() >= 8:
		_judge()
		_clear()


func _judge() -> void:
	# The usual frame, so a single slow one doesn't count.
	_frames.sort()
	var usual := _frames[_frames.size() / 2]
	gpu_time = _gpu_sum / _frames.size()
	var wanted := _get_wanted_rate()
	if usual > 1.0 / wanted:
		_good_time = 0.0
		_slow_time += _time
		if _slow_time >= patience:
			is_processor_slow = gpu_time > 0.0 and gpu_time < usual * 1000.0 * IDLE_SHARE
			if _is_trying_less:
				_least = savings + 1
				_is_trying_less = false
			# Much too slow: take two steps at once.
			_change(savings + (2 if usual > 1.8 / wanted else 1))
		return
	_slow_time = 0.0
	# Only a chip that tells its time can say whether there is room for more.
	if savings > _least and gpu_time > 0.0 and gpu_time < 1000.0 / wanted * SPARE_SHARE:
		_good_time += _time
		if _good_time >= spare_time:
			_is_trying_less = true
			_change(savings - 1)
	else:
		_good_time = 0.0


## Some screens show fewer than 60 pictures per second, and nothing can be faster than that.
func _get_wanted_rate() -> float:
	var rate := DisplayServer.screen_get_refresh_rate()
	if Engine.max_fps > 0:
		rate = minf(rate, Engine.max_fps) if rate > 0.0 else float(Engine.max_fps)
	return minf(slowest, rate * 0.8) if rate > 0.0 else slowest


func _change(steps: int) -> void:
	steps = clampi(steps, 0, MOST_SAVINGS)
	_start_again()
	if steps != savings:
		savings = steps
		savings_changed.emit(steps)
