shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	float k = UV.x;
	VERTEX.z += sin(k * 7.0 - TIME * 5.0) * 0.28 * k;
	VERTEX.y += sin(k * 4.0 - TIME * 3.0) * 0.1 * k - k * k * 0.25;
}

void fragment() {
	float edge = step(0.06, UV.y) * step(UV.y, 0.94) * step(UV.x, 0.95);
	float cross_ = step(abs(UV.x - 0.42), 0.035) + step(abs(UV.y - 0.5), 0.055);
	vec3 c = mix(vec3(0.95, 0.78, 0.35), tint.rgb, edge);
	ALBEDO = mix(c, vec3(0.97, 0.94, 0.85), clamp(cross_, 0.0, 1.0) * edge);
	ROUGHNESS = 0.9;
}
