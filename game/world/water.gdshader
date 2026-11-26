shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float night;
varying vec2 port;
void vertex() { port = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float a = sin(port.y*2.1 + TIME*1.2 + sin(port.x*.31)) + sin(port.x*.67 - TIME*.77 + port.y*.18);
	float ribbon = smoothstep(1.59,1.93,a);
	ALBEDO = mix(vec3(.16,.47,.53),vec3(.59,.76,.72),ribbon*.72) * (1.0 - .67*night);
}
