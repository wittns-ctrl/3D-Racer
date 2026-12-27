class_name CarSpec
extends Resource
## Everything that makes one car different from another: its model, size,
## speed, grip and camera places. There is one file for each car in
## resources/cars/. All places are in metres from the middle of the car, at
## ground level: X = left, Y = up, Z = forwards.

@export var car_name: String = ""
@export var model: PackedScene
## The colour of this car's dot on the map.
@export var map_color: Color = Color.RED

@export_group("Speed")
## Push of the engine, in newtons for each of two wheels at 165 km/h.
@export_range(0.0, 12000.0, 10.0) var engine_power: float = 4200.0
@export_range(10.0, 300.0, 1.0, "suffix:km/h") var top_speed: float = 130.0
@export_range(0.0, 200.0, 1.0) var brake_strength: float = 60.0
@export_range(0.1, 10.0, 0.05) var front_grip: float = 2.2
@export_range(0.1, 10.0, 0.05) var rear_grip: float = 2.3
## Which wheels the engine turns.
@export var drive: Powertrain.Drive = Powertrain.Drive.REAR
## From 0 to 100 km/h in seconds, as measured by tools/measure_cars.gd. It is only shown in the menu and
## used to choose fair rivals. Measure it again after changing the engine, grip or top speed.
@export_range(1.0, 15.0, 0.01, "suffix:s") var sprint_time: float = 3.0

@export_group("Engine")
## The sounds of this engine are in assets/audio/engines/, made by tools/build_engine_sounds.py. It has the
## same idle and redline: change both together.
@export_range(500.0, 3000.0, 50.0, "suffix:rpm") var idle_rpm: float = 1000.0
@export_range(4000.0, 20000.0, 50.0, "suffix:rpm") var redline_rpm: float = 8000.0
@export var torque: Powertrain.Torque = Powertrain.Torque.USUAL
@export_range(1, 8, 1) var gears: int = 6
## How long the push stops while changing gear.
@export_range(0.0, 0.6, 0.01, "suffix:s") var shift_time: float = 0.11

@export_group("Wheels")
## Middle of the left front wheel.
@export var front_wheel: Vector3 = Vector3(0.843, 0.3236, 1.3235)
## Middle of the left rear wheel.
@export var rear_wheel: Vector3 = Vector3(0.832, 0.3528, -1.3231)
@export_range(0.2, 0.6, 0.001, "suffix:m") var front_radius: float = 0.3236
@export_range(0.2, 0.6, 0.001, "suffix:m") var rear_radius: float = 0.3528

@export_group("Body")
## Two opposite corners of the body, used for crashing into things.
@export var body_low: Vector3 = Vector3(-0.98, 0.1, -2.15)
@export var body_high: Vector3 = Vector3(0.98, 1.15, 2.52)
## 0 = rounded corners like the LaFerrari, 1 = as square as a box.
@export_range(0.0, 1.0, 0.05) var square_corners: float = 0.0

## The middle of the left headlight. The right one is on the other side.
@export var headlight: Vector3 = Vector3(0.7, 0.65, 2.0)

@export_group("Cameras")
## The driver's eyes.
@export var cockpit_view: Vector3 = Vector3(0.37, 0.97, 0.0)
@export var bonnet_view: Vector3 = Vector3(0.0, 1.05, 0.75)
@export var bumper_view: Vector3 = Vector3(0.0, 0.5, 2.4)

@export_group("Cockpit")
## How the instruments look.
@export var gauges_style: Gauges.Style = Gauges.Style.CENTRE
@export var gauges_color: Color = Color(1.0, 0.8, 0.15)
## Middle of the screen with the instruments.
@export var gauges_place: Vector3 = Vector3(0.37, 0.88, 0.45)
@export var gauges_size: Vector2 = Vector2(0.3, 0.11)
## How far the top of the screen leans away from the driver.
@export_range(-10.0, 45.0, 0.5, "suffix:°") var gauges_tilt: float = 0.0
## How much closer the sides of a bent screen are than its middle.
@export_range(0.0, 0.1, 0.005, "suffix:m") var gauges_bend: float = 0.0
## A complete interior, for a model that has none or a very plain one.
@export var interior: PackedScene
## The interior belongs to the car, so you also see it through the windows from outside.
@export var is_interior_always_shown: bool = false
## Materials of the model that block the driver's view, such as the helmet of a driver.
@export var hidden_from_seat: Array[String] = []

@export_group("Style")
## The main colour of the picture on the body. Only that one changes. Leave it transparent
## for a car with plain paint.
@export var paint_key: Color = Color.TRANSPARENT
## The names of the materials of the rims and the brake calipers.
@export var rims: Array[String] = []
@export var calipers: Array[String] = []
## The main colour of the picture on the calipers. Transparent = change everything.
@export var caliper_key: Color = Color.TRANSPARENT
## Where the rim ends, as a share of the wheel's radius. 0 = find it from the rim's model.
## Only needed when the rim and the tyre share one picture.
@export_range(0.0, 1.0, 0.01) var rim_edge: float = 0.0
## The paint then starts this far outside the middle of the wheel.
@export_range(-0.2, 0.2, 0.005, "suffix:m") var rim_depth: float = 0.0
