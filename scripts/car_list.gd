class_name CarList
## All the cars in the game, in the order the menu shows them.
## To add a car, make a file for it in resources/cars/ and add it here.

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
]

## The names for the menu, in the same order, so it needn't load every car.
const NAMES: Array[String] = [
	"LaFerrari", "Ferrari 296", "Corvette C7", "BMW M4", "Shelby GT500",
	"Challenger SRT", "Lotus Emeya", "AMG GT3", "Mustang GT3",
]


## Loads one car. Only the cars that are needed take up memory.
static func get_car(index: int) -> CarSpec:
	return load(PATHS[posmod(index, PATHS.size())]) as CarSpec
