shader_type spatial;
render_mode cull_disabled;
// The simple cars far away. The colours are stored in the model: see tools/build_far_cars.gd.
// Alpha is the roughness, and UV.x tells which parts are lamps.

// The same numbers as in car_lamps.gdshader, so CarLook switches these lamps too.
instance uniform float braking : instance_index(0) = 0.0;
instance uniform float lit : instance_index(6) = 1.0;

varying float ahead;

void vertex() {
	ahead = VERTEX.z;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = COLOR.a;
	vec3 rear = vec3(1.0, 0.0, 0.0) * smoothstep(0.1, 0.3, COLOR.r - COLOR.g) * (0.25 * lit + 1.8 * braking);
	vec3 front = vec3(1.0, 0.85, 0.66) * smoothstep(0.45, 0.85, COLOR.g) * 1.2 * lit;
	EMISSION = UV.x * (ahead < -0.6 ? rear : (ahead > 0.6 ? front : vec3(0.0)));
}
