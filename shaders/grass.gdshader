shader_type spatial;
render_mode cull_disabled;
uniform vec3 c0 : source_color;
uniform vec3 c1 : source_color;
uniform vec3 c2 : source_color;
varying float h;
varying float v;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0, 0, 0, 1)).xyz;
	h = UV.y;
	v = fract(sin(dot(o.xz, vec2(12.9, 78.2))) * 43758.5);
	float w = sin(TIME * 1.7 + o.x * 0.35 + o.z * 0.2) * 0.11 + sin(TIME * 4.1 + o.x * 1.3) * 0.035;
	float near = 1.0 - smoothstep(38.0, 60.0, distance(o, CAMERA_POSITION_WORLD));
	VERTEX *= near;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * vec3(w, 0, w * 0.5)) * h * near;
}

void fragment() {
	vec3 tip = mix(c1, c2, v);
	vec3 g = mix(c0, tip, h) * (0.72 + 0.4 * v);
	ALBEDO = mix(g, vec3(dot(g, vec3(0.34))) * vec3(1.1, 1.02, 0.7), 0.35);
	NORMAL = normalize((VIEW_MATRIX * vec4(0, 1, 0, 0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
