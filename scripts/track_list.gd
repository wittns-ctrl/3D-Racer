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
]

## The middle of each track's road, in the same order. These files are small, so
## the menu can draw a map without loading the whole track.
const ROUTES: Array[String] = [
	"res://resources/tracks/home.tres",
	"res://resources/tracks/monaco.tres",
	"res://resources/tracks/nurburgring.tres",
	"res://resources/tracks/suzuka.tres",
	"res://resources/tracks/silverstone.tres",
	"res://resources/tracks/spa.tres",
]

const NAMES: Array[String] = [
	"Home Circuit", "Monaco Coast", "Nürburgring GP", "Suzuka", "Silverstone", "Spa 1992",
]

## Lap times in seconds for bronze, silver and gold. Gold is about as fast as the
## quickest rival on Normal, who laps in 27.7, 80, 103, 127, 122 and 140 seconds.
const MEDAL_TIMES: Array[Array] = [
	[33.0, 30.0, 27.5],
	[96.0, 87.0, 80.5],
	[124.0, 111.0, 104.0],
	[151.0, 137.0, 128.0],
	[147.0, 132.0, 123.0],
	[166.0, 150.0, 140.0],
]


static func get_route(index: int) -> Curve3D:
	return load(ROUTES[index]) as Curve3D


static func make_track(index: int) -> Track:
	return (load(PATHS[index]) as PackedScene).instantiate() as Track
