shader_type sky;
// Shows an HDRI photo as the sky. The photo's real sun is thousands of times
// brighter than the sky, so it is capped here: the Sun light in the scene
// provides that light instead, along with the shadows.

uniform sampler2D panorama : source_color, filter_linear, repeat_enable, hint_default_black;
uniform float brightness : hint_range(0.0, 4.0) = 1.0;
// Cap for lighting and reflections. Keep it low, to avoid lighting things twice.
uniform float lighting_cap : hint_range(1.0, 100.0) = 10.0;
// Cap for the sun you see in the sky.
uniform float visible_cap : hint_range(1.0, 1000.0) = 60.0;

// Hides the photo's buildings and trees, for maps with their own scenery. 0.17
// starts the sky 30 degrees up in the photo.
uniform float horizon_lift : hint_range(0.0, 0.4) = 0.0;

void sky() {
	vec2 place = SKY_COORDS;
	if (horizon_lift > 0.0) {
		place.y = min(place.y, 0.5) * (1.0 - 2.0 * horizon_lift);
	}
	vec3 color = texture(panorama, place).rgb;
	float cap = AT_CUBEMAP_PASS ? lighting_cap : visible_cap;
	// Scale the whole colour down, so the capped sun keeps its tint.
	float brightest = max(max(color.r, color.g), max(color.b, 0.0001));
	COLOR = color * min(1.0, cap / brightest) * brightness;
}
