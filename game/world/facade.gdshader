shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D facade : source_color, repeat_enable, filter_linear_mipmap;
uniform float night : hint_range(0.0, 1.0);
void fragment() {
	vec3 tile = texture(facade, UV).rgb;
	float pane = smoothstep(.009, .072, tile.b - tile.r);
	float lit = step(.48, fract(sin(dot(floor(UV * vec2(2.0,1.0)), vec2(12.9898,78.233))) * 43758.5453));
	vec2 grain_uv = UV * vec2(128.0, 128.0);
	float grain = fract(sin(dot(floor(grain_uv),vec2(127.1,311.7)))*43758.5453);
	float grain_weight = 1.0 - smoothstep(.3,1.2,length(fwidth(grain_uv)));
	vec3 masonry = tile * COLOR.rgb * (1.0 + (grain-.5)*.10*grain_weight);
	vec3 glass = mix(tile * COLOR.rgb,vec3(.13,.23,.29),.35);
	ALBEDO = mix(masonry,glass,pane);
	ROUGHNESS = mix(.87,.19,pane);
	METALLIC = pane * .16;
	SPECULAR = mix(.30,.65,pane);
	EMISSION = vec3(.81,.52,.26) * pane * lit * night * .8;
}
