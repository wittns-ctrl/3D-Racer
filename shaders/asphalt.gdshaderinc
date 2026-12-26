// What real asphalt has besides its stones: sealed cracks, damp patches and puddles.
// Used by road.gdshader (home circuit) and track_road.gdshader (the other tracks).
// Needs noise.gdshaderinc first.

// Thin, wandering lines of tar, only in some places. The line follows the edge
// between high and low noise. 1 = tar.
float tar_lines(vec2 place) {
	if (simple_ground > 0.5) {
		return 0.0;
	}
	float where = smoothstep(0.52, 0.66, noise(place * 0.041 + 7.0));
	float value = noise(place * vec2(0.21, 0.17) + noise(place * 1.3) * 0.16);
	float blur = fwidth(value) + 0.0001;
	float line = 1.0 - smoothstep(0.004, 0.007 + blur, abs(value - 0.5));
	// Far away a line is thinner than a pixel, so fade it instead of flickering.
	return line * where * clamp(0.02 / blur, 0.0, 1.0);
}

// x = damp (dark, slightly shiny), y = standing water (like a mirror).
// amount: 0 = dry, 1 = water nearly everywhere.
vec2 water(vec2 place, float amount) {
	if (amount <= 0.0) {
		return vec2(0.0);
	}
	float hollow = layered_noise(place * vec2(0.16, 0.13) + 53.0);
	float level = mix(0.80, 0.34, amount);
	return vec2(smoothstep(level - 0.09, level + 0.03, hollow),
			smoothstep(level, level + 0.035, hollow));
}
