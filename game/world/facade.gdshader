shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D facade : source_color, repeat_enable, filter_linear_mipmap;
uniform float night : hint_range(0.0, 1.0);
void fragment() {
	vec3 tile = texture(facade, UV).rgb;
	float pane = smoothstep(.009, .072, tile.b - tile.r);
	float lit = step(.48, fract(sin(dot(floor(UV * vec2(2.0,1.0)), vec2(12.9898,78.233))) * 43758.5453));
	ALBEDO = tile * COLOR.rgb;
	EMISSION = vec3(.81,.52,.26) * pane * lit * night * .8;
	ROUGHNESS = .84;
}
