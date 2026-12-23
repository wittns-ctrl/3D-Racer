extends CanvasLayer
## Shows the speed and the lap times.

@export var car: Car
## Leave this empty on maps without a track, to hide the lap times.
@export var lap_timer: LapTimer

## How long the "lap finished" message stays on screen, in seconds.
const MESSAGE_TIME: float = 4.0

@onready var _speedometer: Speedometer = $Speedometer
@onready var _lap_panel: Control = $LapPanel
@onready var _lap_label: Label = $LapPanel/Rows/Lap
@onready var _current_label: Label = $LapPanel/Rows/Current
@onready var _last_label: Label = $LapPanel/Rows/Last
@onready var _best_label: Label = $LapPanel/Rows/Best
@onready var _message: Label = $Message
@onready var _message_timer: Timer = $MessageTimer


func _ready() -> void:
	_speedometer.car = car
	_message.hide()
	_message_timer.timeout.connect(_message.hide)
	_lap_panel.visible = lap_timer != null
	if lap_timer != null:
		lap_timer.lap_finished.connect(_on_lap_finished)


func _process(_delta: float) -> void:
	if lap_timer == null:
		return
	if lap_timer.lap_number == 0:
		_lap_label.text = "Cross the line"
	else:
		_lap_label.text = "Lap %d" % lap_timer.lap_number
	_current_label.text = _format_time(lap_timer.current_time)
	_last_label.text = "Last  %s" % _format_optional(lap_timer.last_time)
	_best_label.text = "Best  %s" % _format_optional(lap_timer.best_time)


func _on_lap_finished(lap_time: float, is_best: bool) -> void:
	_message.text = ("Best lap!  %s" if is_best else "Lap time  %s") % _format_time(lap_time)
	_message.show()
	_message_timer.start(MESSAGE_TIME)


func _format_optional(seconds: float) -> String:
	return "-:--.---" if seconds == 0.0 else _format_time(seconds)


## Turns 83.456 into "1:23.456".
func _format_time(seconds: float) -> String:
	var thousandths := roundi(seconds * 1000.0)
	return "%d:%02d.%03d" % [
		thousandths / 60000, thousandths / 1000 % 60, thousandths % 1000]
