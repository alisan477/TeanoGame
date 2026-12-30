shader_type spatial;
render_mode cull_disabled;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 vertex_color;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vertex_color = COLOR;
}

void fragment() {
	float vertical = 1.0 - step(0.5, abs(world_normal.y));
	float horizontal = mix(world_pos.x, world_pos.z, step(abs(world_normal.z), abs(world_normal.x)));
	vec2 grid = vec2(fract(horizontal / 3.0), fract(world_pos.y / 3.0));
	float window = step(0.3, grid.x) * step(grid.x, 0.7) * step(0.25, grid.y) * step(grid.y, 0.75);
	window *= vertical;
	ALBEDO = mix(vertex_color.rgb, vec3(0.08, 0.12, 0.18), window * 0.85);
	ROUGHNESS = 0.85;
	METALLIC = 0.1;
}
