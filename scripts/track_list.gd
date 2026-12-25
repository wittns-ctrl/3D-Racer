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
## quickest rival on Normal, who laps in 26.9, 78, 101, 125, 123 and 135 seconds.
const MEDAL_TIMES: Array[Array] = [
	[32.0, 29.0, 27.0],
	[94.0, 85.0, 79.0],
	[120.0, 108.0, 101.0],
	[148.0, 134.0, 125.0],
	[146.0, 131.0, 123.0],
	[161.0, 145.0, 136.0],
]


static func get_route(index: int) -> Curve3D:
	return load(ROUTES[index]) as Curve3D


static func make_track(index: int) -> Track:
	return (load(PATHS[index]) as PackedScene).instantiate() as Track
