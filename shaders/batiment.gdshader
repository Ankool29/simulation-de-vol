// Bâtiments : toit à la couleur de la photo (couleur de sommet), murs de teinte variable avec fenêtres.
// COLOR.a = teinte de mur (0-127) + 128 si industriel. UV des murs = (m le long du mur, m au-dessus du sol).
// Normale plate calculée à l'écran : pas besoin de normales dans les maillages.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 mur_clair : source_color = vec3(0.90, 0.88, 0.83);
uniform vec3 mur_ocre : source_color = vec3(0.60, 0.58, 0.54);  // granit
uniform vec3 vitre : source_color = vec3(0.14, 0.17, 0.21);
uniform float pas_etage = 3.0;
uniform float pas_fenetre = 3.2;
uniform float distance_fenetres = 900.0;
global uniform float nuit;

varying float distance_camera;

void vertex() {
	distance_camera = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

float bande(float f, float debut, float fin, float w) {
	return smoothstep(debut - w, debut + w, f) * (1.0 - smoothstep(fin - w, fin + w, f));
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	float vertical = abs((INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	vec3 toit = pow(mix(COLOR.rgb, vec3(0.42, 0.42, 0.46), 0.45), vec3(2.2));  // toits feutrés
	float code = COLOR.a * 255.0;
	bool industriel = code > 127.5;
	if (vertical > 0.5) {
		ALBEDO = toit;
	} else {
		vec3 mur = mix(mur_clair, mur_ocre, mod(code, 128.0) / 127.0);
		if (industriel) {
			mur = mix(mur, toit, 0.35);
		}
		vec2 p = UV / vec2(pas_fenetre, pas_etage);
		vec2 f = fract(p);
		vec2 w = fwidth(p);
		float fenetre = bande(f.x, 0.3, 0.7, w.x) * bande(f.y, 0.35, 0.75, w.y) * step(0.0, UV.y);
		float net = (1.0 - smoothstep(distance_fenetres * 0.6, distance_fenetres, distance_camera))
			* (1.0 - clamp(max(w.x, w.y) * 3.0 - 0.5, 0.0, 1.0));  // estompé au loin : pas de scintillement
		if (industriel) {
			fenetre = 0.0;
			net = 1.0;
		}
		vec3 avec = mix(mur, vitre, fenetre);
		vec3 moyenne = mix(mur, vitre, industriel ? 0.0 : 0.16);
		ALBEDO = mix(moyenne, avec, net) * 0.75;
		ROUGHNESS = mix(0.9, 0.3, fenetre * net);
		// la nuit, environ un tiers des fenêtres allumées (tirage par fenêtre et par bâtiment)
		float tirage = fract(sin(dot(floor(p) + vec2(code * 1.7, code * 0.3), vec2(12.9898, 78.233))) * 43758.5453);
		float allumee = step(tirage, 0.33) * fenetre * nuit;
		EMISSION = vec3(1.0, 0.72, 0.4) * allumee * mix(0.15, 0.7, net) + vec3(1.0, 0.72, 0.4) * nuit * (1.0 - net) * (industriel ? 0.0 : 0.02);
	}
	NORMAL = n;
	if (vertical > 0.5) {
		ROUGHNESS = 0.9;
	}
}
