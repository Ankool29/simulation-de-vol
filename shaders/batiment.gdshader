// Bâtiments : toit à la couleur de la photo (couleur de sommet), murs clairs.
// Normale plate calculée à l'écran : pas besoin de normales dans les maillages.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 mur : source_color = vec3(0.85, 0.82, 0.76);

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	float vertical = abs((INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	vec3 toit = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = vertical > 0.7 ? toit : mix(toit, mur, 0.7) * 0.85;
	NORMAL = n;
	ROUGHNESS = 0.9;
}
