shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color;
instance uniform float hp = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	bool edge = UV.x < 0.02 || UV.x > 0.98 || UV.y < 0.18 || UV.y > 0.82;
	ALBEDO = edge ? vec3(0.02) : (UV.x < hp ? tint.rgb : vec3(0.12));
}
