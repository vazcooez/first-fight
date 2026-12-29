shader_type sky;
uniform vec3 c0 = vec3(0.93, 0.83, 0.68);
uniform vec3 c1 = vec3(0.48, 0.70, 0.90);
uniform vec3 c2 = vec3(0.14, 0.36, 0.72);
uniform float stars = 0.0;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(c0, c1, smoothstep(0.0, 0.22, y));
	c = mix(c, c2, smoothstep(0.18, 0.85, y));
	if (stars > 0.0) {
		vec3 g = EYEDIR * 70.0;
		float s = step(0.988, hash(floor(g))) * smoothstep(0.45, 0.1, length(fract(g) - 0.5));
		c += s * stars * smoothstep(0.02, 0.3, y);
	}
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		vec3 glow = mix(vec3(1.0, 0.82, 0.5), vec3(0.35, 0.45, 0.7), stars);
		c += glow * (pow(d, 12.0) * 0.25 * (1.0 - stars * 0.6) + pow(d, 180.0) * 0.6);
		c = mix(c, mix(vec3(6.0, 5.2, 3.8), vec3(1.5, 1.6, 1.8), stars), smoothstep(0.9988, 0.9993, d + stars * 0.0006));
	}
	COLOR = EYEDIR.y < 0.0 ? mix(c0, c1, 0.4) : c;
}
