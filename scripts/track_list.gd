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
## quickest rival on Normal, who laps in 27.7, 83, 111, 135, 132 and 147 seconds.
const MEDAL_TIMES: Array[Array] = [
	[33.0, 29.5, 27.5],
	[98.0, 88.0, 83.0],
	[130.0, 117.0, 110.0],
	[160.0, 143.0, 135.0],
	[156.0, 140.0, 132.0],
	[174.0, 156.0, 147.0],
]


static func get_route(index: int) -> Curve3D:
	return load(ROUTES[index]) as Curve3D


static func make_track(index: int) -> Track:
	return (load(PATHS[index]) as PackedScene).instantiate() as Track
