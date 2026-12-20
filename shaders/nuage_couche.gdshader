// Couche nuageuse BKN (5-6 octas) : plan vu des deux côtés, trouées selon `couverture` (bruit lu dans une texture).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform float couverture = 1.0;
uniform vec2 decalage = vec2(0.0);
uniform float champ = 24000.0;
uniform sampler2D bruit_tex : repeat_enable, filter_linear;
varying vec2 monde;

void vertex() {
	monde = VERTEX.xz - decalage;
}

void fragment() {
	float n = texture(bruit_tex, monde / 7200.0).r;
	float seuil = 1.0 - couverture;
	if (n < seuil + 0.05 * (1.0 - couverture)) {
		discard;
	}
	bool dessous = !FRONT_FACING;
	ALBEDO = dessous ? vec3(0.55, 0.57, 0.6) : vec3(0.93, 0.93, 0.95);
	NORMAL = dessous ? -NORMAL : NORMAL;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
