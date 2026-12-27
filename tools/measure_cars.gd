extends SceneTree
## Measures how quickly every car goes from 0 to 100 km/h, and its top speed, on an endless flat floor:
##   godot --headless --fixed-fps 60 --path . -s tools/measure_cars.gd
## Add "-- 0 9" to measure only some cars. Put the times in sprint_time of the car's CarSpec, and the pace in CarList.ALL.

const MEASURED_TIME: float = 14.0
## A second less from 0 to 100 km/h is worth as much as this many km/h of top speed.
const SPRINT_WORTH: float = 5.0


func _initialize() -> void:
	await process_frame
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)
	var chosen := OS.get_cmdline_user_args()
	var first := int(chosen[0]) if chosen.size() > 0 else 0
	var last := int(chosen[1]) if chosen.size() > 1 else CarList.get_count()
	for index in range(first, mini(last, CarList.get_count())):
		await _measure(index)
	quit()


func _measure(index: int) -> void:
	var car := (load("res://scenes/car.tscn") as PackedScene).instantiate() as Car
	car.spec = CarList.get_car(index)
	car.position.y = 0.05
	root.add_child(car)
	# Let it settle on its springs.
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	Input.action_press("accelerate")
	var time := 0.0
	var sprint := 0.0
	var fastest := 0.0
	while time < MEASURED_TIME:
		await physics_frame
		time += 1.0 / Engine.physics_ticks_per_second
		var speed := car.get_forward_speed() * 3.6
		fastest = maxf(fastest, speed)
		if sprint == 0.0 and speed >= 100.0:
			sprint = time
	Input.action_release("accelerate")
	print("%s  sprint_time %.2f  top speed %.0f km/h  pace %d" % [
			CarList.paths[index].get_file().get_basename(), sprint, fastest,
			roundi(car.top_speed - sprint * SPRINT_WORTH)])
	car.queue_free()
	await physics_frame
