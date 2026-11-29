shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float night;
varying vec2 port;
void vertex() {
	port = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float a = port.y*1.8 + port.x*.38 + TIME*1.15;
	float b = port.x*1.13 - port.y*.42 - TIME*.78;
	float c = port.x*3.1 + port.y*2.7 + TIME*1.8;
	vec2 slope = vec2(.07*cos(a)+.11*cos(b)+.035*cos(c),.13*cos(a)-.04*cos(b)+.03*cos(c));
	vec3 wave_normal = normalize(NORMAL + TANGENT*slope.x + BINORMAL*slope.y);
	NORMAL = wave_normal;
	float fresnel = pow(1.0-clamp(dot(normalize(VIEW),wave_normal),0.0,1.0),4.0);
	vec3 deep = mix(vec3(.055,.25,.29),vec3(.018,.05,.09),night);
	vec3 sky = mix(vec3(.36,.62,.73),vec3(.06,.10,.19),night);
	ALBEDO = mix(deep,sky,fresnel*.75);
	ROUGHNESS = .19;
	SPECULAR = .75;
	METALLIC = .12;
}
