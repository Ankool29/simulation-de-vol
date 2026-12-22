// Mer plate sous l'aperçu (Carte._mer), là où aucun bloc n'existe : même teinte et même reflet du soleil que la mer de sol.gdshader.
shader_type spatial;

uniform vec3 couleur : source_color = vec3(0.172, 0.251, 0.337);
global uniform float couverture;

void fragment() {
	ALBEDO = couleur * (1.0 - 0.3 * couverture);
	ROUGHNESS = 0.32 + 0.3 * couverture;  // reflet allongé et doux
	SPECULAR = 0.5;
}
