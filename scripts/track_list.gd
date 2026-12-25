class_name TrackList
## Every track in the game, in the order the menu shows them. To add a track, make
## its scene in scenes/tracks/ and add a line to every list.

const PATHS: Array[String] = [
	"res://scenes/circuit.tscn",
	"res://scenes/tracks/monaco.tscn",
	"res://scenes/tracks/nurburgring.tscn",
	"res://scenes/tracks/suzuka.tscn",
	"res://scenes/tracks/silverstone.tscn",
	"res://scenes/tracks/spa.tscn",
	"res://scenes/tracks/motegi.tscn",
	"res://scenes/tracks/snow_pass.tscn",
	"res://scenes/tracks/highway.tscn",
	"res://scenes/tracks/motor_city.tscn",
]

## The model of the last track. Git ignores it.
const LAST_MODEL: String = "res://assets/tracks/motor_city/motor_city.gltf"

## The middle of each track's road, in the same order. These files are small, so
## the menu can draw a map without loading the whole track.
const ROUTES: Array[String] = [
	"res://resources/tracks/home.tres",
	"res://resources/tracks/monaco.tres",
	"res://resources/tracks/nurburgring.tres",
	"res://resources/tracks/suzuka.tres",
	"res://resources/tracks/silverstone.tres",
	"res://resources/tracks/spa.tres",
	"res://resources/tracks/motegi.tres",
	"res://resources/tracks/snow_pass.tres",
	"res://resources/tracks/highway.tres",
	"res://resources/tracks/motor_city.tres",
]

const NAMES: Array[String] = [
	"Home Circuit", "Monaco Coast", "Nürburgring GP", "Suzuka", "Silverstone", "Spa 1992",
	"Twin Ring Motegi", "Snow Pass", "Highway Loop", "Motor City",
]

## Lap times in seconds for bronze, silver and gold. Gold is a little slower than the quickest
## rival on Medium, who laps in about 28.8, 79.9, 99.4, 127, 122, 140, 114, 71.5, 70 and 92
## seconds. Making medals harder would take stars away from players.
const MEDAL_TIMES: Array[Array] = [
	[35.5, 32.0, 29.5],
	[101.0, 91.5, 84.5],
	[124.0, 112.0, 103.5],
	[156.0, 141.0, 130.5],
	[149.0, 134.5, 124.5],
	[171.0, 154.0, 142.5],
	[139.0, 126.0, 116.0],
	[89.0, 80.0, 74.0],
	[86.0, 77.5, 71.5],
	[112.0, 101.0, 93.0],
]


## How many tracks this copy of the game has. The model of the last one may not be shared, so
## it can be missing.
static func get_count() -> int:
	return PATHS.size() if ResourceLoader.exists(LAST_MODEL) else PATHS.size() - 1


static func get_route(index: int) -> Curve3D:
	return load(ROUTES[index]) as Curve3D


static func make_track(index: int) -> Track:
	return (load(PATHS[index]) as PackedScene).instantiate() as Track
