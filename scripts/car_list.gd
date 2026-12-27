class_name CarList
## All the cars in the game, in the order the menu shows them.
## To add a car, make a file for it in resources/cars/ and add a line here.

## The name of the car's file, its name in the menu, and the stars needed to drive it (see
## progress.gd).
const ALL: Array[Array] = [
	["la_ferrari", "LaFerrari", 0],
	["ferrari_296", "Ferrari 296", 16],
	["corvette_c7", "Corvette C7", 0],
	["bmw_m4", "BMW M4", 0],
	["shelby_gt500", "Shelby GT500", 2],
	["challenger", "Challenger SRT", 4],
	["lotus_emeya", "Lotus Emeya", 7],
	["amg_gt3", "AMG GT3", 10],
	["mustang_gt3", "Mustang GT3", 13],
	["audi_rs5", "Audi RS5", 3],
	["gtr_r34", "Skyline GT-R", 8],
	["rally_car", "Rally Car", 5],
	["cutlass", "Cutlass '71", 0],
	["gallardo", "Gallardo", 12],
	["cybertruck", "Cybertruck", 9],
	["zonda", "Zonda Cinque", 20],
	["kia_k4", "Kia K4", 0],
	["ferrari_fxxk", "Ferrari FXX K", 22],
	["leaf_nismo", "Leaf Nismo RC", 6],
	["viper_acr", "Viper ACR", 14],
	["rx7_bn", "RX-7 BN Sports", 11],
	["aston_db12", "Aston DB12", 9],
	["mclaren_p1", "McLaren P1", 21],
	["huracan", "Huracan", 15],
	["supra", "Toyota Supra", 6],
	["gtr_gt1", "GT-R GT1", 17],
]
const FOLDER: String = "res://resources/cars/"
## Models that Git ignores, because they may not be shared.
const NOT_ON_GITHUB: Dictionary[String, String] = {
	"kia_k4": "res://assets/cars/kia_k4/kia_k4.gltf",
	"ferrari_fxxk": "res://assets/cars/ferrari_fxxk/ferrari_fxxk.gltf",
	"leaf_nismo": "res://assets/cars/leaf_nismo/leaf_nismo.gltf",
	"viper_acr": "res://assets/cars/viper_acr/viper_acr.gltf",
	"rx7_bn": "res://assets/cars/rx7_bn/rx7_bn.gltf",
	"aston_db12": "res://assets/cars/aston_db12/aston_db12.gltf",
	"mclaren_p1": "res://assets/cars/mclaren_p1/mclaren_p1.gltf",
	"huracan": "res://assets/cars/huracan/huracan.gltf",
	"gtr_gt1": "res://assets/cars/gtr_gt1/gtr_gt1.gltf",
}
## With fewer stars to earn than this, the cars need fewer too.
const ENOUGH_STARS: float = 28.0

## The lowest and highest value among all cars, for the bars in the menu.
const SPEED_RANGE := Vector2(126.0, 130.0)
const POWER_RANGE := Vector2(4000.0, 4500.0)
const GRIP_RANGE := Vector2(2.05, 2.45)
const BRAKE_RANGE := Vector2(55.0, 68.0)

## The cars this copy of the game has. The version for everyone is made without the cars that
## may not be shared, so their files are missing there.
static var paths: Array[String] = []
static var names: Array[String] = []
static var stars_needed: Array[int] = []


static func _static_init() -> void:
	var share := minf(1.0, Progress.get_most_stars() / ENOUGH_STARS)
	for car: Array in ALL:
		var path: String = FOLDER + car[0] + ".tres"
		if ResourceLoader.exists(path) and ResourceLoader.exists(NOT_ON_GITHUB.get(car[0], path)):
			paths.append(path)
			names.append(car[1])
			stars_needed.append(ceili(car[2] * share))


## How many cars there are.
static func get_count() -> int:
	return paths.size()


## Loads one car. Only the cars that are needed take up memory.
static func get_car(index: int) -> CarSpec:
	return load(paths[posmod(index, get_count())]) as CarSpec
