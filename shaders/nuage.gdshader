// Cumulus : blanc grisé éclairé par le soleil, dérive avec le vent (positions enroulées sur un carré `champ`).
shader_type spatial;
render_mode world_vertex_coords, cull_back;

uniform vec2 decalage = vec2(0.0);
uniform float champ = 24000.0;

void vertex() {
	vec3 origine = MODEL_MATRIX[3].xyz;  // position de l'instance
	vec2 p = origine.xz + decalage;
	vec2 enroule = mod(p + champ * 0.5, champ) - champ * 0.5;
	VERTEX.xz += enroule - origine.xz;
}

void fragment() {
	float bas = clamp((NORMAL.y + 1.0) * 0.5, 0.0, 1.0);
	ALBEDO = mix(vec3(0.62, 0.64, 0.68), vec3(0.95, 0.95, 0.96), 0.4 + 0.6 * bas);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
