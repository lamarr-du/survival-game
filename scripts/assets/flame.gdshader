shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool in_hand;
uniform vec3 core : source_color;
uniform vec3 ember : source_color;
varying float heat;
void vertex() {
	float h = max(0.0,VERTEX.y);
	VERTEX.xz += h * vec2(sin(12.0*TIME+6.0*h),cos(9.0*TIME+4.0*h))*0.094;
	VERTEX.y *= 1.0 + 0.086*sin(TIME*10.0+VERTEX.x*12.0);
	heat = h;
	if (COLOR.a < 0.99) {
		float seed = COLOR.a;
		float age = fract(TIME * (0.83 + 0.59 * seed) + seed * 7.0);
		float angle = 39.0 * seed + 1.6 * age;
		VERTEX *= sin(3.14159 * age);
		VERTEX.xz += vec2(cos(angle), sin(angle)) * (0.08 + 0.15 * age);
		VERTEX.y += 0.2 + (0.45 + seed * 0.48) * age;
		heat = 0.11 + age * 0.34;
	}
	vec4 clip = PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.0);
	if (in_hand) { clip.z = mix(clip.w,clip.z,0.014); }
	POSITION = clip;
}
void fragment(){
	ALBEDO = mix(core,ember,smoothstep(0.08,0.47,heat));
}
