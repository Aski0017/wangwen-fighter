shader_type spatial;
render_mode unshaded;

uniform vec4 tint : source_color;
uniform float flash = 0.0;

void fragment() {
	vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
	float sun = dot(n, normalize(vec3(0.45, 0.85, -0.3)));
	float band = 0.46 + 0.34 * step(-0.1, sun) + 0.27 * step(0.55, sun);
	vec3 ink = tint.rgb * band;
	ink += vec3(0.08, 0.12, 0.19) * step(dot(NORMAL, VIEW), 0.25);
	ALBEDO = mix(ink, vec3(1.0, 0.96, 0.77), flash);
}
