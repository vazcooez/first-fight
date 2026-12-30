shader_type spatial;
uniform vec3 ground1 : source_color = vec3(0.39, 0.52, 0.26);
uniform vec3 ground2 : source_color = vec3(0.56, 0.64, 0.34);
uniform vec3 dirt1 : source_color = vec3(0.585, 0.485, 0.375);
uniform vec3 dirt2 : source_color = vec3(0.715, 0.62, 0.495);
uniform sampler2D ground_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ground_nor : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_nor : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float photo = 0.75;   // how much of the photographed colour shows
uniform bool plain = false;     // no painted roads or ice, for the menu
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec3 paint = plain ? vec3(0.0, 0.5, 0.0) : COLOR.rgb;
	float n = vn(wp.xz * 0.55) * 0.6 + vn(wp.xz * 2.3) * 0.4;
	vec3 g = mix(ground1, ground2, clamp(paint.g * 0.75 + n * 0.45 - 0.1, 0.0, 1.0));
	vec3 d = mix(dirt1, dirt2, n);
	d = mix(d, dirt2 * 1.12, step(0.87, vn(wp.xz * 5.0)) * 0.6);
	// two scales of the same photograph hide the tiling
	vec3 gt = mix(texture(ground_tex, wp.xz * 0.36).rgb, texture(ground_tex, wp.zx * 0.083).rgb, 0.4);
	vec3 dt = mix(texture(dirt_tex, wp.xz * 0.34).rgb, texture(dirt_tex, wp.zx * 0.09).rgb, 0.35);
	float gl = dot(gt, vec3(0.3, 0.6, 0.1)) / max(dot(textureLod(ground_tex, vec2(0.5), 12.0).rgb, vec3(0.3, 0.6, 0.1)), 0.02);
	float dl = dot(dt, vec3(0.3, 0.6, 0.1)) / max(dot(textureLod(dirt_tex, vec2(0.5), 12.0).rgb, vec3(0.3, 0.6, 0.1)), 0.02);
	g = mix(g * gl, gt * dot(g, vec3(0.34)) / max(dot(textureLod(ground_tex, vec2(0.5), 12.0).rgb, vec3(0.34)), 0.02), photo * 0.6);
	d = mix(d * dl, dt * dot(d, vec3(0.34)) / max(dot(textureLod(dirt_tex, vec2(0.5), 12.0).rgb, vec3(0.34)), 0.02), photo * 0.6);
	float m = smoothstep(0.38, 0.62, paint.r + (n - 0.5) * 0.45 + (dl - gl) * 0.12);
	vec2 nn = mix(texture(ground_nor, wp.xz * 0.36).xy, texture(dirt_nor, wp.xz * 0.34).xy, m) * 2.0 - 1.0;
	float ice = smoothstep(0.35, 0.65, paint.b + (n - 0.5) * 0.3);
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(vn(wp.xz * 0.5 + 40.0) - 0.5));
	vec3 ic = mix(vec3(0.20, 0.42, 0.60), vec3(0.42, 0.65, 0.78), n) + crack * 0.25;
	ALBEDO = mix(mix(g, d, m) * 0.88, ic, ice);
	vec3 bump = normalize((VIEW_MATRIX * vec4(nn.x, 0.0, -nn.y, 0.0)).xyz * length(nn) + vec3(0.0001));
	NORMAL = normalize(NORMAL + bump * length(nn) * 0.8 * (1.0 - ice));
	ROUGHNESS = mix(0.95, 0.18, ice);
	SPECULAR = mix(0.15, 0.5, ice);
}
