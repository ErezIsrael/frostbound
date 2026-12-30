shader_type spatial;
// Terrain ground: snow texture on flats, rock on steep slopes. Only built-in
// attributes are used (NORMAL/POSITION) so this compiles on every renderer;
// cull_disabled guarantees the ground can never vanish from winding flips.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float uv_scale = 60.0;   // tiles across the 200 m map
uniform vec3 rock_color : source_color = vec3(0.30, 0.32, 0.36);

varying float v_snow;
varying float v_tint;

void vertex() {
	// Steep faces -> rock; flats -> snow.
	v_snow = clamp(1.0 - (1.0 - NORMAL.y) * 4.0, 0.0, 1.0);
	// Higher ground reads brighter/colder.
	v_tint = clamp(POSITION.y * 0.35 + 0.7, 0.55, 1.0);
	UV = POSITION.xz * (uv_scale / 200.0);
}

void fragment() {
	vec3 snow = texture(albedo_tex, UV).rgb * v_tint;
	vec3 rock = rock_color * v_tint;
	ALBEDO = mix(rock, snow, v_snow);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}