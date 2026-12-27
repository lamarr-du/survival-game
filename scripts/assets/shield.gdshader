shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform vec3 ice : source_color;
uniform vec3 rim : source_color;
uniform float fade_alpha = 1.0;
uniform vec4 impacts[4];
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	if(world.y<0.0){discard;}
	float edge = 1.0 - abs(dot(normalize(NORMAL),normalize(VIEW)));
	float band = exp(-world.y*6.2);
	float wave = 0.0;
	for (int i=0; i<4; i++){
		float life = impacts[i].w;
		if (life <= 0.0) { continue; }
		float d = distance(world,impacts[i].xyz);
		float delta = d-2.35*(1.0-life);
		wave += life * (exp(-delta*delta*85.0)+0.4*exp(-delta*delta*5.0));
	}
	float bright = pow(max(0.0,edge),6.0)+band*0.37+wave;
	ALBEDO = mix(ice,rim,min(1.0,bright));
	ALPHA = fade_alpha * min(0.76,0.026+0.43*pow(max(0.0,edge),2.45)+0.32*bright+0.14*band+0.31*wave);
}
