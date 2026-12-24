class_name TrackList
## Every track in the game, in the order the menu shows them. To add a track, make
## its scene in scenes/tracks/ and add a line to both lists.

const PATHS: Array[String] = [
	"res://scenes/circuit.tscn",
	"res://scenes/tracks/monaco.tscn",
	"res://scenes/tracks/nurburgring.tscn",
	"res://scenes/tracks/suzuka.tscn",
	"res://scenes/tracks/silverstone.tscn",
	"res://scenes/tracks/spa.tscn",
]

const NAMES: Array[String] = [
	"Home Circuit", "Monaco Coast", "Nürburgring GP", "Suzuka", "Silverstone", "Spa 1992",
]


static func make_track(index: int) -> Track:
	return (load(PATHS[index]) as PackedScene).instantiate() as Track
