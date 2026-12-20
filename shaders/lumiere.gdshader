// Point lumineux de taille fixe à l'écran (lampadaires, balisage, feux de l'avion), visible selon `nuit`.
// Couleur = couleur d'instance MultiMesh (ou `teinte`). `jour` : visibilité minimale le jour (0 = éteint).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

global uniform float nuit;
uniform vec4 teinte : source_color = vec4(1.0);
uniform float taille_px = 3.0;
uniform float jour = 0.0;
uniform float clignote = 0.0;  // période en s (0 = fixe)
uniform float decalage = 0.0;  // phase du clignotement (rampe d'approche séquentielle)

void vertex() {
	// carré tourné vers la caméra, taille constante en pixels
	vec4 centre = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec2 decal = VERTEX.xy * 2.0 * taille_px / VIEWPORT_SIZE * centre.w;
	POSITION = centre + vec4(decal, 0.0, 0.0);
}

void fragment() {
	float allume = max(nuit, jour);
	if (clignote > 0.0) {
		allume *= step(0.85, fract(TIME / clignote + decalage));
	}
	ALBEDO = COLOR.rgb * teinte.rgb * allume * 1.6;  // au-delà de 1 : halo (glow)
}
