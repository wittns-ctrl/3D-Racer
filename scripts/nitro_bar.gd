class_name NitroBar
extends Control
## Shows how much nitro is left, in three parts. The frame lights up when a second
## press gives a Perfect Nitro.

const FACE_COLOR := Color(0.04, 0.05, 0.07, 0.6)
const EMPTY_COLOR := Color(1.0, 1.0, 1.0, 0.12)
const FILL_COLOR := Color(0.2, 0.65, 1.0)
const FULL_COLOR := Color(1.0, 0.82, 0.3)
const COLORS: Dictionary[ArcadeHandling.Nitro, Color] = {
	ArcadeHandling.Nitro.NORMAL: Color(1.0, 0.55, 0.15),
	ArcadeHandling.Nitro.PERFECT: Color(0.45, 0.9, 1.0),
	ArcadeHandling.Nitro.SHOCKWAVE: Color(0.85, 0.4, 1.0),
}
const NAMES: Dictionary[ArcadeHandling.Nitro, String] = {
	ArcadeHandling.Nitro.NORMAL: "NITRO",
	ArcadeHandling.Nitro.PERFECT: "PERFECT NITRO",
	ArcadeHandling.Nitro.SHOCKWAVE: "SHOCKWAVE",
}
const PARTS: int = 3
const GAP: float = 5.0
const BAR_HEIGHT: float = 16.0
const TEXT_SIZE: int = 20

## Set by the HUD.
var handling: ArcadeHandling


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if handling == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), FACE_COLOR)
	var bar := Rect2(10.0, size.y - BAR_HEIGHT - 8.0, size.x - 20.0, BAR_HEIGHT)
	var color := FULL_COLOR if handling.nitro >= 0.99 else FILL_COLOR
	color = COLORS.get(handling.nitro_kind, color)
	var part_width := (bar.size.x - GAP * (PARTS - 1)) / PARTS
	for i in PARTS:
		var part := Rect2(bar.position.x + i * (part_width + GAP), bar.position.y, part_width, BAR_HEIGHT)
		var filled := clampf(handling.nitro * PARTS - i, 0.0, 1.0)
		draw_rect(part, EMPTY_COLOR)
		draw_rect(Rect2(part.position, Vector2(part_width * filled, BAR_HEIGHT)), color)
	if handling.is_perfect_time():
		draw_rect(bar.grow(3.0), COLORS[ArcadeHandling.Nitro.PERFECT], false, 3.0)
	draw_string(get_theme_default_font(), Vector2(0.0, 24.0), _get_text(),
			HORIZONTAL_ALIGNMENT_CENTER, size.x, TEXT_SIZE, color)


func _get_text() -> String:
	if handling.is_perfect_time():
		return "PRESS AGAIN!"
	if handling.is_boosting():
		return NAMES[handling.nitro_kind]
	return "DRIFT" if handling.is_drifting else "NITRO"
