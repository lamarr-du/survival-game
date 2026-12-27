shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
void vertex(){
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	float gust = sin(dot(p.xz, vec2(0.8,0.41))+TIME*1.9);
	float wave = sin(p.z*2.2-p.x*1.6+TIME*3.5);
	VERTEX.xz += vec2(0.17,0.08) * (gust+wave*0.42) * max(0.0,VERTEX.y);
}
void fragment(){
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz);
	ALBEDO = COLOR.rgb;
}
