shader_type spatial;
// The scenery's flat colours, weathered with photographed stone from three sides.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float size = 0.42;
uniform float fade = 0.5;      // how far the bright colours are toned down
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 three(sampler2D t, vec3 w) {
	vec3 p = wp * size;
	return texture(t, p.zy * vec2(1.0, -1.0)).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy * vec2(1.0, -1.0)).rgb * w.z;
}

void fragment() {
	vec3 c = texture(atlas, UV).rgb;
	float hi = max(c.r, max(c.g, c.b));
	float sat = (hi - min(c.r, min(c.g, c.b))) / max(hi, 0.001);
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= w.x + w.y + w.z;
	float grey = 1.0 - smoothstep(0.18, 0.42, sat);      // grey surfaces are masonry, the rest is painted, wooden or leafy
	vec3 lum = vec3(0.3, 0.6, 0.1);
	float s = dot(three(stone, w), lum) / dot(textureLod(stone, vec2(0.5), 12.0).rgb, lum);
	float r = dot(three(rock, w), lum) / dot(textureLod(rock, vec2(0.5), 12.0).rgb, lum);
	float detail = mix(mix(1.0, r, 0.75), s, grey);
	float leaf = smoothstep(0.02, 0.12, c.g - max(c.r, c.b * 0.9));
	c = mix(c, dot(c, lum) * vec3(0.62, 0.70, 0.30), leaf * 0.8);
	c = mix(c, vec3(dot(c, lum)), fade * (1.0 - leaf * 0.7)) * mix(mix(0.70, 0.72, grey), 0.55, leaf);
	c *= mix(vec3(1.0), vec3(1.04, 1.0, 0.92), grey);
	ALBEDO = c * clamp(detail, 0.25, 1.9);
	vec3 n = (mix(three(rock_n, w), three(stone_n, w), grey) * 2.0 - 1.0);
	vec3 t = abs(wn.y) > 0.7 ? vec3(n.x, 0.0, -n.y) : (abs(wn.x) > abs(wn.z) ? vec3(0.0, n.y, n.x) : vec3(n.x, n.y, 0.0));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(t, 0.0)).xyz * mix(0.45, 0.8, grey));
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
