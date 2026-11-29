shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D turf_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 field_position;

void vertex() {
	field_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 fine_uv = field_position / 1.35;
	vec2 broad_uv = mat2(vec2(.8,.6), vec2(-.6,.8)) * field_position / 6.7;
	vec3 grass = texture(turf_color, fine_uv).rgb;
	vec3 broad_color = texture(turf_color, broad_uv).rgb;
	float stripe = mod(floor((field_position.x + 52.5) / (105.0 / 18.0)), 2.0);
	float macro = sin(field_position.x*.57 + sin(field_position.y*.42)) * sin(field_position.y*.31);
	vec3 green = mix(grass, broad_color, .14) * vec3(.48,.60,.56);
	ALBEDO = green * (mix(.91,1.08,stripe) + macro*.045);
	NORMAL_MAP = texture(turf_normal,fine_uv).rgb;
	NORMAL_MAP_DEPTH = .36;
	ROUGHNESS = mix(.77,.99,texture(turf_roughness,fine_uv).r);
	SPECULAR = .24;
}
