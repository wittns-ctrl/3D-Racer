// Dents, creases, scratches and broken glass after a crash. car_damage.gd keeps a list of
// the dents of every car in a small picture, with one row for each car. The shaders of the
// bodywork include this file.

uniform sampler2D dents : filter_nearest, repeat_disable;
// Turns a place in this part into a place in the car. Set for each part of a car that can bend.
// The numbers after instance_index keep these apart from the ones in car_lamps.gdshader.
instance uniform vec4 dent_x : instance_index(2) = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 dent_y : instance_index(3) = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 dent_z : instance_index(4) = vec4(0.0, 0.0, 1.0, 0.0);
// The car's row in the picture. Below 0 = a part that never bends.
instance uniform float dent_row : instance_index(5) = -1.0;

// Nothing moves further than this, in metres.
const float MOST_PUSH = 0.42;

// Where this spot was before the crash, in the car.
varying vec3 dent_place;

float dent_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Smooth random value from 0 to 1 (w), and how it changes in each direction (xyz).
vec4 dent_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	vec3 slope = 6.0 * f * (1.0 - f);
	float a = dent_hash(cell);
	float b = dent_hash(cell + vec3(1.0, 0.0, 0.0));
	float c = dent_hash(cell + vec3(0.0, 1.0, 0.0));
	float d = dent_hash(cell + vec3(1.0, 1.0, 0.0));
	float e = dent_hash(cell + vec3(0.0, 0.0, 1.0));
	float g = dent_hash(cell + vec3(1.0, 0.0, 1.0));
	float h = dent_hash(cell + vec3(0.0, 1.0, 1.0));
	float i = dent_hash(cell + vec3(1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = e - a;
	float k4 = a - b - c + d;
	float k5 = a - c - e + h;
	float k6 = a - b - e + g;
	float k7 = -a + b + c - d + e - g - h + i;
	return vec4(slope * vec3(
			k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
			k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
			k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y),
			a + k1 * u.x + k2 * u.y + k3 * u.z + k4 * u.x * u.y + k5 * u.y * u.z
			+ k6 * u.z * u.x + k7 * u.x * u.y * u.z);
}

int count_dents() {
	return dent_row < 0.0 ? 0 : int(texelFetch(dents, ivec2(0, int(dent_row)), 0).x);
}

// Call this in vertex() first, and keep the answer in dent_place.
vec3 find_dent_place(vec3 vertex) {
	vec4 spot = vec4(vertex, 1.0);
	return vec3(dot(dent_x, spot), dot(dent_y, spot), dot(dent_z, spot));
}

// Call this in vertex(). Moves the spot to where the crash pushed it.
vec3 bend_vertex(vec3 vertex, vec3 place) {
	int count = count_dents();
	if (count == 0) {
		return vertex;
	}
	vec3 push = vec3(0.0);
	for (int i = 0; i < count; i++) {
		vec4 middle = texelFetch(dents, ivec2(1 + i * 2, int(dent_row)), 0);
		vec3 away = (place - middle.xyz) / middle.w;
		float share = 1.0 - dot(away, away);
		if (share > 0.0) {
			push += texelFetch(dents, ivec2(2 + i * 2, int(dent_row)), 0).xyz * share * share;
		}
	}
	float far = length(push);
	if (far < 0.0005) {
		return vertex;
	}
	// Metal folds. It doesn't become a smooth bowl.
	push *= 0.65 + 0.7 * dent_noise(place * 6.0).w;
	push *= min(1.0, MOST_PUSH / far);
	vec3 back = dent_x.xyz * push.x + dent_y.xyz * push.y + dent_z.xyz * push.z;
	return vertex + back / dot(dent_x.xyz, dent_x.xyz);
}

// Call this in fragment(). Turns the normal with the bent metal. Returns how much this spot
// is crushed (x) and scratched (y), from 0 to 1, and how deep it lies in a crease (z).
vec3 bend_normal(inout vec3 normal, mat4 view, mat4 model) {
	int count = count_dents();
	if (count == 0) {
		return vec3(0.0);
	}
	mat3 to_part = transpose(mat3(dent_x.xyz, dent_y.xyz, dent_z.xyz));
	mat3 to_view = mat3(view) * mat3(model) * transpose(to_part) / dot(dent_x.xyz, dent_x.xyz);
	vec3 old = normal * to_view;
	vec3 tilt = vec3(0.0);
	float crushed = 0.0;
	float scratched = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 middle = texelFetch(dents, ivec2(1 + i * 2, int(dent_row)), 0);
		vec3 away = (dent_place - middle.xyz) / middle.w;
		float share = 1.0 - dot(away, away);
		if (share > 0.0) {
			vec4 push = texelFetch(dents, ivec2(2 + i * 2, int(dent_row)), 0);
			tilt += away * (4.0 * share / middle.w) * dot(push.xyz, old);
			crushed += length(push.xyz) * share * share;
			// Only the side that was hit gets scratches, not the inside of the door.
			scratched += push.w * share * smoothstep(0.1, -0.3, dot(normalize(push.xyz), old));
		}
	}
	crushed = min(crushed / 0.12, 1.0);
	float crease = 0.0;
	if (crushed > 0.01) {
		vec4 wide = dent_noise(dent_place * 7.0);
		vec4 fine = dent_noise(dent_place * 19.0 + 7.0);
		vec3 slope = sign(wide.w - 0.5) * wide.xyz * 0.42 + sign(fine.w - 0.5) * fine.xyz * 0.16;
		tilt += (slope - old * dot(slope, old)) * crushed;
		crease = crushed * smoothstep(0.14, 0.0, abs(wide.w - 0.5));
	}
	vec3 bent = to_view * (old + tilt);
	// Some models have triangles without a direction. Those would make the whole screen black.
	if (dot(bent, bent) > 0.0001) {
		normal = normalize(bent);
	}
	return vec3(crushed, min(scratched, 1.0), crease);
}

// How much of the paint is scraped off here, from 0 to 1. The scratches run along the car.
float find_bare_metal(vec3 damage, vec3 normal, mat4 view, mat4 model) {
	if (damage.x + damage.y < 0.01) {
		return 0.0;
	}
	vec3 across = normalize(mat3(view) * mat3(model) * dent_x.xyz);
	bool is_side = abs(dot(across, normal)) > 0.55;
	vec2 spot = is_side ? dent_place.zy : dent_place.xy;
	float lines = dent_noise(vec3(spot.x * 2.5, spot.y * 75.0, 3.0)).w * 0.6
			+ dent_noise(vec3(spot.x * 6.0, spot.y * 190.0, 9.0)).w * 0.4;
	float patches = dent_noise(dent_place * 11.0 + 3.0).w;
	float worn = damage.y * (0.35 + 0.65 * patches);
	float chips = damage.x * damage.z * smoothstep(0.45, 0.75, patches);
	return max(smoothstep(0.78 - 0.5 * worn, 0.86 - 0.5 * worn, lines) * smoothstep(0.0, 0.15, damage.y),
			chips * 0.8);
}

// How strongly you see a crack in the glass here, from 0 to 1.
float find_crack(float crushed) {
	if (crushed < 0.08) {
		return 0.0;
	}
	vec3 p = dent_place * 24.0;
	vec3 cell = floor(p);
	float nearest = 9.0;
	float second = 9.0;
	for (int i = 0; i < 27; i++) {
		vec3 there = cell + vec3(float(i % 3), float((i / 3) % 3), float(i / 9)) - 1.0;
		vec3 middle = there + vec3(dent_hash(there), dent_hash(there + 17.0), dent_hash(there + 43.0));
		float far = distance(p, middle);
		if (far < nearest) {
			second = nearest;
			nearest = far;
		} else {
			second = min(second, far);
		}
	}
	return smoothstep(0.05, 0.015, second - nearest) * smoothstep(0.08, 0.3, crushed);
}
