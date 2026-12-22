shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float eclipse = 0.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 场外的檐角和旗杆只作为远景，贴墙时不能挡住人。
	if (length(world.xz) < 42.0 && dot(world.xz, INV_VIEW_MATRIX[2].xz) > 0.0) {
		discard;
	}
	float mist = 1.0 - smoothstep(-4.0, 6.0, world.y);
	vec3 color = mix(COLOR.rgb, vec3(0.9,0.93,0.94), mist * 0.76);
	ALBEDO = mix(color, color * vec3(0.085,0.14,0.25), eclipse);
}
