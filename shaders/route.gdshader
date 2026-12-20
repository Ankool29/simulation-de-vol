// Chaussée en relief : teinte d'asphalte (couleur de sommet), marquages selon UV2.x (0 aucun, 1 axe, 2 axe + rives),
// UV.x en travers (0..1), UV.y = distance le long de la route (m), UV2.y = largeur (m). Marquages estompés au loin.
shader_type spatial;
render_mode cull_disabled;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float niveau = UV2.x;
	float largeur = UV2.y;
	float d = length(monde - CAMERA_POSITION_WORLD);
	float proche = 1.0 - smoothstep(300.0, 900.0, d);
	if (niveau > 0.5 && proche > 0.0) {
		float x = UV.x * largeur;  // m depuis le bord gauche
		float axe = step(abs(x - largeur * 0.5), 0.09) * step(fract(UV.y / 12.0), 0.4);
		float rives = niveau > 1.5 ? max(step(abs(x - 0.45), 0.08), step(abs(x - (largeur - 0.45)), 0.08)) : 0.0;
		c = mix(c, vec3(0.85, 0.85, 0.82), max(axe, rives) * proche);
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
