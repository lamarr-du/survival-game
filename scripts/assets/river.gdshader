shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
varying vec3 p;

void vertex() {
	p = VERTEX;
	VERTEX.y += 0.027 * sin(p.x * 1.9 + p.z * 3.1 - TIME * 2.8);
}

void fragment() {
	float channel = max(abs(p.x + 60.) - 5.3 - 0.82 * sin(p.z * 0.23), p.z - 51.);
	float shore = min(channel, distance(p.xz, vec2(-60.,50.)) - 21.);
	float dist = min(-shore, 0.38 + abs(p.z + 32.) * 0.38);
	float ripple = sin(p.x * 2.1 + cos(p.z * 2.)) + sin(p.z * 5. - TIME * 2.9 + sin(p.x * 3.));
	float foam = smoothstep(1.68, 1.99, ripple) * (0.53 + 0.44 * sin(p.x * 0.74 + p.z * 1.5 + TIME)) + 1. - smoothstep(0.05,0.34, -shore + 0.14*ripple);
	vec3 water = mix(vec3(0.15,0.76,0.68), vec3(0.018,0.26,0.43), smoothstep(0.,2.,dist));
	if (p.z < -62.5 && abs(p.x + 60.) < 3.5) {
		float spray = sin(p.y * 6. + TIME * 9. + sin(p.x * 17.));
		water = vec3(0.45,0.84,0.95);
		foam += 0.3 + 0.28*spray + 0.35*sin(p.x*13.);
	}
	ALBEDO = mix(water, vec3(0.89,0.99,1.), clamp(foam,0.,1.)) + ripple * 0.024;
	ROUGHNESS = 0.38;
}
