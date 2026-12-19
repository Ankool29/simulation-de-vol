// Couche nuageuse continue (BKN/OVC) : plan vu des deux côtés, trouées selon `couverture` (bruit de valeur).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform float couverture = 1.0;
uniform vec2 decalage = vec2(0.0);
uniform float champ = 24000.0;
varying vec2 monde;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	monde = VERTEX.xz - decalage;
}

void fragment() {
	float n = bruit(monde / 900.0) * 0.65 + bruit(monde / 300.0) * 0.35;
	float seuil = 1.0 - couverture;  // OVC : seuil 0 -> plein
	if (n < seuil + 0.05 * (1.0 - couverture)) {
		discard;
	}
	bool dessous = !FRONT_FACING;
	ALBEDO = dessous ? vec3(0.55, 0.57, 0.6) : vec3(0.93, 0.93, 0.95);
	NORMAL = dessous ? -NORMAL : NORMAL;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
