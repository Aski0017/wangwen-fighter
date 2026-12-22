shader_type spatial;
render_mode unshaded, cull_front;

void vertex() {
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// 对箱体硬边与柱体端盖使用同一个角点方向，避免相邻面的墨线开裂。
	vec3 outward = normalize(sign(VERTEX) * step(vec3(0.00001), abs(VERTEX)));
	vec2 n = (MODELVIEW_NORMAL_MATRIX * outward).xy;
	// 近景保持墨线宽度，远景限制膨胀，避免小部件糊成黑块。
	float width = min(0.0062 * VIEWPORT_SIZE.y, 0.036 * VIEWPORT_SIZE.y / p.w);
	p.xy += n * width * 2.0 * p.w / VIEWPORT_SIZE;
	p.z -= 0.00004 * p.w;
	POSITION = p;
}

void fragment() {
	ALBEDO = vec3(0.025, 0.032, 0.085);
}
