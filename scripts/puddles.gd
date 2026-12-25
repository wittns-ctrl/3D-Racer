class_name Puddles
## Finds the puddles that the road shaders draw, so a wheel is in the water exactly where
## you see it. This is the same calculation as water() in asphalt.gdshaderinc and the
## noise in noise.gdshaderinc. If you change one, change the other.

## The value in the shaders.
const USUAL_WETNESS: float = 0.3


static func is_water(spot: Vector3, wetness: float) -> bool:
	if wetness <= 0.0:
		return false
	var hollow := _layered_noise(Vector2(spot.x * 0.16 + 53.0, spot.z * 0.13 + 53.0))
	return hollow > lerpf(0.80, 0.34, wetness) + 0.0175


static func _layered_noise(place: Vector2) -> float:
	var total := _noise(place) * 0.5
	place = Vector2(1.6 * place.x - 1.2 * place.y, 1.2 * place.x + 1.6 * place.y) + Vector2(17.0, 17.0)
	total += _noise(place) * 0.3
	place = Vector2(1.6 * place.x - 1.2 * place.y, 1.2 * place.x + 1.6 * place.y) + Vector2(31.0, 31.0)
	return total + _noise(place) * 0.2


static func _noise(place: Vector2) -> float:
	var cell := place.floor()
	var part := place - cell
	part = part * part * (Vector2(3.0, 3.0) - 2.0 * part)
	return lerpf(
			lerpf(_hash(cell.x, cell.y), _hash(cell.x + 1.0, cell.y), part.x),
			lerpf(_hash(cell.x, cell.y + 1.0), _hash(cell.x + 1.0, cell.y + 1.0), part.x), part.y)


static func _hash(x: float, y: float) -> float:
	var a := fposmod(x * 0.1031, 1.0)
	var b := fposmod(y * 0.1031, 1.0)
	var add := a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
	return fposmod((a + add + b + add) * (a + add), 1.0)
