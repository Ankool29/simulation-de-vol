// Gouttes de pluie : cube enroulé autour de la caméra, traînée orientée selon la vitesse relative (goutte - caméra).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

global uniform float nuit;
uniform vec3 centre = vec3(0.0);
uniform vec3 decalage = vec3(0.0);
uniform vec3 relative = vec3(0.0, -8.0, 0.0);
uniform float cote = 36.0;
uniform float largeur = 0.025;
varying float bout;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;  // position de départ de la goutte dans le cube
	vec3 monde = centre + mod(p0 + decalage - centre + cote * 0.5, cote) - cote * 0.5;
	vec3 vue = (VIEW_MATRIX * vec4(monde, 1.0)).xyz;
	vec3 axe = (VIEW_MATRIX * vec4(relative, 0.0)).xyz;
	float longueur = clamp(length(relative) * 0.06, 0.25, 6.0);  // traînée : ~0,06 s de mouvement
	axe = normalize(axe + vec3(0.0, 1e-4, 0.0));
	vec3 cote_ecran = normalize(vec3(-axe.y, axe.x, 0.0) + vec3(1e-4, 0.0, 0.0));
	float s = VERTEX.y + 0.5;  // 0 = tête, 1 = queue
	bout = s;
	vue += -axe * longueur * s + cote_ecran * VERTEX.x * largeur * (1.0 + 0.02 * -vue.z);
	POSITION = PROJECTION_MATRIX * vec4(vue, 1.0);
}

void fragment() {
	ALBEDO = mix(vec3(0.78, 0.82, 0.9), vec3(0.25, 0.27, 0.32), nuit);
	ALPHA = 0.45 * (1.0 - bout * 0.7);
}
