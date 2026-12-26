// Smooth random values from 0 to 1, used to make surfaces look less uniform.

// 1 = leave out fine detail that costs a lot of time, for slow graphics chips. Set by
// graphics_quality.gd.
global uniform float simple_ground;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Several layers of noise, each finer and turned, so no square shapes show.
float layered_noise(vec2 p) {
	const mat2 turn = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	float total = noise(p) * 0.5;
	p = turn * p + 17.0;
	total += noise(p) * 0.3;
	p = turn * p + 31.0;
	return total + noise(p) * 0.2;
}

// The same for large, soft patches that are only for looks. It is one layer on slow computers.
// Puddles always need layered_noise, because puddles.gd works out the same places.
float soft_noise(vec2 p) {
	return simple_ground > 0.5 ? mix(0.5, noise(p * 1.4), 0.7) : layered_noise(p);
}
