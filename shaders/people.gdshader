shader_type spatial;
render_mode cull_back;
// The people beside the road. Each one gets four numbers from people.gd:
// INSTANCE_CUSTOM = (movement, where in the movement it starts, look, speed).
// The look picks the colours of skin, hair and clothes. Faces, collars, belts and
// prints are drawn here, so the models can stay small.
#include "noise.gdshaderinc"

uniform sampler2D poses : filter_nearest, repeat_disable;
const int FRAMES = 32;
const int BONES = 14;
const float TIMES[8] = {4.2, 0.55, 0.9, 1.1, 5.0, 5.0, 0.6, 1.05};

const vec3 SKINS[6] = {vec3(0.62, 0.38, 0.27), vec3(0.55, 0.32, 0.21), vec3(0.42, 0.23, 0.14),
	vec3(0.28, 0.14, 0.08), vec3(0.14, 0.07, 0.04), vec3(0.66, 0.43, 0.32)};
const vec3 HAIRS[6] = {vec3(0.02, 0.015, 0.012), vec3(0.05, 0.028, 0.016), vec3(0.12, 0.062, 0.03),
	vec3(0.32, 0.2, 0.09), vec3(0.3, 0.28, 0.26), vec3(0.15, 0.045, 0.02)};
const vec3 TOPS[14] = {vec3(0.52, 0.02, 0.02), vec3(0.02, 0.04, 0.14), vec3(0.68, 0.68, 0.66),
	vec3(0.02, 0.02, 0.022), vec3(0.16, 0.17, 0.18), vec3(0.03, 0.12, 0.07), vec3(0.65, 0.4, 0.03),
	vec3(0.05, 0.16, 0.38), vec3(0.3, 0.2, 0.12), vec3(0.42, 0.06, 0.03), vec3(0.3, 0.42, 0.5),
	vec3(0.12, 0.03, 0.06), vec3(0.6, 0.18, 0.02), vec3(0.45, 0.4, 0.32)};
const vec3 PANTS[6] = {vec3(0.03, 0.055, 0.12), vec3(0.02, 0.022, 0.028), vec3(0.07, 0.11, 0.19),
	vec3(0.2, 0.15, 0.09), vec3(0.08, 0.085, 0.09), vec3(0.32, 0.28, 0.21)};

varying vec3 rest;
varying flat vec4 person;
varying flat int part;
varying float light;

vec3 bent(int row, int frame, vec4 p) {
	return vec3(dot(texelFetch(poses, ivec2(frame * 3, row), 0), p),
			dot(texelFetch(poses, ivec2(frame * 3 + 1, row), 0), p),
			dot(texelFetch(poses, ivec2(frame * 3 + 2, row), 0), p));
}

void vertex() {
	person = INSTANCE_CUSTOM;
	rest = VERTEX;
	part = int(UV.x * 8.0);
	light = UV.y;
	int move = int(person.x + 0.5);
	int both = int(UV2.x * 256.0);
	int first = move * BONES + both / 16;
	int second = move * BONES + both % 16;
	float time = fract(TIME / TIMES[move] * person.w + person.y) * float(FRAMES);
	int frame = int(time);
	int next = (frame + 1) % FRAMES;
	float between = fract(time);
	vec4 p = vec4(VERTEX, 1.0);
	vec4 n = vec4(NORMAL, 0.0);
	vec3 a = mix(bent(first, frame, p), bent(first, next, p), between);
	vec3 b = mix(bent(second, frame, p), bent(second, next, p), between);
	VERTEX = mix(a, b, UV2.y);
	NORMAL = normalize(mix(bent(first, frame, n), bent(second, frame, n), UV2.y));
}

float spot(vec2 p, vec2 middle, vec2 size) {
	vec2 d = (p - middle) / size;
	return 1.0 - smoothstep(0.7, 1.15, dot(d, d));
}

void fragment() {
	float look = person.z;
	float a = hash(vec2(look, 1.7));
	float b = hash(vec2(look, 5.3));
	float c = hash(vec2(look, 9.1));
	float d = hash(vec2(look, 13.9));
	vec3 skin = SKINS[int(a * 5.99)];
	vec3 hair = HAIRS[a > 0.6 ? int(b * 1.99) : int(b * 5.99)];
	vec3 upper = TOPS[int(c * 13.99)];
	vec3 color = vec3(0.1);
	float rough = 0.85;
	vec2 face = vec2(abs(rest.x), rest.y);

	if (part == 0) {
		color = skin;
		rough = 0.55;
		if (rest.y > 1.5 && rest.z > 0.03) {
			float detail = clamp(1.0 - fwidth(rest.y) * 120.0, 0.0, 1.0);
			// Warm cheeks and lips, dark brows, and eyes with a white and a pupil.
			color = mix(color, color * vec3(1.15, 0.82, 0.78), spot(face, vec2(0.036, 1.592), vec2(0.022, 0.018)) * 0.6);
			color = mix(color, color * vec3(0.85, 0.5, 0.48), spot(face, vec2(0.0, 1.5715), vec2(0.024, 0.0075)));
			color *= 1.0 - 0.75 * spot(face, vec2(0.0, 1.5715), vec2(0.021, 0.0013)) * detail;
			color *= 1.0 - 0.42 * spot(face, vec2(0.032, 1.623), vec2(0.02, 0.013));
			color = mix(color, hair * 0.8, spot(face, vec2(0.033, 1.643), vec2(0.019, 0.0042)) * 0.85);
			color = mix(color, vec3(0.55, 0.52, 0.48), spot(face, vec2(0.032, 1.6225), vec2(0.0125, 0.0058)) * detail);
			color = mix(color, vec3(0.012), spot(face, vec2(0.032, 1.6225), vec2(0.0058, 0.0062)));
			// Some men have a beard.
			if (d > 0.62 && b < 0.7) {
				float beard = smoothstep(1.585, 1.57, rest.y) * smoothstep(1.52, 1.53, rest.y)
						* (1.0 - spot(face, vec2(0.0, 1.5715), vec2(0.026, 0.009)));
				color = mix(color, hair, beard * 0.65);
			}
		}
	} else if (part == 1) {
		color = hair * (0.7 + 0.7 * noise(rest.xy * vec2(260.0, 30.0)));
		rough = 0.5;
	} else if (part == 2) {
		color = upper;
		if (d < 0.22) {
			// Stripes.
			color = mix(color, vec3(0.6), step(0.5, fract(rest.y * 14.0)) * step(abs(rest.x), 0.2));
		} else if (d < 0.42) {
			// A checked shirt.
			vec2 check = step(0.55, fract(rest.xy * vec2(17.0, 15.0)));
			color *= 0.55 + 0.45 * (check.x + check.y);
		} else if (d < 0.68 && rest.z > 0.0) {
			// A print on the chest.
			float print = spot(rest.xy, vec2(0.0, 1.27), vec2(0.085, 0.045))
					* step(0.35, noise(rest.xy * vec2(70.0, 90.0) + look * 91.0));
			color = mix(color, dot(upper, vec3(0.4)) > 0.2 ? vec3(0.03) : vec3(0.65), print);
		} else if (d > 0.8 && rest.z > 0.0) {
			// An open jacket with a zip and a shirt under it.
			float open = smoothstep(0.012, 0.008, abs(rest.x) - max(rest.y - 1.18, 0.0) * 0.22);
			color = mix(color, vec3(0.45, 0.45, 0.43) * step(1.18, rest.y) + 0.02, open);
		}
	} else if (part == 3) {
		color = PANTS[int(b * 5.99)];
		// The seams, and a belt.
		color *= 0.88 + 0.24 * noise(rest.xy * vec2(140.0, 60.0));
		color = mix(color, vec3(0.02), step(0.985, rest.y));
	} else if (part == 4) {
		color = d < 0.5 ? vec3(0.02) : vec3(0.42, 0.42, 0.41);
		color = mix(color, vec3(0.35), step(rest.y, 0.022));
		rough = 0.6;
	} else {
		color = TOPS[int(d * 13.99)];
	}
	ALBEDO = color * light * light;
	ROUGHNESS = rough;
	SPECULAR = part == 0 ? 0.4 : 0.25;
	// Light also comes through skin a little.
	BACKLIGHT = part == 0 ? skin * vec3(0.25, 0.08, 0.05) : vec3(0.0);
}
