shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
void fragment() {
	vec3 pigment = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		pigment = mix(12.92 * pigment, 1.055 * pow(pigment, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), pigment));
	}
	ALBEDO = pigment;
	ROUGHNESS = 0.76;
}
