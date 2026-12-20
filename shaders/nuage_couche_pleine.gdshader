// Couche nuageuse pleine (OVC) : plan opaque vu des deux côtés, sans « discard » (moins cher sur mobile).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform float couverture = 1.0;
uniform vec2 decalage = vec2(0.0);
uniform float champ = 24000.0;
uniform sampler2D bruit_tex : repeat_enable, filter_linear;

void fragment() {
	bool dessous = !FRONT_FACING;
	ALBEDO = dessous ? vec3(0.55, 0.57, 0.6) : vec3(0.93, 0.93, 0.95);
	NORMAL = dessous ? -NORMAL : NORMAL;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
