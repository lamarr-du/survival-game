shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec3 fill : source_color;
uniform float torch;
void vertex(){
	// Reversed Z: reserve a shallow depth interval for the viewmodel, preserving self-occlusion.
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX,1.0);
	clip.z = mix(clip.w,clip.z,0.014);
	POSITION = clip;
}
void fragment(){
	float key = clamp(dot(normalize(NORMAL),normalize(vec3(-0.45,0.85,0.35))),0.0,1.0);
	float rim = pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
	vec3 col = COLOR.rgb * (0.69+0.49*key) + vec3(0.14,0.15,0.17)*rim;
	ALBEDO = col * fill + torch * col * vec3(0.47,0.24,0.06);
}
