// Marquages de piste dessinés au shader. UV = (0..1 en travers, mètres le long de l'axe).
shader_type spatial;

uniform float longueur = 2000.0;
uniform float largeur = 45.0;

void fragment() {
	vec2 m = vec2(UV.x * largeur, UV.y);
	float c = 0.0;
	c += step(m.x, 0.9) + step(largeur - 0.9, m.x);  // bords
	float seuil = step(6.0, m.y) * step(m.y, 36.0) + step(longueur - 36.0, m.y) * step(m.y, longueur - 6.0);
	float bandes = step(mod(m.x - 3.0, 4.0), 1.8) * step(3.0, m.x) * step(m.x, largeur - 3.0);
	c += seuil * bandes;  // bandes de seuil
	float milieu = abs(m.x - largeur * 0.5);
	c += step(milieu, 0.45) * step(mod(m.y - 60.0, 50.0), 30.0) * step(60.0, m.y) * step(m.y, longueur - 60.0);  // axe
	float visee = step(300.0, m.y) * step(m.y, 345.0) + step(longueur - 345.0, m.y) * step(m.y, longueur - 300.0);
	c += visee * step(abs(milieu - 8.0), 2.0);  // points de visée
	ALBEDO = mix(vec3(0.05, 0.05, 0.06), vec3(0.7, 0.7, 0.68), clamp(c, 0.0, 1.0));
	ROUGHNESS = 0.95;
}
