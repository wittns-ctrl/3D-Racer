class_name CarSound
extends Node3D
## Shared by the engine and crash sounds. The player's car is heard directly.
## Other cars are heard from where they are: quieter far away, and from one side.

## Turn this on for every car except the player's.
@export var positional: bool = false
## With Positional on: how far the sound carries. Higher = heard further away.
@export_range(1.0, 50.0, 0.5, "suffix:m") var carries: float = 7.0


## Swaps the plain sound players for ones that have a place in the world.
func _set_up_players() -> void:
	if not positional:
		return
	for plain: AudioStreamPlayer in get_children():
		var placed := AudioStreamPlayer3D.new()
		var player_name := plain.name
		placed.stream = plain.stream
		placed.max_polyphony = plain.max_polyphony
		placed.unit_size = carries
		placed.max_distance = 200.0
		placed.bus = &"Rivals"
		plain.free()
		placed.name = player_name
		add_child(placed)


func _exit_tree() -> void:
	for player in get_children():
		player.stop()
