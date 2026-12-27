class_name TrackList
## Every track in the game, in the order the menu shows them. To add a track, make its scene in
## scenes/tracks/ and its route in resources/tracks/, and add a line here.

## The scene, the middle of the road, the name, and the lap times in seconds for bronze, silver
## and gold. Gold is a little slower than the quickest rival on Medium. Making medals harder
## would take stars away from players.
## The routes are small files, so the menu can draw a map without loading the whole track.
const ALL: Array[Array] = [
	["res://scenes/circuit.tscn", "home", "Home Circuit", [35.5, 32.0, 29.5]],
	["res://scenes/tracks/monaco.tscn", "monaco", "Monaco Coast", [101.0, 91.5, 84.5]],
	["res://scenes/tracks/nurburgring.tscn", "nurburgring", "Nürburgring GP", [124.0, 112.0, 103.5]],
	["res://scenes/tracks/suzuka.tscn", "suzuka", "Suzuka", [156.0, 141.0, 130.5]],
	["res://scenes/tracks/silverstone.tscn", "silverstone", "Silverstone", [149.0, 134.5, 124.5]],
	["res://scenes/tracks/spa.tscn", "spa", "Spa 1992", [171.0, 154.0, 142.5]],
	["res://scenes/tracks/motegi.tscn", "motegi", "Twin Ring Motegi", [139.0, 126.0, 116.0]],
	["res://scenes/tracks/snow_pass.tscn", "snow_pass", "Snow Pass", [89.0, 80.0, 74.0]],
	["res://scenes/tracks/highway.tscn", "highway", "Highway Loop", [86.0, 77.5, 71.5]],
	["res://scenes/tracks/motor_city.tscn", "motor_city", "Motor City", [112.0, 101.0, 93.0]],
	["res://scenes/tracks/yas_marina.tscn", "yas_marina", "Yas Marina", [157.5, 142.5, 131.5]],
	["res://scenes/tracks/fuji.tscn", "fuji", "Fuji Speedway", [125.0, 113.5, 104.5]],
	["res://scenes/tracks/cota.tscn", "cota", "Circuit of the Americas", [154.5, 140.0, 129.0]],
	["res://scenes/tracks/monza.tscn", "monza", "Monza 1998", [138.0, 125.0, 115.0]],
]
const ROUTE_FOLDER: String = "res://resources/tracks/"
## Models that Git ignores, because they may not be shared.
const NOT_ON_GITHUB: Dictionary[String, String] = {
	"motor_city": "res://assets/tracks/motor_city/motor_city.gltf",
	"yas_marina": "res://assets/tracks/yas_marina/yas_marina.gltf",
	"fuji": "res://assets/tracks/fuji/fuji.gltf",
	"cota": "res://assets/tracks/cota/cota.gltf",
	"monza": "res://assets/tracks/monza/monza.gltf",
}

## The tracks this copy of the game has. The version for everyone is made without the tracks
## that may not be shared, so their files are missing there.
static var paths: Array[String] = []
static var routes: Array[String] = []
static var names: Array[String] = []
static var medal_times: Array[Array] = []


static func _static_init() -> void:
	for track: Array in ALL:
		var path: String = track[0]
		if ResourceLoader.exists(path) and ResourceLoader.exists(NOT_ON_GITHUB.get(track[1], path)):
			paths.append(path)
			routes.append(ROUTE_FOLDER + track[1] + ".tres")
			names.append(track[2])
			medal_times.append(track[3])


## How many tracks this copy of the game has.
static func get_count() -> int:
	return paths.size()


static func get_route(index: int) -> Curve3D:
	return load(routes[index]) as Curve3D


static func make_track(index: int) -> Track:
	return (load(paths[index]) as PackedScene).instantiate() as Track
