shader_type spatial;
uniform vec3 ground1 : source_color = vec3(0.39, 0.52, 0.26);
uniform vec3 ground2 : source_color = vec3(0.56, 0.64, 0.34);
uniform vec3 dirt1 : source_color = vec3(0.585, 0.485, 0.375);
uniform vec3 dirt2 : source_color = vec3(0.715, 0.62, 0.495);
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float n = vn(wp.xz * 0.55) * 0.6 + vn(wp.xz * 2.3) * 0.4;
	vec3 g = mix(ground1, ground2, clamp(COLOR.g * 0.75 + n * 0.45 - 0.1, 0.0, 1.0));
	vec3 d = mix(dirt1, dirt2, n);
	d = mix(d, dirt2 * 1.12, step(0.87, vn(wp.xz * 5.0)) * 0.6);
	float m = smoothstep(0.38, 0.62, COLOR.r + (n - 0.5) * 0.45);
	float ice = smoothstep(0.35, 0.65, COLOR.b + (n - 0.5) * 0.3);
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(vn(wp.xz * 0.5 + 40.0) - 0.5));
	vec3 ic = mix(vec3(0.20, 0.42, 0.60), vec3(0.42, 0.65, 0.78), n) + crack * 0.25;
	ALBEDO = mix(mix(g, d, m), ic, ice);
	ROUGHNESS = mix(0.95, 0.18, ice);
	SPECULAR = mix(0.15, 0.5, ice);
}
