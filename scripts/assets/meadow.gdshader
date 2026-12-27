shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec3 shade : source_color;
uniform vec3 grass : source_color;
uniform vec3 sun : source_color;
uniform vec3 clay : source_color;
uniform vec3 sand : source_color;
varying vec2 p;
void vertex(){
	p = VERTEX.xz;
}
void fragment(){
	float a = texture(field,p/34.0).r;
	float b = texture(field,p/11.0).r;
	float c = texture(field,p/2.8).r;
	float patchy = a*0.74 + b*0.26;
	vec3 meadow = mix(shade,grass,smoothstep(0.29,0.52,patchy));
	meadow = mix(meadow,sun,smoothstep(0.54,0.72,patchy+0.065*(c-0.5)));
	float road = abs(p.x - sin(p.y*0.37)*smoothstep(3.0,11.0,-p.y)*2.6);
	road = max(road,p.y+2.0);
	road = min(road,abs(p.y+14.0+sin(0.38*p.x)*1.7)+0.43);
	road += (b-0.5)*1.35+(c-0.5)*0.63;
	vec3 dirt = mix(clay,sand,smoothstep(0.35,0.6,a*0.45+b*0.35+c*0.20));
	float mask = max(1.0-smoothstep(0.78,0.99,road),1.0-smoothstep(1.85,2.85,length(p)+(b-0.5)*1.3));
	ALBEDO = mix(meadow,dirt,mask) * (0.96+0.08*c);
}
