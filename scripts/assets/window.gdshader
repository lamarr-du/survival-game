shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never;
uniform vec3 warmth : source_color;
uniform vec3 amber : source_color;
uniform float evening;
varying float height;
void vertex() {
	height = VERTEX.y;
}
void fragment(){
	float light = smoothstep(1.04, 2.23, height);
	ALBEDO = mix(amber, warmth, 0.15 + 0.82 * light) * (0.91 + 0.09 * abs(NORMAL.z));
	ALPHA = evening * 0.88;
}
