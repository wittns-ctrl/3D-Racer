extends CanvasLayer
## Shows the speed, the lap times, the countdown, the player's place and the map.

@export var car: Car
## Leave this empty on maps without a track, to hide the lap times.
@export var lap_timer: LapTimer
## Leave this empty on maps without a race.
@export var race: Race

## How long the "lap finished" message stays on screen, in seconds.
const MESSAGE_TIME: float = 4.0
## At the finish the message goes sooner, to make room for the results.
const FINISH_MESSAGE_TIME: float = 1.4
## Seconds between updates of the time gaps, so they are easy to read.
const GAP_UPDATE_TIME: float = 0.3
## How long GO! stays on screen, in seconds.
const GO_TIME: float = 1.0

@onready var _speedometer: Speedometer = $Speedometer
@onready var _lap_panel: Control = $LapPanel
@onready var _lap_label: Label = $LapPanel/Rows/Lap
@onready var _current_label: Label = $LapPanel/Rows/Current
@onready var _this_lap_label: Label = $LapPanel/Rows/ThisLap
@onready var _last_label: Label = $LapPanel/Rows/Last
@onready var _goal_label: Label = $LapPanel/Rows/Goal
@onready var _best_label: Label = $LapPanel/Rows/Best
@onready var _message: Label = $Message
@onready var _message_timer: Timer = $MessageTimer
@onready var _countdown: Label = $Countdown
@onready var _place_panel: Control = $PlacePanel
@onready var _place_label: Label = $PlacePanel/Rows/Row/Place
@onready var _of_label: Label = $PlacePanel/Rows/Row/Of
@onready var _ahead_label: Label = $PlacePanel/Rows/Gaps/Ahead
@onready var _behind_label: Label = $PlacePanel/Rows/Gaps/Behind
@onready var _wrong_way: Control = $WrongWay
@onready var _wrong_way_help: Label = $WrongWay/Rows/Help
@onready var _map: MiniMap = $MiniMap
@onready var _place_tags: PlaceTags = $PlaceTags

var _gap_wait: float = 0.0
var _medal: Progress.Medal = Progress.Medal.NONE


func _ready() -> void:
	if Phone.is_on:
		_make_room_for_thumbs()
	_speedometer.show_car(car)
	_message.hide()
	_wrong_way.hide()
	# In a race the big clock counts from GO, so the lap needs its own line.
	_this_lap_label.visible = race != null
	_message_timer.timeout.connect(_message.hide)
	_lap_panel.visible = lap_timer != null
	if lap_timer != null:
		lap_timer.lap_finished.connect(_on_lap_finished)
	_countdown.visible = race != null
	_place_panel.visible = race != null
	_map.visible = race != null
	_goal_label.visible = race != null
	if race != null:
		_map.show_track(race.track, race.player)
		_place_tags.race = race
		_medal = Progress.get_medal(GameSettings.track)
		_show_goal()


func _process(delta: float) -> void:
	# The big dial would hide the dashboard.
	_speedometer.compact = Phone.is_on or GameSettings.camera_view == FollowCamera.View.COCKPIT
	if race != null:
		_map.visible = GameSettings.show_map
		_place_tags.visible = GameSettings.show_places
		_show_race()
		_gap_wait -= delta
		if _gap_wait <= 0.0:
			_gap_wait = GAP_UPDATE_TIME
			_show_gaps()
	if lap_timer == null:
		return
	_last_label.text = "Last  %s" % _format_optional(lap_timer.last_time)
	_best_label.text = "Best  %s" % _format_optional(lap_timer.best_time)
	if car.has_finished:
		return
	if race != null:
		_lap_label.text = "Lap %d of %d" % [race.get_player_lap(), race.laps]
		_this_lap_label.text = "Lap  %s" % _format_optional(lap_timer.current_time)
		return
	if lap_timer.lap_number == 0:
		_lap_label.text = "Cross the line"
	else:
		_lap_label.text = "Lap %d" % lap_timer.lap_number
	_current_label.text = TextFormat.time(lap_timer.current_time)


## On a phone the lower corners are for the buttons.
func _make_room_for_thumbs() -> void:
	var margins: Vector2 = ($TouchControls as TouchControls).get_safe_margins()
	_place_panel.position.x += margins.x
	_lap_panel.offset_left -= margins.y
	_lap_panel.offset_right -= margins.y
	_map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_map.custom_minimum_size = Vector2.ZERO
	_map.position = Vector2(16.0 + margins.x, 176.0)
	_map.size = Vector2(150.0, 220.0)
	_speedometer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_speedometer.custom_minimum_size = Speedometer.COMPACT_SIZE
	_speedometer.size = Speedometer.COMPACT_SIZE
	_speedometer.position = Vector2(-72.0, -72.0) + Vector2(
			_speedometer.get_parent_area_size().x / 2.0, _speedometer.get_parent_area_size().y)


func _show_race() -> void:
	_place_label.text = TextFormat.place(race.get_player_place())
	_of_label.text = "of %d" % race.standings.size()
	_current_label.text = TextFormat.time(race.get_player_time())
	if race.is_wrong_way and not _wrong_way.visible:
		_wrong_way_help.text = ("Tap the round arrow at the top to turn round" if Phone.is_on
				else "Press %s to turn round" % Controls.get_hint(&"reset_car"))
	_wrong_way.visible = race.is_wrong_way
	if car.has_finished:
		_lap_label.text = "Finished"
		_this_lap_label.text = "Lap  %s" % _format_optional(lap_timer.last_time)
		if _message_timer.time_left > FINISH_MESSAGE_TIME:
			_message_timer.start(FINISH_MESSAGE_TIME)

	if not race.has_started():
		var number := ceili(race.time_to_start)
		_countdown.text = str(number) if number <= race.countdown_from else ""
	else:
		_countdown.text = "GO!" if race.race_time < GO_TIME else ""


func _show_gaps() -> void:
	if car.has_finished:
		return
	_ahead_label.text = _format_gap(race.get_gap(-1))
	_behind_label.text = _format_gap(race.get_gap(1))


func _format_gap(seconds: float) -> String:
	return "-" if seconds < 0.0 else "%.1f s" % seconds


func _on_lap_finished(lap_time: float, is_best: bool) -> void:
	_message.text = ("Best lap!  %s" if is_best else "Lap time  %s") % TextFormat.time(lap_time)
	if race != null:
		var medal := Progress.get_medal_for(GameSettings.track, lap_time)
		if medal > _medal:
			_medal = medal
			_message.text = "%s medal!  %s" % [Progress.MEDAL_NAMES[medal], TextFormat.time(lap_time)]
			_show_goal()
	_message.show()
	_message_timer.start(MESSAGE_TIME)


## The next medal to aim for, and its lap time.
func _show_goal() -> void:
	if _medal == Progress.Medal.GOLD:
		_goal_label.text = "Gold medal won"
		return
	var next := _medal + 1 as Progress.Medal
	_goal_label.text = "%s  %s" % [
			Progress.MEDAL_NAMES[next], TextFormat.time(Progress.get_medal_time(GameSettings.track, next))]


func _format_optional(seconds: float) -> String:
	return "-:--.---" if seconds == 0.0 else TextFormat.time(seconds)

