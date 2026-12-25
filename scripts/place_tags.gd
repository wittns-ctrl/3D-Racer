class_name PlaceTags
extends Control
## Small signs above the other cars that say who is 1st, 2nd, 3rd and so on. The Hud
## tells it which race to follow.

## How high above the road the point of a sign is.
@export_range(1.0, 5.0, 0.1, "suffix:m") var height: float = 1.9
@export_range(10, 60, 1) var font_size: int = 24
## Closer than this, a sign has its full size.
@export_range(5.0, 100.0, 1.0, "suffix:m") var full_size_distance: float = 18.0
## Signs are never smaller than this.
@export_range(0.2, 1.0, 0.05) var smallest: float = 0.6
## Cars further away than this have no sign. The signs fade out before it.
@export_range(50.0, 1000.0, 10.0, "suffix:m") var furthest: float = 350.0

const FIRST_COLORS: Array[Color] = [
	Color(1.0, 0.78, 0.18), Color(0.82, 0.86, 0.92), Color(0.86, 0.54, 0.3)]
const OTHER_COLOR := Color(0.1, 0.12, 0.16)
const PADDING := Vector2(11.0, 3.0)
const POINT_SIZE: float = 8.0

var race: Race


func _process(_delta: float) -> void:
	if race != null:
		queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if race == null or camera == null:
		return
	# Backwards, so the car in front is drawn last, on top.
	for i in range(race.standings.size() - 1, -1, -1):
		var car := race.standings[i].car
		if not is_instance_valid(car) or car == race.player:
			continue
		var spot := car.get_global_transform_interpolated().origin + Vector3.UP * height
		var distance := camera.global_position.distance_to(spot)
		if distance < furthest and not camera.is_position_behind(spot):
			_draw_sign(camera.unproject_position(spot), i, distance)


func _draw_sign(point: Vector2, index: int, distance: float) -> void:
	var share := clampf(full_size_distance / distance, smallest, 1.0)
	var alpha := smoothstep(furthest, furthest * 0.7, distance)
	var font := get_theme_default_font()
	var text := TextFormat.place(index + 1)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := text_size + PADDING * 2.0
	var is_medal := index < FIRST_COLORS.size()
	var color := Color(FIRST_COLORS[index] if is_medal else OTHER_COLOR, 0.92 * alpha)
	var text_color := Color(Color(0.05, 0.05, 0.06) if is_medal else Color.WHITE, alpha)
	draw_set_transform(point, 0.0, Vector2.ONE * share)
	var corner := Vector2(-box.x / 2.0, -box.y - POINT_SIZE)
	var plate := StyleBoxFlat.new()
	plate.bg_color = color
	plate.set_corner_radius_all(7)
	draw_style_box(plate, Rect2(corner, box))
	draw_colored_polygon(PackedVector2Array([
			Vector2(-POINT_SIZE, -POINT_SIZE), Vector2(POINT_SIZE, -POINT_SIZE), Vector2.ZERO]), color)
	draw_string(font, corner + Vector2(PADDING.x, PADDING.y + font.get_ascent(font_size)), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
	draw_set_transform(Vector2.ZERO)
