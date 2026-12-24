class_name LapTimer
extends Node
## Times laps of the track. The clock starts when the car first crosses the
## start line. A lap only counts if the car drove all the way round, in the
## right direction. The best lap is saved between games.

signal lap_finished(lap_time: float, is_best: bool)

@export var car: Car
@export var track: Track

const SAVE_PATH: String = "user://best_lap.cfg"
## Checkpoints the car must pass in order, spread evenly round the lap.
const CHECKPOINTS: int = 8
## A bigger jump than this in one step means the car was moved, not driven.
const MAX_STEP: float = 20.0

## The lap being driven now. 0 until the start line is crossed.
var lap_number: int = 0
var current_time: float = 0.0
## These are 0.0 when there is no lap yet.
var last_time: float = 0.0
var best_time: float = 0.0

var _next_checkpoint: int = 1
var _last_progress: float = 0.0
## True until the first step after a restart, which has nothing to compare with.
var _just_restarted: bool = true


func _ready() -> void:
	best_time = read_best(GameSettings.track, track.get_lap_length())
	add_to_group("restartable")


## Forgets the current lap. The best lap is kept.
func restart() -> void:
	lap_number = 0
	current_time = 0.0
	last_time = 0.0
	_next_checkpoint = 1
	_just_restarted = true


func _physics_process(delta: float) -> void:
	var lap_length := track.get_lap_length()
	var progress := _get_progress()
	if _just_restarted:
		_just_restarted = false
		_last_progress = progress
		return
	# Distance moved along the track, allowing for the jump from end to start.
	var step := wrapf(progress - _last_progress, -lap_length / 2.0, lap_length / 2.0)
	_last_progress = progress

	if lap_number > 0:
		current_time += delta

	if absf(step) > MAX_STEP:
		# The car was put back somewhere else, so this lap can't count.
		_next_checkpoint = CHECKPOINTS + 1
		return

	if _next_checkpoint < CHECKPOINTS:
		var section := int(progress / lap_length * CHECKPOINTS)
		if section == _next_checkpoint:
			_next_checkpoint += 1

	var crossed_line := step > 0.0 and progress < step
	if crossed_line:
		# The line was crossed part-way through this step. Work out when.
		_cross_line(delta * progress / step)


## Metres past the start line, from 0 to the length of the lap.
func _get_progress() -> float:
	var along := track.curve.get_closest_offset(track.to_local(car.global_position))
	return fposmod(along - track.start_line, track.get_lap_length())


func _cross_line(time_since_line: float) -> void:
	if lap_number > 0 and _next_checkpoint < CHECKPOINTS:
		# Crossed the line without a full lap, for example after reversing.
		return
	if lap_number > 0 and _next_checkpoint == CHECKPOINTS:
		last_time = current_time - time_since_line
		var is_best := best_time == 0.0 or last_time < best_time
		if is_best:
			best_time = last_time
			_save_best()
		lap_finished.emit(last_time, is_best)
	lap_number += 1
	current_time = time_since_line
	_next_checkpoint = 1


## Every track has its own part of the file.
static func _get_section(track_index: int) -> String:
	return "best" if track_index == 0 else TrackList.NAMES[track_index]


## The saved best lap of a track in TrackList, or 0.0 if there is none.
static func read_best(track_index: int, lap_length: float) -> float:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return 0.0
	# A best lap means nothing if the track has been changed since.
	var section := _get_section(track_index)
	var saved_length: float = file.get_value(section, "track_length", 0.0)
	if absf(saved_length - lap_length) < 1.0:
		return file.get_value(section, "time", 0.0)
	return 0.0


func _save_best() -> void:
	var file := ConfigFile.new()
	# Read the file first, to keep the best laps of the other tracks.
	file.load(SAVE_PATH)
	var section := _get_section(GameSettings.track)
	file.set_value(section, "time", best_time)
	file.set_value(section, "track_length", track.get_lap_length())
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the best lap: %s" % error_string(error))
