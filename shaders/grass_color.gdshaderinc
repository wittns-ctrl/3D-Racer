#include "noise.gdshaderinc"

// Grass colour at a place in the world. The ground and the blades share this,
// so they blend together.
vec3 grass_color(vec2 place) {
	float large = layered_noise(place * 0.035);
	float medium = layered_noise(place * 0.13 + 40.0);
	vec3 color = mix(vec3(0.050, 0.085, 0.018), vec3(0.095, 0.125, 0.030), large);
	return mix(color, vec3(0.150, 0.135, 0.050), smoothstep(0.42, 0.80, medium) * 0.55);
}
