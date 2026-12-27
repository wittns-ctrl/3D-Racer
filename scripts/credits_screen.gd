extends CanvasLayer
## Who made the models, sounds and pictures, and their licenses. Most licenses ask for this.
## Used by the main menu: call open(), then wait for closed. Keep it the same as CREDITS.md.

signal closed

const SCROLL_STEP: float = 60.0
const TITLE_COLOR: String = "#ffd14d"

## Each one: a file that uses it, the title, the author, the license and the page. It is left out
## when this copy of the game doesn't have the file.
const CARS: Array[Array] = [
	["res://resources/cars/la_ferrari.tres",
		"2013 Ferrari La Ferrari", "OUTPISTON", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2013-ferrari-la-ferrari-042d874f36464d27be3598c39cc73164"],
	["res://resources/cars/corvette_c7.tres",
		"Chevrolet Corvette (C7)", "Martin Trafas", "CC BY 4.0",
		"https://sketchfab.com/3d-models/chevrolet-corvette-c7-2b509d1bce104224b147c81757f6f43a"],
	["res://resources/cars/bmw_m4.tres",
		"BMW M4 Modified Widebody @knitro_builds", "knitro_builds", "CC BY 4.0",
		"https://sketchfab.com/3d-models/bmw-m4-modified-widebody-knitro-builds-6e325ec23a0f41c08366472b34b8f8c8"],
	["res://resources/cars/shelby_gt500.tres",
		"Ford Mustang Shelby GT500", "Jiaxing", "CC BY 4.0",
		"https://sketchfab.com/3d-models/ford-mustang-shelby-gt500-0eaa7a16796540f29461ddae05ecdeb3"],
	["res://resources/cars/challenger.tres",
		"( FREE ) Dodge Challenger SRT", "SDC PERFORMANCE™️", "CC BY 4.0",
		"https://sketchfab.com/3d-models/free-dodge-challenger-srt-38a1fd572beb433fa2d26d8c1070c8fa"],
	["res://resources/cars/lotus_emeya.tres",
		"2025 Lotus Emeya", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2025-lotus-emeya-2a8bf6c9275c4a4ea951caf0f5e21077"],
	["res://resources/cars/amg_gt3.tres",
		"Mercedes AMG GT3 Evo 2020 | www.vecarz.com", "vecarz", "CC BY 4.0",
		"https://sketchfab.com/3d-models/mercedes-amg-gt3-evo-2020-wwwvecarzcom-39e77243109f4e5cb7134b6f31c8f619"],
	["res://resources/cars/audi_rs5.tres",
		"Audi RS5", "WillisChiejina", "CC BY 4.0",
		"https://sketchfab.com/3d-models/audi-rs5-75d636ab26b1423ca61ffd0fd758fd0a"],
	["res://resources/cars/gtr_r34.tres",
		"GTR-r34", "ARjun.JS", "CC BY 4.0",
		"https://sketchfab.com/3d-models/gtr-r34-f040d64eefbb41fc9766aef2fd1f0f0a"],
	["res://resources/cars/rally_car.tres",
		"Rally Car", "SpatialNeglect", "CC BY-NC 4.0",
		"https://sketchfab.com/3d-models/rally-car-e0dfd3b6d19947df85002fd8de0a3a02"],
	["res://resources/cars/cutlass.tres",
		"Oldsmobile Cutlass Supreme Sedan '71", "Barbo", "CC BY 4.0",
		"https://sketchfab.com/3d-models/oldsmobile-cutlass-supreme-sedan-71-78f76d386a4341b0b71745bdc50fd5ab"],
	["res://resources/cars/gallardo.tres",
		"Lamborghini Gallardo 2010", "Artem P", "CC BY 4.0",
		"https://sketchfab.com/3d-models/lamborghini-gallardo-2010-ff0eb2242d0e42eb8b7034b4db639e56"],
	["res://resources/cars/cybertruck.tres",
		"Tesla // Cyber truck", "Alpaq", "CC BY 4.0",
		"https://sketchfab.com/3d-models/tesla-cyber-truck-75ab7668aad54e5886712f556ab78abc"],
	["res://resources/cars/zonda.tres",
		"2010 Pagani Zonda Cinque Roadster", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2010-pagani-zonda-cinque-roadster-b9c91454535f4709981e9c0fc58df7ba"],
	["res://resources/cars/kia_k4.tres",
		"Kia K4 Hatchback (2025)", "geyges", "SKETCHFAB Standard",
		"https://sketchfab.com/3d-models/kia-k4-hatchback-2025-816cdf6932b5480988448fc2253b3d47"],
	["res://resources/cars/ferrari_fxxk.tres",
		"2015 Ferrari FXX K", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2015-ferrari-fxx-k-8508899a06754aee90286c9bceabe63c"],
	["res://resources/cars/leaf_nismo.tres",
		"2018 Nissan Leaf Nismo RC Concept", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2018-nissan-leaf-nismo-rc-concept-7536c5ec58b84e63ada6e4953f5c9f35"],
	["res://resources/cars/viper_acr.tres",
		"2016 Dodge Viper ACR", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2016-dodge-viper-acr-f9849ec2069343f4a7fafbc94f5e80c0"],
	["res://resources/cars/rx7_bn.tres",
		"2018 BN Sports BLS FD RX7", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2018-bn-sports-bls-fd-rx7-5bc518f3c2664ae2ad7b0a0783759b09"],
	["res://resources/cars/aston_db12.tres",
		"2024 Aston Martin DB12", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2024-aston-martin-db12-8c4ca9512b5344b394df814642be2f3d"],
	["res://resources/cars/mclaren_p1.tres",
		"Mclaren P1 | www.vecarz.com", "vecarz", "CC BY 4.0",
		"https://sketchfab.com/3d-models/mclaren-p1-wwwvecarzcom-adae2edc721e4ce7b31c1d06a581e30a"],
	["res://resources/cars/huracan.tres",
		"Lamborghini Huracan", "Outlaw Games™", "CC BY-NC 4.0",
		"https://sketchfab.com/3d-models/lamborghini-huracan-f4004ef10bd44845b3cece359e6a6b2e"],
	["res://resources/cars/supra.tres",
		"Toyota Supra", "Jiaxing", "CC BY 4.0",
		"https://sketchfab.com/3d-models/toyota-supra-b7616ec43ecf4ffd8ed810d94f15eea6"],
	["res://resources/cars/gtr_gt1.tres",
		"2011 Nissan GT-R GT1 Sumo Power GT 21", "Ddiaz Design", "CC BY-NC-SA 4.0",
		"https://sketchfab.com/3d-models/2011-nissan-gt-r-gt1-sumo-power-gt-21-716989511228413d92d30301da144f24"],
]
const TRACKS: Array[Array] = [
	["res://scenes/tracks/motegi.tscn",
		"Mobility Resort Motegi (Twin Ring)", "Kevin Love SketchFab", "CC BY 4.0",
		"https://sketchfab.com/3d-models/mobility-resort-motegi-twin-ring-c58a54bc35bc4c52984e3cbef912e3a3"],
	["res://scenes/tracks/snow_pass.tscn",
		"Snowy Mountain Road Scene", "99.Miles", "CC BY 4.0",
		"https://sketchfab.com/3d-models/snowy-mountain-road-scene-504729dd1afc4ff0a7dd17687ccd71a1"],
	["res://scenes/tracks/highway.tscn",
		"American Road 4-Lane Highway", "jimbogies", "CC BY 4.0",
		"https://sketchfab.com/3d-models/american-road-4-lane-highway-760b272dad2444f4aed3633a1c9e8646"],
	["res://scenes/tracks/motor_city.tscn",
		"burnout revenge - motor city long circuit", "amogusstrikesback2", "CC BY 4.0",
		"https://sketchfab.com/3d-models/burnout-revenge-motor-city-long-circuit-faae901ef1c94f6d87dcf29816603dc9"],
	["res://scenes/tracks/monaco.tscn",
		"Asphalt 8 - Monaco/Azure Coast", "amogusstrikesback2", "CC BY 4.0",
		"https://sketchfab.com/3d-models/asphalt-8-monacoazure-coast-234669ebbee74b2c8d5f5e5e5c47b796"],
	["res://scenes/tracks/yas_marina.tscn",
		"Yas Marina Circuit Abu Dhabi 2021 layout", "Dave Love SketchFab", "CC BY 4.0",
		"https://sketchfab.com/3d-models/yas-marina-circuit-abu-dhabi-2021-layout-c41b4e19912b4d79886bcd8d7d2536af"],
	["res://scenes/tracks/fuji.tscn",
		"race driver grid ds - fuji speedway", "amogusstrikesback2", "CC BY 4.0",
		"https://sketchfab.com/3d-models/race-driver-grid-ds-fuji-speedway-209ea0c14eba416690b73b5841800708"],
	["res://scenes/tracks/cota.tscn",
		"circuit of the americas", "amogusstrikesback2", "CC BY 4.0",
		"https://sketchfab.com/3d-models/circuit-of-the-americas-e1e94a86bba442309816bb7eb7fa1cb6"],
	["res://scenes/tracks/monza.tscn",
		"Monza Circuit 1998 layout", "Dave Bored SketchFab", "CC BY 4.0",
		"https://sketchfab.com/3d-models/monza-circuit-1998-layout-01ee75b53e6d4e2895b6f69ea9cb4f5c"],
]
const LICENSES: Dictionary[String, String] = {
	"CC BY 4.0": "https://creativecommons.org/licenses/by/4.0/",
	"CC BY-NC 4.0": "https://creativecommons.org/licenses/by-nc/4.0/",
	"CC BY-NC-SA 4.0": "https://creativecommons.org/licenses/by-nc-sa/4.0/",
}
const CHANGES: String = "Changes made: scaled to real size, wheels and brakes separated so they \
can turn, models made simpler, pictures made smaller, and new paint, glass and road materials. \
The tracks were sorted into parts, with holes filled, new barriers and water, \
and small things beside the road left out. Snow Pass and Highway Loop are new laps \
built from pieces of those models. Changed CC BY-NC-SA models keep that same license."
const SOUNDS: Array[String] = [
	"The engines were made for this game. The recordings are:",
	"\"Car Acceleration Inside Car\", \"Car Engine Revving\" and \"Nissan Maxima Burnout\" by freesound_community",
	"\"Podcast Music Intro Version 6\", \"Upbeat Background Music Logo Version Rise\" and \"Upbeat Advertising Version 7\" by BombinSound",
	"\"Car Car Music\" by Alex Morgan",
	"\"Car Crash Sound Effect\" by Dragon Studio",
	"Drift sound 110063 by olenchic",
	"\"Fast Car Passing Sound\" by moeeza3",
]
const PICTURES: Array[String] = [
	"Sky: \"German Town Street\" by Alexander Scholten, Poly Haven, CC0 1.0",
	"Road: \"Asphalt Track\" by Dimitrios Savva, Poly Haven, CC0 1.0",
	"Shape of the driver's hands: MakeHuman base mesh by the MakeHuman community, CC0 1.0",
]
const MARKS: String = "The names and logos of cars, circuits and sponsors belong to their owners. \
This free fan game is not connected to or approved by any of them."

@onready var _text: RichTextLabel = $Shade/Centre/Panel/Rows/Text
@onready var _back_button: Button = $Shade/Centre/Panel/Rows/Back


func _ready() -> void:
	hide()
	_back_button.pressed.connect(close)
	_text.meta_clicked.connect(func(page: Variant) -> void: OS.shell_open(str(page)))


func open() -> void:
	if _text.text.is_empty():
		_text.text = _write()
	_text.scroll_to_line(0)
	show()
	_back_button.grab_focus()


func close() -> void:
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	for way: Array in [["ui_down", 1.0], ["ui_up", -1.0]]:
		if event.is_action_pressed(way[0], true):
			_text.get_v_scroll_bar().value += SCROLL_STEP * float(way[1])
			get_viewport().set_input_as_handled()


func _write() -> String:
	var lines := PackedStringArray()
	lines.append(_title("Cars"))
	lines.append_array(_list(CARS))
	lines.append(_title("Tracks"))
	lines.append("Home Circuit: made for this game")
	lines.append_array(_list(TRACKS))
	lines.append(CHANGES)
	lines.append(_title("Sounds and music"))
	lines.append_array(SOUNDS)
	lines.append(_title("Sky and road"))
	lines.append_array(PICTURES)
	lines.append(_title("Names and logos"))
	lines.append(MARKS)
	lines.append(_title("Godot Engine"))
	lines.append("This game is made with Godot Engine: [url]https://godotengine.org[/url]")
	lines.append(_plain(Engine.get_license_text()))
	lines.append(_title("Software inside Godot"))
	for part in Engine.get_copyright_info():
		var owners := PackedStringArray()
		for piece: Dictionary in part.parts:
			owners.append("%s (%s)" % [", ".join(PackedStringArray(piece.copyright)), piece.license])
		lines.append(_plain("%s: %s" % [part.name, "; ".join(owners)]))
	var licenses := Engine.get_license_info()
	for license: String in licenses:
		lines.append("\n[b]%s[/b]\n%s" % [_plain(license), _plain(licenses[license])])
	return "\n".join(lines)


func _list(items: Array[Array]) -> PackedStringArray:
	var lines := PackedStringArray()
	for item in items:
		if not ResourceLoader.exists(item[0]):
			continue
		var license: String = item[3]
		if LICENSES.has(license):
			license = "[url=%s]%s[/url]" % [LICENSES[license], license]
		lines.append("\"%s\" by %s, %s\n[url]%s[/url]\n" % [_plain(item[1]), _plain(item[2]), license, item[4]])
	return lines


func _title(words: String) -> String:
	return "\n[font_size=26][color=%s]%s[/color][/font_size]" % [TITLE_COLOR, words]


## Square brackets would be read as commands.
func _plain(words: String) -> String:
	return words.replace("[", "[lb]")
