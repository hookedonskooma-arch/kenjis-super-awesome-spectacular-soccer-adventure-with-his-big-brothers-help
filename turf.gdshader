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
	// Filter procedural mowing boundaries too; texture mipmaps cannot filter floor().
	float stripe_coord = (field_position.x + 52.5) / (105.0 / 18.0);
	float stripe_footprint = fwidth(stripe_coord);
	float stripe_width = max(stripe_footprint * 1.5707963, .001);
	float stripe = smoothstep(-stripe_width, stripe_width, -sin(stripe_coord * 3.14159265));
	stripe = mix(stripe, .5, smoothstep(.5, 1.0, stripe_footprint));
	// Keep the existing turf at boot distance; reduce unresolved grain at grazing angles.
	float fine_footprint = max(length(dFdx(fine_uv)), length(dFdy(fine_uv)));
	float resolved_grain = 1.0 - smoothstep(.015, .12, fine_footprint);
	float macro = sin(field_position.x*.57 + sin(field_position.y*.42)) * sin(field_position.y*.31);
	vec3 green = mix(grass, broad_color, mix(.42, .14, resolved_grain)) * vec3(.48,.60,.56);
	ALBEDO = green * (mix(.91,1.08,stripe) + macro*.045);
	NORMAL_MAP = texture(turf_normal,fine_uv).rgb;
	NORMAL_MAP_DEPTH = mix(.10, .36, resolved_grain);
	ROUGHNESS = mix(.88, mix(.77,.99,texture(turf_roughness,fine_uv).r), resolved_grain);
	SPECULAR = .24;
}
