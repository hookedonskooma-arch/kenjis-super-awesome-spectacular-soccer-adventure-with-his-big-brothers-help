shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

const vec3 PENTAGONS[12] = vec3[12](
	vec3(0.000000, -0.525731, -0.850651),
	vec3(-0.525731, -0.850651, 0.000000),
	vec3(-0.850651, 0.000000, -0.525731),
	vec3(0.000000, -0.525731, 0.850651),
	vec3(-0.525731, 0.850651, 0.000000),
	vec3(-0.850651, 0.000000, 0.525731),
	vec3(0.000000, 0.525731, -0.850651),
	vec3(0.525731, -0.850651, 0.000000),
	vec3(0.850651, 0.000000, -0.525731),
	vec3(0.000000, 0.525731, 0.850651),
	vec3(0.525731, 0.850651, 0.000000),
	vec3(0.850651, 0.000000, 0.525731)
);
const vec3 HEXAGONS[20] = vec3[20](
	vec3(-0.577350, -0.577350, -0.577350),
	vec3(0.000000, -0.934172, -0.356822),
	vec3(-0.356822, 0.000000, -0.934172),
	vec3(0.356822, 0.000000, -0.934172),
	vec3(0.577350, -0.577350, -0.577350),
	vec3(-0.934172, -0.356822, 0.000000),
	vec3(-0.577350, -0.577350, 0.577350),
	vec3(0.000000, -0.934172, 0.356822),
	vec3(-0.934172, 0.356822, 0.000000),
	vec3(-0.577350, 0.577350, -0.577350),
	vec3(-0.356822, 0.000000, 0.934172),
	vec3(0.577350, -0.577350, 0.577350),
	vec3(0.356822, 0.000000, 0.934172),
	vec3(-0.577350, 0.577350, 0.577350),
	vec3(0.000000, 0.934172, -0.356822),
	vec3(0.000000, 0.934172, 0.356822),
	vec3(0.577350, 0.577350, -0.577350),
	vec3(0.934172, -0.356822, 0.000000),
	vec3(0.934172, 0.356822, 0.000000),
	vec3(0.577350, 0.577350, 0.577350)
);
varying vec3 ball_surface;

void vertex() {
	ball_surface = VERTEX;
}

void fragment() {
	vec3 direction = normalize(ball_surface);
	float face_score = -1.0;
	float next_score = -1.0;
	float black = 0.0;
	for (int i = 0; i < 32; i++) {
		bool pentagon = i < 12;
		float score;
		if (pentagon) {
			score = dot(direction, PENTAGONS[i]) / .815738;
		} else {
			score = dot(direction, HEXAGONS[i - 12]) / .794654;
		}
		if (score > face_score) {
			next_score = face_score;
			face_score = score;
			black = pentagon ? 1.0 : 0.0;
		} else {
			next_score = max(next_score, score);
		}
	}
	float gap = face_score - next_score;
	// Match the original near seam while filtering sub-pixel seams downfield.
	float seam_width = clamp(fwidth(gap) * .5, .0025, .04);
	float seam = 1.0 - smoothstep(.0085-seam_width,.0085+seam_width,gap);
	vec3 panel = mix(vec3(.80,.82,.78),vec3(.023,.027,.033),black);
	float pebble = sin(direction.x*410.0) * sin(direction.y*370.0) * sin(direction.z*393.0);
	float micro = 1.0-smoothstep(.35,1.15,length(fwidth(direction)*390.0));
	ALBEDO = mix(panel*(1.0+.025*pebble*micro),vec3(.045,.048,.041),seam);
	ROUGHNESS = mix(.54+.05*pebble*micro,.92,seam);
	SPECULAR = .37;
}
