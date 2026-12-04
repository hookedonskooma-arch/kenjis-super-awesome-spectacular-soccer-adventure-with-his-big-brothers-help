shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D original_kit : source_color, filter_linear_mipmap;
uniform sampler2D cloth_height : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool coach_gloves = false;
uniform vec4 kit_primary : source_color = vec4(0.26, 0.012, 0.034, 1.0);
uniform vec4 kit_secondary : source_color = vec4(0.69, 0.37, 0.063, 1.0);
uniform bool kit_customized = false;
varying vec3 rest_position;

void vertex() {
	rest_position = COLOR.rgb;
}

void fragment() {
	vec3 base = texture(original_kit, UV).rgb;
	float x = (rest_position.x - 0.5) * 2.0;
	float y = rest_position.y;
	float z = (rest_position.z - 0.5) * 2.0;
	float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float neutral = 1.0 - smoothstep(0.14, 0.27, base.r - base.b);
	vec3 gold = kit_secondary.rgb;
	vec3 burgundy = kit_primary.rgb;
	vec3 ink = vec3(0.022, 0.014, 0.032);
	vec3 result = base * 0.78;
	float shirt = step(0.495, y) * step(y, 0.790) * step(abs(x), 0.166);
	float panel = shirt * neutral * smoothstep(0.13, 0.46, luma);
	float seam = smoothstep(0.006, 0.009, abs(abs(x) - 0.095));
	result = mix(result, burgundy * (0.52 + 0.52 * luma) * mix(0.66, 1.0, seam), panel);

	// Turn the existing GRAU and 10 lettering gold on the front and back.
	float letters = shirt * step(0.028, abs(z)) * step(abs(x), 0.067) *
		step(0.606, y) * step(y, 0.733) * (1.0 - smoothstep(0.064, 0.155, luma));
	result = mix(result, gold, letters);

	// A small gold sword insignia on the wearer's left chest.
	float h = y - 0.717;
	float w = x - 0.081;
	float crest = step(0.023, z) * step(h, 0.015) * step(-0.013, h) * step(abs(w), 0.016);
	float sword = step(abs(w), 0.0026) * step(abs(h), 0.010)
		+ step(abs(w), 0.007) * step(abs(h + 0.004), 0.0016);
	result = mix(result, mix(ink, gold, clamp(sword, 0.0, 1.0)), crest);
	float cuffs = step(0.654, y) * step(y, 0.732) * step(0.145, abs(x)) *
		smoothstep(0.09, 0.28, base.r - base.b) * (1.0 - smoothstep(0.25, 0.52, base.g));
	result = mix(result, gold, cuffs * 0.78);
	float socks = step(0.058, y) * step(y, 0.245) * neutral * smoothstep(0.10, 0.41, luma);
	result = mix(result, mix(ink, gold, step(0.225, y)), socks);
	float glove = 0.0;
	if (coach_gloves) {
		float wrist = 0.237 + max(0.0, y - 0.51) * 0.50;
		glove = smoothstep(wrist - 0.002, wrist + 0.002, abs(x)) *
			step(0.40, y) * step(y, 0.595);
		vec3 fabric = mix(vec3(0.013, 0.014, 0.019), vec3(0.037, 0.039, 0.046), luma);
		result = mix(base * 0.78, fabric, glove);
		if (kit_customized) {
			result = mix(result, burgundy * (0.52 + 0.52 * luma), panel);
			result = mix(result, gold, letters);
		}
	}
	float shorts = step(.318,y)*step(y,.514)*step(abs(x),.163);
	float textile = clamp(shirt+shorts+socks+glove,0.0,1.0);
	vec2 weave_uv = vec2(x+z*.66,y)*vec2(490.0,530.0);
	vec2 filter_width = fwidth(weave_uv);
	float thread_visibility = 1.0-smoothstep(.25,.85,max(filter_width.x,filter_width.y));
	float weave = sin(weave_uv.x*6.283185) * sin(weave_uv.y*6.283185) * thread_visibility;
	float yarn = sin(weave_uv.y*3.141593 + sin(weave_uv.x*.31)*.25)*thread_visibility;
	float seam_distance = abs(abs(x)-.145);
	float stitch = (1.0-smoothstep(.0012,.0034,seam_distance)) * step(.62,fract(y*225.0)) * shirt;
	float knit = clamp(textile*weave*.045 + textile*yarn*.025 + stitch*.11,-.12,.17);
	float cloth_bump = (texture(cloth_height,vec2(x+z*.64,y)*12.0).r-.5)*textile;
	ALBEDO = result * (1.0+knit+cloth_bump*.16);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 across = cross(dy,NORMAL);
	vec3 down = cross(NORMAL,dx);
	float jacobian = dot(dx,across);
	vec3 bump_gradient = dFdx(cloth_bump)*across + dFdy(cloth_bump)*down;
	NORMAL = normalize(NORMAL-sign(jacobian)*bump_gradient*(.00027/max(abs(jacobian),.00000001)));
	float skin = smoothstep(.075,.24,base.r-base.b)*(1.0-textile)*step(.243,y);
	float boot = 1.0 - smoothstep(.066,.102,y);
	ROUGHNESS = clamp(.76+textile*.10-skin*.11-boot*.20+weave*textile*.05+cloth_bump*.17,.50,.98);
	SPECULAR = .29+skin*.06+boot*.12;
}
