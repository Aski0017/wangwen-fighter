shader_type spatial;
render_mode unshaded;
varying vec2 point;
uniform float eclipse = 0.0;
uniform float boundary = 15.0;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float stripe(float d, float width) {
	return 1.0 - smoothstep(width, width + max(0.001, fwidth(d)), abs(d));
}

void fragment() {
	vec2 p = point;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 tile = (p + 0.75) / 1.5;
	float grain = fract(sin(dot(floor(tile), vec2(13.2, 78.2))) * 731.62);
	vec2 edge = abs(fract(tile) - 0.5);
	float joint = stripe(0.5 - max(edge.x, edge.y), 0.003);
	vec3 stone = mix(vec3(0.49,0.59,0.66), vec3(0.72,0.79,0.8), grain * 0.25 + 0.45);
	stone *= 1.0 - joint * 0.15;
	// 同心铜镶线、八角星与外圈刻度。
	float rim = stripe(r - 4.9, 0.075) + stripe(r - 5.18, 0.014) + stripe(r - 4.6, 0.017);
	rim += stripe(r - 2.8, 0.016) + stripe(r - 10.0, 0.038);
	float sector = abs(mod(a + PI / 8.0, PI / 4.0) - PI / 8.0);
	float star = r * cos(1.02 - sector);
	rim += stripe(star - 2.31, 0.023) + stripe(star - 2.18, 0.012);
	rim += stripe(r - 4.75, 0.08) * step(0.92, cos(a * 96.0));
	rim += stripe(r - (1.35 + 0.48 * cos(8.0 * a)), 0.022);
	stone = mix(stone, vec3(0.32,0.44,0.51), clamp(rim, 0.0, 1.0));
	float wall = boundary - max(abs(p.x), abs(p.y));
	stone = mix(stone, vec3(0.21,0.3,0.38), 1.0 - step(0.27, wall));
	stone = mix(stone, vec3(1.0,0.83,0.46), stripe(wall - 0.16, 0.026) + stripe(r - 4.9, 0.012));
	ALBEDO = mix(stone, stone * vec3(0.13,0.19,0.3), eclipse);
}
