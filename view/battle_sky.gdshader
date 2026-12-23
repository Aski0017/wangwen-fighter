shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;
uniform float eclipse = 0.0;

void fragment() {
	vec3 d = mat3(INV_VIEW_MATRIX) * -VIEW;
	float h = max(0.0, d.y);
	vec3 sky = mix(vec3(1.0, 0.91, 0.74), vec3(0.34, 0.68, 0.84), smoothstep(0.025, 0.24, h));
	float a = atan(d.z, d.x);
	float wisp = h * 58.0 + sin(4.0*a + h*10.0) + 0.36*sin(17.0*a);
	float clouds = smoothstep(0.77, 0.82, sin(wisp) * cos(3.0*a + h*4.0));
	sky = mix(sky, vec3(1.0,0.98,0.9), clouds * 0.56);
	float sun = distance(d, normalize(vec3(-1.0,0.116,-0.1)));
	sky = mix(sky, vec3(1.0,0.99,0.81), 1.0 - smoothstep(0.056,0.058,sun));
	sky = mix(sky, vec3(0.9,0.93,0.94), smoothstep(0.0, 0.14, -d.y));
	ALBEDO = mix(sky, vec3(0.055,0.09,0.19), eclipse);
}
