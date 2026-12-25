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

// 0 = day. Above that, it is night, and this is the brightness of the sky.
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 night_top : source_color = vec3(0.05, 0.09, 0.2);
uniform vec3 night_horizon : source_color = vec3(0.16, 0.22, 0.36);
uniform vec3 moon_color : source_color = vec3(0.95, 0.96, 1.0);

float star_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Stars, the moon, and the clouds of the photo in moonlight.
vec3 night_sky(vec3 photo, vec3 way) {
	float height = clamp(way.y, 0.0, 1.0);
	float cloud = smoothstep(0.35, 1.2, dot(photo, vec3(0.3, 0.5, 0.2)));
	vec3 color = mix(night_horizon, night_top, smoothstep(0.0, 0.5, height)) * (0.75 + 0.7 * cloud) * night;
	if (AT_CUBEMAP_PASS) {
		return color;
	}
	vec3 cell = floor(way * 170.0);
	float luck = star_hash(cell);
	vec3 middle = (cell + 0.5) / 170.0;
	float star = step(0.9965, luck) * smoothstep(0.0032, 0.0008, distance(way, normalize(middle)));
	color += star * (0.3 + 1.5 * fract(luck * 7919.0)) * smoothstep(0.04, 0.3, height) * (1.0 - 0.8 * cloud);
	if (LIGHT0_ENABLED) {
		float moon = dot(way, LIGHT0_DIRECTION);
		// Darker patches, as on the real moon.
		vec3 spot = (way - LIGHT0_DIRECTION * moon) * 90.0;
		float seas = 0.82 + 0.18 * sin(spot.x * 5.0 + 2.0 * sin(spot.y * 4.0)) * cos(spot.z * 6.0 + spot.y * 3.0);
		color += moon_color * seas * 1.6 * smoothstep(0.99985, 0.99989, moon);
		color += moon_color * (0.10 * pow(max(moon, 0.0), 900.0) + 0.03 * pow(max(moon, 0.0), 60.0));
	}
	return color;
}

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
	COLOR = night > 0.0 ? night_sky(color, EYEDIR) : color * mix(top_tint, horizon_tint, warm);
}
