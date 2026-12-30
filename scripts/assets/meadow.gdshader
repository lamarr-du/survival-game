shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec3 shade : source_color;
uniform vec3 grass : source_color;
uniform vec3 sun : source_color;
uniform vec3 clay : source_color;
uniform vec3 sand : source_color;
varying vec2 p;
varying vec3 terrain;
void vertex(){
	p = VERTEX.xz;
	terrain = vec3(COLOR.r * 6.0, VERTEX.y, 1.0 - NORMAL.y);
}
void fragment(){
	float a = texture(field,p/34.0).r;
	float b = texture(field,p/11.0).r;
	float c = texture(field,p/2.8).r;
	float patchy = a*0.74 + b*0.26;
	vec3 meadow = mix(shade,grass,smoothstep(0.29,0.52,patchy));
	meadow = mix(meadow,sun,smoothstep(0.54,0.72,patchy+0.065*(c-0.5)));
	// 山肩的黄绿草甸、背坡的深绿草地和陡坡风化层。
	float shoulder = smoothstep(9.0, 25.0, terrain.y + 5.0 * a);
	meadow = mix(meadow, sun, shoulder * (0.24 + 0.3 * b));
	meadow = mix(meadow, shade, 0.5 * (1.0 - smoothstep(-4.0, 4.0, terrain.y)));
	vec3 rock = mix(vec3(0.26,0.205,0.165), vec3(0.54,0.46,0.36), b);
	float erosion = smoothstep(0.115, 0.19, terrain.z + 0.115 * (patchy - 0.5) + 0.04 * (c - 0.5));
	meadow = mix(meadow, rock, erosion);
	float belt = smoothstep(185.0,213.0,max(abs(p.x),abs(p.y)) + 9.0*(a-0.5));
	float north = 1.0-smoothstep(-201.0,-163.0,p.y-14.0*sin(p.x/32.0));
	float south = smoothstep(77.0,113.0,p.y-35.0*sin(p.x/60.0));
	float east = smoothstep(10.0,46.0,p.x-18.0*sin(p.y/36.0));
	vec3 prairie = mix(vec3(0.46,0.46,0.11),vec3(0.94,0.77,0.31),patchy);
	vec3 forest = mix(meadow,shade,0.65);
	vec3 mud = mix(vec3(0.11,0.31,0.32),vec3(0.31,0.39,0.15),smoothstep(3.25,3.65,terrain.y + (b-0.5)*0.56));
	vec3 dunes = mix(vec3(0.70,0.32,0.13),vec3(1.0,0.82,0.47),patchy+0.09*sin(4.0*p.x+6.0*b));
	vec3 snow = mix(vec3(0.66,0.80,0.96),vec3(0.99),patchy);
	snow = mix(snow,rock*0.78,smoothstep(0.13,0.22,terrain.z+0.08*(b-0.5)));
	vec3 wild = mix(mix(forest,prairie,east),mix(mud,dunes,east),south);
	meadow = mix(meadow,mix(wild,snow,north),belt);
	float road = terrain.x + (b-0.5)*0.89 + (c-0.5)*0.5;
	vec3 dirt = mix(clay,sand,smoothstep(0.35,0.6,a*0.45+b*0.35+c*0.20));
	float mask = max(1.0-smoothstep(0.94,1.46,road),1.0-smoothstep(1.85,2.85,length(p)+(b-0.5)*1.3));
	ALBEDO = mix(meadow,dirt,mask) * (0.96+0.08*c);
}
