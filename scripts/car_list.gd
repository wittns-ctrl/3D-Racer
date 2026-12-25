class_name CarList
## All the cars in the game, in the order the menu shows them.
## To add a car, make a file for it in resources/cars/ and add it here, before the last one.

const PATHS: Array[String] = [
	"res://resources/cars/la_ferrari.tres",
	"res://resources/cars/ferrari_296.tres",
	"res://resources/cars/corvette_c7.tres",
	"res://resources/cars/bmw_m4.tres",
	"res://resources/cars/shelby_gt500.tres",
	"res://resources/cars/challenger.tres",
	"res://resources/cars/lotus_emeya.tres",
	"res://resources/cars/amg_gt3.tres",
	"res://resources/cars/mustang_gt3.tres",
	"res://resources/cars/audi_rs5.tres",
	"res://resources/cars/gtr_r34.tres",
	"res://resources/cars/rally_car.tres",
	"res://resources/cars/cutlass.tres",
	"res://resources/cars/gallardo.tres",
	"res://resources/cars/cybertruck.tres",
	"res://resources/cars/zonda.tres",
	"res://resources/cars/kia_k4.tres",
]

## The names for the menu, in the same order, so it needn't load every car.
const NAMES: Array[String] = [
	"LaFerrari", "Ferrari 296", "Corvette C7", "BMW M4", "Shelby GT500",
	"Challenger SRT", "Lotus Emeya", "AMG GT3", "Mustang GT3",
	"Audi RS5", "Skyline GT-R", "Rally Car", "Cutlass '71", "Gallardo", "Cybertruck", "Zonda Cinque",
	"Kia K4",
]

## Stars needed to drive each car, in the same order. See progress.gd.
const STARS_NEEDED: Array[int] = [
	0, 16, 0, 0, 2, 4, 7, 10, 13,
	3, 8, 5, 0, 12, 9, 20, 0,
]

## The lowest and highest value among all cars, for the bars in the menu.
const SPEED_RANGE := Vector2(126.0, 130.0)
const POWER_RANGE := Vector2(4000.0, 4500.0)
const GRIP_RANGE := Vector2(2.05, 2.45)
const BRAKE_RANGE := Vector2(55.0, 68.0)


## The Kia's model may not be shared, so a copy of the project from GitHub doesn't have it.
## It has to stay the last car, so the others keep their places.
const LAST_MODEL: String = "res://assets/cars/kia_k4/kia_k4.gltf"


## How many cars there are.
static func get_count() -> int:
	return PATHS.size() if ResourceLoader.exists(LAST_MODEL) else PATHS.size() - 1


## Loads one car. Only the cars that are needed take up memory.
static func get_car(index: int) -> CarSpec:
	return load(PATHS[posmod(index, get_count())]) as CarSpec
