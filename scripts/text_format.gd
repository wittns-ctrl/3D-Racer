class_name TextFormat
## Turns numbers into text for the screen.

const KM_PER_MILE: float = 1.609344


## Turns 83.456 into "1:23.456".
static func time(seconds: float) -> String:
	var thousandths := roundi(seconds * 1000.0)
	return "%d:%02d.%03d" % [
		thousandths / 60000, thousandths / 1000 % 60, thousandths % 1000]


## The speed in the player's unit, from km/h.
static func speed(kmh: float) -> float:
	return kmh / KM_PER_MILE if GameSettings.miles else kmh


static func speed_unit() -> String:
	return "mph" if GameSettings.miles else "km/h"


## Turns 87.5 into "1:27.5".
static func short_time(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


## Turns 1 into "1st", 2 into "2nd" and so on.
static func place(number: int) -> String:
	var ending := "th"
	if number % 100 < 11 or number % 100 > 13:
		match number % 10:
			1: ending = "st"
			2: ending = "nd"
			3: ending = "rd"
	return "%d%s" % [number, ending]
