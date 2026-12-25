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

// Turns the photo into golden hour: warm near the horizon and round the sun, and a
// deeper blue above. White changes nothing.
uniform vec3 horizon_tint : source_color = vec3(1.0);
uniform vec3 top_tint : source_color = vec3(1.0);

void sky() {
	vec2 place = SKY_COORDS;
	if (horizon_lift > 0.0) {
		place.y = min(place.y, 0.5) * (1.0 - 2.0 * horizon_lift);
	}
	vec3 color = texture(panorama, place).rgb;
	if (horizon_lift > 0.0 && EYEDIR.y < 0.0) {
		// Below the horizon there is only haze. Without this, the lowest line of the sky
		// would be stretched down in stripes.
		vec3 haze = vec3(0.0);
		for (int i = -4; i <= 4; i++) {
			haze += min(texture(panorama, place + vec2(float(i) * 0.02, 0.0)).rgb, vec3(2.0)) / 9.0;
		}
		color = mix(color, haze, smoothstep(0.0, 0.02, -EYEDIR.y));
		if (!AT_CUBEMAP_PASS) {
			color *= mix(1.0, 0.55, smoothstep(0.0, 0.4, -EYEDIR.y));
		}
	}
	float cap = AT_CUBEMAP_PASS ? lighting_cap : visible_cap;
	// Scale the whole colour down, so the capped sun keeps its tint.
	float brightest = max(max(color.r, color.g), max(color.b, 0.0001));
	color *= min(1.0, cap / brightest) * brightness;
	float height = clamp(EYEDIR.y, 0.0, 1.0);
	float near_sun = LIGHT0_ENABLED ? max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0) : 0.0;
	float warm = clamp(exp(-height * 5.0) + pow(near_sun, 5.0) * 0.6, 0.0, 1.0);
	COLOR = color * mix(top_tint, horizon_tint, warm);
}
