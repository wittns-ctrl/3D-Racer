class_name CarStyle
extends RefCounted
## How the player made one car look, and which tyres it has. Every car has its own style,
## saved in user://garage.cfg. CarStyler puts it on the model. A choice of 0 always means
## the car as it comes.

enum Part { PAINT, FINISH, STRIPES, STRIPE_COLOR, RIMS, CALIPERS, WINDOWS, TYRES, TYRE_LINE }

const SAVE_PATH: String = "user://garage.cfg"
## The names of the parts in the file.
const KEYS: Array[String] = [
	"paint", "finish", "stripes", "stripe_color", "rims", "calipers", "windows", "tyres", "tyre_line"]

const PAINT_NAMES: Array[String] = [
	"Original", "Racing red", "Burgundy", "Orange", "Yellow", "Lime", "Racing green", "Turquoise",
	"Sky blue", "Royal blue", "Midnight blue", "Purple", "Pink", "White", "Silver", "Graphite", "Black"]
const PAINTS: Array[Color] = [
	Color.TRANSPARENT, Color(0.72, 0.02, 0.02), Color(0.27, 0.01, 0.04), Color(0.95, 0.4, 0.03),
	Color(0.93, 0.68, 0.02), Color(0.45, 0.75, 0.05), Color(0.02, 0.2, 0.1), Color(0.02, 0.55, 0.52),
	Color(0.25, 0.55, 0.85), Color(0.03, 0.16, 0.65), Color(0.02, 0.04, 0.17), Color(0.27, 0.06, 0.5),
	Color(0.88, 0.25, 0.5), Color(0.88, 0.88, 0.86), Color(0.58, 0.6, 0.62), Color(0.17, 0.18, 0.2),
	Color(0.015, 0.015, 0.018)]
const FINISH_NAMES: Array[String] = ["Gloss", "Metallic", "Pearl", "Satin", "Matte"]
const STRIPE_NAMES: Array[String] = ["None", "Two stripes", "One wide stripe", "Along the sides"]
const STRIPE_COLOR_NAMES: Array[String] = ["White", "Black", "Red", "Yellow", "Blue", "Silver", "Orange"]
const STRIPE_COLORS: Array[Color] = [
	Color(0.88, 0.88, 0.86), Color(0.015, 0.015, 0.018), Color(0.7, 0.02, 0.02), Color(0.93, 0.68, 0.02),
	Color(0.03, 0.16, 0.65), Color(0.58, 0.6, 0.62), Color(0.95, 0.4, 0.03)]
const RIM_NAMES: Array[String] = [
	"Original", "Silver", "Graphite", "Black", "White", "Bronze", "Gold", "Red", "Blue"]
const RIMS: Array[Color] = [
	Color.TRANSPARENT, Color(0.72, 0.73, 0.75), Color(0.2, 0.21, 0.23), Color(0.02, 0.02, 0.022),
	Color(0.85, 0.85, 0.84), Color(0.42, 0.25, 0.12), Color(0.8, 0.56, 0.18), Color(0.6, 0.03, 0.03),
	Color(0.04, 0.15, 0.55)]
const CALIPER_NAMES: Array[String] = [
	"Original", "Red", "Yellow", "Orange", "Green", "Blue", "Gold", "Silver", "Black"]
const CALIPERS: Array[Color] = [
	Color.TRANSPARENT, Color(0.7, 0.02, 0.02), Color(0.92, 0.66, 0.02), Color(0.95, 0.4, 0.03),
	Color(0.15, 0.6, 0.08), Color(0.03, 0.2, 0.7), Color(0.75, 0.52, 0.17), Color(0.6, 0.61, 0.63),
	Color(0.025, 0.025, 0.028)]
const WINDOW_NAMES: Array[String] = ["Original", "Light tint", "Dark tint", "Black"]
## How much light the glass holds back.
const WINDOWS: Array[float] = [0.0, 0.6, 0.8, 0.94]
const TYRE_NAMES: Array[String] = ["Road", "Racing", "Rain", "Drift"]
const TYRE_FACTS: Array[String] = [
	"Road tyres: good at everything.",
	"Racing tyres: more grip on dry road, slippery in puddles.",
	"Rain tyres: hold on in puddles, a little less grip when dry.",
	"Drift tyres: the back slides out easily.",
]
const TYRE_LINE_NAMES: Array[String] = ["None", "White", "Yellow", "Red", "Blue", "Green"]
const TYRE_LINES: Array[Color] = [
	Color.TRANSPARENT, Color(0.8, 0.8, 0.78), Color(0.88, 0.62, 0.02), Color(0.7, 0.03, 0.03),
	Color(0.05, 0.25, 0.75), Color(0.08, 0.5, 0.12)]

## Grip of each kind of tyre compared with the road tyres: front, rear, and in puddles.
const TYRE_GRIP: Array[Vector3] = [
	Vector3(1.0, 1.0, 1.0), Vector3(1.03, 1.03, 0.78), Vector3(0.97, 0.97, 1.2), Vector3(1.0, 0.9, 0.95)]

## A choice for each Part, in the same order.
var choices: Array[int] = []


func _init() -> void:
	choices.resize(KEYS.size())
	choices.fill(0)


static func get_names(part: Part) -> Array[String]:
	match part:
		Part.PAINT:
			return PAINT_NAMES
		Part.FINISH:
			return FINISH_NAMES
		Part.STRIPES:
			return STRIPE_NAMES
		Part.STRIPE_COLOR:
			return STRIPE_COLOR_NAMES
		Part.RIMS:
			return RIM_NAMES
		Part.CALIPERS:
			return CALIPER_NAMES
		Part.WINDOWS:
			return WINDOW_NAMES
		Part.TYRES:
			return TYRE_NAMES
	return TYRE_LINE_NAMES


## The colours of the choices, or an empty list for a part without colours.
static func get_colors(part: Part) -> Array[Color]:
	match part:
		Part.PAINT:
			return PAINTS
		Part.STRIPE_COLOR:
			return STRIPE_COLORS
		Part.RIMS:
			return RIMS
		Part.CALIPERS:
			return CALIPERS
		Part.TYRE_LINE:
			return TYRE_LINES
	return []


## The colour that was chosen. Transparent if there is none.
func get_color(part: Part) -> Color:
	var colors := get_colors(part)
	return Color.TRANSPARENT if colors.is_empty() else colors[choices[part]]


func get_grip() -> Vector3:
	return TYRE_GRIP[choices[Part.TYRES]]


func is_original() -> bool:
	return choices.all(func(choice: int) -> bool: return choice == 0)


static func load_for(car: int) -> CarStyle:
	var style := CarStyle.new()
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) == OK:
		for part in KEYS.size():
			# Ignore values that make no sense, in case the file was edited by hand.
			style.choices[part] = clampi(int(file.get_value(_get_section(car), KEYS[part], 0)),
					0, get_names(part as Part).size() - 1)
	return style


func save_for(car: int) -> void:
	var file := ConfigFile.new()
	# The other cars stay in the file.
	file.load(SAVE_PATH)
	for part in KEYS.size():
		file.set_value(_get_section(car), KEYS[part], choices[part])
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_warning("Could not save the style of the car: %s" % error_string(error))


## The name of the car's file, so a style stays with its car when the list changes.
static func _get_section(car: int) -> String:
	return CarList.paths[car].get_file().get_basename()
